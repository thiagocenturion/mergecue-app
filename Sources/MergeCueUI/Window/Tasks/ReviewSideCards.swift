import MergeCueCore
import SwiftUI

// MARK: - Right cards

struct ReviewSideCard<Trailing: View, Content: View>: View {
    var title: String
    var symbol: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .scaledFont(.system(size: 17))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 22)
                Text(title)
                    .scaledFont(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 6)
                trailing
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(Theme.surface, radius: 16)
    }
}

/// The agent's summary as bullets, plus known risks.
struct WhatChangedCard: View {
    let record: TaskRecord

    var body: some View {
        ReviewSideCard(title: "What changed", symbol: "doc.text") { EmptyView() } content: {
            VStack(alignment: .leading, spacing: 10) {
                let bullets = Self.sentences(record.task.resultSummary)
                if bullets.isEmpty {
                    Text("The agent didn't include a summary.")
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(Array(bullets.enumerated()), id: \.offset) { _, sentence in
                    bullet(sentence, color: Theme.textPrimary)
                }
                ForEach(record.task.knownRisks, id: \.self) { risk in
                    bullet("Risk: \(risk)", color: Theme.waiting)
                }
                Text("Summary reported by \(record.task.agentLabel ?? "the agent")")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func bullet(_ text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(color.opacity(0.8)).frame(width: 5, height: 5).offset(y: -2)
            Text(text)
                .scaledFont(.system(size: 13.5))
                .foregroundStyle(color == Theme.textPrimary ? Theme.textPrimary.opacity(0.9) : color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func sentences(_ text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { substring, _, _, _ in
            if let sentence = substring?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty { result.append(sentence) }
        }
        return result
    }
}

/// Test outcome from the `test_run` artifact (failed states shown honestly).
struct TestsCard: View {
    let record: TaskRecord
    let now: Date

    var body: some View {
        let summary = Presentation.testSummary(record)
        let artifact = record.artifact(.testRun)
        ReviewSideCard(title: "Tests", symbol: "flask") {
            if let summary {
                StatusPill(text: pillText(summary), color: color(summary.outcome), textColor: textColor(summary.outcome), showsDot: true, size: 12.5)
            } else {
                StatusPill(text: "Not reported", color: Theme.textSecondary, textColor: Theme.textSecondary, size: 12)
            }
        } content: {
            Text(description(summary, artifact: artifact))
                .scaledFont(.system(size: 13.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func pillText(_ summary: Presentation.TestSummary) -> String {
        switch summary.outcome {
        case .passed: summary.passed.map { "\($0) passed" } ?? "Passed"
        case .failed: summary.failed.map { "\($0) failed" } ?? "Failed"
        case .notRun: "Not run"
        case .unknown: summary.text
        }
    }

    private func textColor(_ outcome: Presentation.TestSummary.Outcome) -> Color {
        switch outcome {
        case .passed: Theme.mintText
        case .failed: Theme.criticalText
        case .notRun, .unknown: Theme.waitingText
        }
    }

    private func color(_ outcome: Presentation.TestSummary.Outcome) -> Color {
        switch outcome {
        case .passed: Theme.mint
        case .failed: Theme.critical
        case .notRun, .unknown: Theme.waiting
        }
    }

    private func description(_ summary: Presentation.TestSummary?, artifact: Artifact?) -> String {
        guard let summary, let artifact else {
            return "The agent didn't report running tests. Review the diff carefully before applying it."
        }
        let command = artifact.metadata["command"] ?? artifact.title
        let who = artifact.reportedBy == .agent ? "reported by the agent" : "run by MergeCue"
        switch summary.outcome {
        case .passed: return "`\(command)` passed in the task worktree (\(who)). Review the changes, then apply the patch to your local branch."
        case .failed: return "`\(command)` failed (\(who)). Check the Tests tab before applying anything."
        case .notRun: return "`\(command)` was not run (\(who))."
        case .unknown: return "`\(command)`: \(summary.text) (\(who))."
        }
    }
}

/// The agent's proposed reply with a copy button.
struct ProposedReplyCard: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        ReviewSideCard(title: record.task.threadReplies.isEmpty ? "Proposed reply" : "Proposed replies", symbol: "bubble.left") { EmptyView() } content: {
            if !record.task.threadReplies.isEmpty {
                ThreadRepliesSummary(model: model, record: record)
            } else if let reply = record.task.proposedReply {
                ZStack(alignment: .bottomTrailing) {
                    Text(reply)
                        .scaledFont(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary.opacity(0.9))
                        .lineSpacing(3)
                        .lineLimit(9)
                        .textSelection(.enabled)
                        .padding(12)
                        .padding(.bottom, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        model.copyToPasteboard(reply)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(IconButtonStyle(size: 26, filled: false))
                    .help("Copy the proposed reply")
                    .accessibilityLabel("Copy the proposed reply")
                    .padding(6)
                }
                .cardBackground(Theme.surfaceSunken, radius: 10, border: Theme.borderStrong)
            } else {
                Text("No reply proposed.")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// Whether the patch is based on the PR/MR head MergeCue last fetched.
struct HeadCheckCard: View {
    let record: TaskRecord
    let snapshot: ChangeRequestSnapshot?
    /// When the head was last fetched (the account's last successful sync).
    var syncedAt: Date?
    var now: Date

    private var freshness: String {
        let fetched = syncedAt.map { "Head fetched \(UIFormat.relative(from: $0, now: now))" } ?? "Head not fetched yet"
        return "\(fetched); MergeCue re-reads it right before applying or posting."
    }

    var body: some View {
        let check = Presentation.headCheck(record, snapshot: snapshot)
        let noun = record.task.origin.providerKind.changeRequestAbbreviation
        let ref = "\(record.task.origin.changeRequestRef.repoFullPath) \(record.task.origin.providerKind.formattedNumber(record.task.origin.changeRequest.number))"
        switch check {
        case .matches:
            ReviewSideCard(title: "Current \(noun) head matches", symbol: "arrow.triangle.branch") {
                Image(systemName: "checkmark.circle")
                    .scaledFont(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.mint)
            } content: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This patch is based on the latest state of \(ref).")
                        .scaledFont(.system(size: 13.5))
                        .foregroundStyle(Theme.textSecondary)
                    Text(freshness)
                        .scaledFont(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        case .moved(let from, let to):
            ReviewSideCard(title: "\(noun) head moved", symbol: "arrow.triangle.branch") {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.waiting)
            } content: {
                Text("The patch was built on \(UIFormat.shortSHA(from)); \(ref) is now at \(UIFormat.shortSHA(to)). Send it back and the agent starts again from the newest commit.")
                    .scaledFont(.system(size: 13.5))
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .unknown:
            ReviewSideCard(title: "\(noun) head not verified", symbol: "arrow.triangle.branch") {
                Image(systemName: "questionmark.circle").foregroundStyle(Theme.textTertiary)
            } content: {
                Text("MergeCue has no head SHA to compare yet. It re-checks right before applying.")
                    .scaledFont(.system(size: 13.5))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
