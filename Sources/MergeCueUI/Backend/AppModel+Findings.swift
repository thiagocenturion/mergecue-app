import Foundation
import MergeCueCore

/// Review with AI findings (D101) and the owner's pasted answer (D102): which task holds a change request's
/// review, where posting a finding runs (the app, or the provider page as D59 does), and the paste offers.
extension AppModel {
    /// The change request's active (non-terminal) review task.
    public func reviewTask(for key: ChangeRequestKey) -> TaskRecord? {
        state.tasks.last { $0.task.type == .review && $0.task.origin.changeRequest == key && !$0.task.isTerminal }
    }

    /// The change request's most recent review task in any state (a finished one shows what was posted).
    public func latestReviewTask(for key: ChangeRequestKey) -> TaskRecord? {
        state.tasks.filter { $0.task.type == .review && $0.task.origin.changeRequest == key }.max { $0.task.createdAt < $1.task.createdAt }
    }

    /// Draft findings of the change request's review that wait for the owner (shown on the PR's detail).
    public func draftFindings(for key: ChangeRequestKey) -> (record: TaskRecord, findings: [ReviewFinding])? {
        guard let record = reviewTask(for: key), record.state == .readyForReview else { return nil }
        let drafts = record.task.findings.filter(\.isDraft)
        return drafts.isEmpty ? nil : (record, drafts)
    }

    /// The next step for a review with no draft left to post (D148): nothing was found, or the owner discarded it all.
    public nonisolated enum CleanReviewStep: Sendable, Hashable {
        /// Someone else's open change request the owner has not approved: Approve is the main action.
        case approve
        /// Commits arrived after the review started, so "nothing found" says nothing about them.
        case runAgain
        /// The owner's own change request, one they approved already, or a review whose comments were posted.
        case finish
    }

    public func cleanReviewStep(_ record: TaskRecord) -> CleanReviewStep? {
        let task = record.task
        guard record.state == .readyForReview, !task.findings.contains(where: \.isDraft) else { return nil }
        let key = task.origin.changeRequest
        guard showsApprove(key) else { return .finish }
        let reviewed = task.findings.first?.headSHA ?? task.trigger.headSHA
        if let reviewed, let head = snapshot(key)?.summary.headSHA, !CommitID.same(reviewed, head) { return .runAgain }
        return task.findings.contains { $0.status == .posted } ? .finish : .approve
    }

    /// Where posting a review's findings runs: in the app when the account's writes are on and the token can comment
    /// on lines, else on the provider page, with the comment copied first (as D59 does for replies).
    public func findingsRoute(_ record: TaskRecord) -> ActionRoute {
        let origin = record.task.origin
        let page = Self.diffPage(origin)
        let provider = origin.providerKind.displayName
        guard let account = state.accounts.first(where: { $0.id == origin.account }) else {
            return .browser(page, reason: "Copies the comment and opens \(provider) to post it there.")
        }
        guard account.account.writesEnabled else {
            return .browser(page, reason: "Writes are off for this account in MergeCue, so this copies the comment and opens \(provider) to post it there.")
        }
        let support = account.capabilities.support(for: .createReviewComment)
        guard support.isUsable else {
            return .browser(page, reason: "\(support.userFacingDescription). Copies the comment and opens \(provider) to post it there.")
        }
        return .inApp
    }

    /// The provider page with the change request's diff: GitHub's Files tab, GitLab's Changes, Bitbucket's Diff.
    nonisolated static func diffPage(_ origin: TaskOrigin) -> URL {
        switch origin.providerKind {
        case .github: origin.webURL.appending(path: "files")
        case .gitlab: origin.webURL.appending(path: "diffs")
        case .bitbucketCloud: origin.webURL.appending(path: "diff")
        }
    }

    /// Post: the exact preview to approve in the app; or, when the app may not write, the comment copied and the
    /// provider's diff opened.
    public func postFindings(_ record: TaskRecord, ids: [String]) async {
        guard !ids.isEmpty else { return }
        switch findingsRoute(record) {
        case .inApp:
            await send(.requestFindingsPreview(record.id, findingIDs: ids))
        case .browser(let url, _):
            let chosen = record.task.findings.filter { ids.contains($0.id) }
            copyToPasteboard(Self.copyText(chosen), confirmation: "Copied. Paste it on the page that opens, at the line shown.")
            openLink(url)
        }
    }

    /// The text Copy puts on the clipboard: the comment alone for one finding, each with its place for several.
    nonisolated static func copyText(_ findings: [ReviewFinding]) -> String {
        if findings.count == 1 { return findings[0].text }
        return findings.map { "\($0.location)\n\($0.text)" }.joined(separator: "\n\n")
    }

    /// Copies one finding's comment.
    public func copyFinding(_ finding: ReviewFinding) {
        copyToPasteboard(finding.text, confirmation: "Comment copied. It goes on \(finding.location).")
    }

    /// Whether a task can take the agent's answer pasted by the owner (D102): it waits for an agent (or is in
    /// progress by hand) and no agent reports through MergeCue MCP.
    public func offersPastedAnswer(_ record: TaskRecord) -> Bool {
        switch record.state {
        case .waitingForAgent: true
        case .working: !record.hasRealClaim
        default: false
        }
    }
}
