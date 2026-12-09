import Foundation
import MergeCueCore

/// "Review with AI" (D60, D72): the side panel next to a pull/merge request's detail, and what to look for. It
/// follows the selected change request while open.
public nonisolated struct ReviewHandoffRequest: Sendable, Hashable {
    public var changeRequestID: String
    public var focus: ReviewFocus

    public init(changeRequestID: String, focus: ReviewFocus) {
        self.changeRequestID = changeRequestID
        self.focus = focus
    }
}

extension AppModel {
    /// Opens "Review with AI" for `key` as a side panel next to its detail (D72): on Reviews for someone else's
    /// change request, on Pull requests for your own. No task is created; the agent reports in its own session.
    public func startReview(_ key: ChangeRequestKey, focus: ReviewFocus = .full) {
        screen = isOwnChangeRequest(key) ? .changeRequests : .reviews
        selectedChangeRequestID = key.id
        reviewHandoff = ReviewHandoffRequest(changeRequestID: key.id, focus: focus)
        openMainWindow()
    }

    /// Closes the "Review with AI" panel; the list and detail stay as they were.
    public func closeReviewPanel() {
        reviewHandoff = nil
    }

    /// "Review with AI" fits any open pull/merge request: someone else's for a review, your own for a self-review
    /// before asking others (D72).
    public func showsReviewWithAI(_ key: ChangeRequestKey) -> Bool {
        snapshot(key)?.summary.state == .open
    }

    /// Your own PRs/MRs live on Pull requests, others' on Reviews (D54). Unknown ones count as yours.
    func isOwnChangeRequest(_ key: ChangeRequestKey) -> Bool {
        snapshot(key).map { $0.summary.involvement.contains(.authored) || $0.summary.author.remoteID == key.account.remoteUserID } ?? true
    }

    /// Where "Open in <agent>" starts the agent (D61): the repository's own folder on this Mac, as mapped during
    /// setup. A task's mapped checkout first; then a confirmed or exact mapping, then a probable one; never a
    /// mapping whose remotes point elsewhere. nil when the repository isn't mapped (copy instead).
    public func localCheckout(for key: ChangeRequestKey, task: TaskRecord? = nil) -> String? {
        if let path = task?.task.checkout?.mappedCheckoutPath { return path }
        let mappings = state.mappings.filter { $0.repo == key.repo && $0.confidence != .mismatch }
        return (mappings.first { $0.confirmedAt != nil || $0.confidence == .exact } ?? mappings.first)?.checkoutPath
    }

    /// The prompt a task's handoff copies or opens in `mode` (Without MCP: with or without the pull request's
    /// details, per `agentPromptIncludesDetails`, D69), ending with the owner's custom instructions (D70).
    func taskPrompt(_ record: TaskRecord, mode: AgentPromptMode) -> String {
        let prompt = switch mode {
        case .mcp: HandoffText.command(for: record.id, handoffCode: record.task.handoffCode)
        case .standalone: AgentPrompts.investigate(record, snapshot: snapshot(record.task.origin.changeRequest),
                                                   includesDetails: agentPromptIncludesDetails)
        }
        return AgentPrompts.appendingCustomInstructions(agentCustomInstructions, to: prompt)
    }

    /// The MCP command for a task's Copy / Open outside the handoff panel (popover, ⌘↩): the generated command
    /// with the owner's custom instructions, or nil (the backend's own command) when there are none (D70).
    func mcpCommandOverride(for id: TaskID) -> String? {
        guard AgentPrompts.customInstructionsSection(agentCustomInstructions) != nil,
              let record = state.tasks.first(where: { $0.id == id }) else { return nil }
        return taskPrompt(record, mode: .mcp)
    }

    /// The prompt "Review with AI" copies or opens in `mode` (Without MCP: with or without the pull request's
    /// details, per `agentPromptIncludesDetails`, D69), ending with the owner's custom instructions (D70).
    func reviewPrompt(_ snapshot: ChangeRequestSnapshot, focus: ReviewFocus, mode: AgentPromptMode) -> String {
        let prompt = switch mode {
        case .mcp: AgentPrompts.reviewWithMCP(snapshot, focus: focus)
        case .standalone: AgentPrompts.review(snapshot, focus: focus, includesDetails: agentPromptIncludesDetails)
        }
        return AgentPrompts.appendingCustomInstructions(agentCustomInstructions, to: prompt)
    }

    /// MergeCue MCP can read a change request without a task only with whole-inbox read access.
    var mcpCanReadAnyChangeRequest: Bool { state.agentReadAccess == .allInbox }
}
