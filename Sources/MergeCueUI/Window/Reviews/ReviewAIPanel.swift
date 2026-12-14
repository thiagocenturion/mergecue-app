import MergeCueCore
import SwiftUI

/// "Review with AI" (D60, D72): a side panel to the right of the pull/merge request's detail, so its status,
/// checks, approvals and threads stay in view while the owner hands it to an agent. It holds the same "Open in your
/// coding agent" step a task has, with a review prompt (With MCP / Without MCP), and follows the selected change
/// request. No task is created: the agent opens in the repository's folder (D61), reports its findings in its own
/// session and nothing is posted. Works on others' change requests and, as a self-review, on your own (D72, D78); on
/// your own it can also hand one thread to the agent ("Address with AI" / "Write tests with AI", D76).
struct ReviewAIPanel: View {
    @Bindable var model: AppModel

    var body: some View {
        let request = model.reviewHandoff
        let snapshot = model.snapshot(id: request?.changeRequestID)
        let focus = request?.focus ?? .full
        VStack(alignment: .leading, spacing: 0) {
            header(snapshot, focus: focus)
                .padding(.horizontal, 22)
                .padding(.top, 20)
            ThemeDivider().padding(.top, 16)
            if let snapshot, snapshot.summary.state == .open {
                ScrollView {
                    if let threadRequest = request?.thread, let thread = snapshot.thread(threadRequest.thread) {
                        threadContent(snapshot, thread: thread, goal: threadRequest.goal)
                    } else {
                        content(snapshot, focus: focus)
                    }
                }
                // Room inside the scroll view so the buttons' shadows aren't cut at its edges.
                .contentMargins(.horizontal, 22, for: .scrollContent)
                .contentMargins(.top, 20, for: .scrollContent)
                .contentMargins(.bottom, 28, for: .scrollContent)
            } else {
                NothingSelected(title: "Nothing to review", symbol: "sparkles",
                                message: "Pick an open pull or merge request to hand it to your coding agent.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground(Theme.panel, radius: 16)
        .padding(.trailing, 14)
        .padding(.bottom, 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(request?.thread?.goal.title ?? "Review with AI")
    }

    private func isOwn(_ snapshot: ChangeRequestSnapshot) -> Bool {
        model.isOwnChangeRequest(snapshot.key)
    }

    // MARK: Header

    private func header(_ snapshot: ChangeRequestSnapshot?, focus: ReviewFocus) -> some View {
        let threadRequest = model.reviewHandoff?.thread
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                SparkleIcon(size: 15)
                Text(threadRequest?.goal.title ?? "Review with AI")
                    .scaledFont(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { model.closeReviewPanel() } label: { Image(systemName: "xmark") }
                    .buttonStyle(IconButtonStyle(size: 28))
                    .keyboardShortcut(.cancelAction)
                    .help("Close (Esc)")
                    .accessibilityLabel("Close \(threadRequest?.goal.title ?? "Review with AI")")
            }
            if let snapshot {
                let summary = snapshot.summary
                Text(isOwn(snapshot)
                     ? "Your \(summary.providerKind.changeRequestNoun) \(summary.displayNumber)"
                     : "\(Presentation.shortName(summary.author))'s \(summary.providerKind.changeRequestNoun) \(summary.displayNumber)")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let threadRequest {
                    goalPicker(threadRequest)
                } else {
                    focusMenu(focus)
                }
            }
        }
    }

    /// The review focus as a pill that switches it.
    private func focusMenu(_ focus: ReviewFocus) -> some View {
        Menu {
            ForEach(ReviewFocus.allCases, id: \.self) { option in
                Toggle(isOn: Binding(get: { focus == option }, set: { if $0 { model.reviewHandoff?.focus = option } })) {
                    Text(option == .full ? "Full review" : option.title)
                }
            }
        } label: {
            HStack(spacing: 6) {
                SparkleIcon(size: 12)
                Text(focus == .full ? "Full review" : focus.title)
                Image(systemName: "chevron.down").scaledFont(.system(size: 10, weight: .bold))
            }
            .scaledFont(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Theme.accentText)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.accent.opacity(0.12)))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("What the agent looks for")
        .accessibilityLabel("Review focus: \(focus.title)")
    }

    // MARK: Handoff

    private func content(_ snapshot: ChangeRequestSnapshot, focus: ReviewFocus) -> some View {
        let noun = snapshot.summary.providerKind.changeRequestNoun
        let own = isOwn(snapshot)
        return VStack(alignment: .leading, spacing: 0) {
            HandoffStepView(model: model, target: .review(snapshot, focus), wide: false, number: "1", title: "Open in your coding agent",
                            message: own
                                ? "MergeCue wrote a review prompt for your \(noun), to catch issues before others review it. Your agent reports its findings in its own session."
                                : "MergeCue wrote a review prompt for this \(noun). Your agent reports its findings in its own session.")
                // A fresh prompt (and no leftover edit) for each change request the panel follows.
                .id(snapshot.id)
            ThemeDivider().padding(.top, 24)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .scaledFont(.system(size: 15))
                Text(own ? "Nothing is posted. You decide what to change before asking for reviews."
                         : "Nothing is posted. You decide what to comment, approve or ask for.")
                    .scaledFont(.system(size: 13))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Thread (D76)

    /// Address or write tests: the same thread, the other goal.
    private func goalPicker(_ request: ThreadAIRequest) -> some View {
        SegmentedTrack(options: ThreadAIGoal.allCases, selection: Binding(
            get: { request.goal },
            set: { goal in model.reviewHandoff?.thread?.goal = goal }
        ), height: 28, equalWidths: false) { goal, isSelected in
            Label(goal == .address ? "Address" : "Write tests", systemImage: goal.symbol)
                .scaledFont(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
        }
        .fixedSize()
        .accessibilityLabel("What the agent does with the thread")
    }

    private func threadContent(_ snapshot: ChangeRequestSnapshot, thread: ReviewThread, goal: ThreadAIGoal) -> some View {
        let location = thread.anchor.map { "\($0.path)\($0.line.map { ":\($0)" } ?? "")" }
        let first = thread.comments.min { $0.createdAt < $1.createdAt }
        return VStack(alignment: .leading, spacing: 0) {
            // Which thread this is, so the panel reads on its own.
            VStack(alignment: .leading, spacing: 6) {
                if let location {
                    Label(location, systemImage: "doc.text")
                        .scaledFont(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                if let first {
                    HStack(alignment: .top, spacing: 8) {
                        PersonAvatar(person: first.author, size: 20)
                        Text(CommentExcerpt.flatten(first.body, limit: 160))
                            .scaledFont(.system(size: 12.5))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(3)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground(Theme.surface)
            .padding(.bottom, 20)
            HandoffStepView(model: model, target: .thread(snapshot, thread, goal), wide: false, number: "1", title: "Open in your coding agent",
                            message: goal == .address
                                ? "MergeCue wrote a prompt to address this thread in your checkout. Your agent tells you what it changed."
                                : "MergeCue wrote a prompt to cover this thread with tests in your checkout. Your agent tells you what it added.")
                .id("\(snapshot.id)|\(thread.key.id)|\(goal.rawValue)")
            ThemeDivider().padding(.top, 24)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .scaledFont(.system(size: 15))
                Text("Nothing is committed, pushed or posted. You review the changes and reply to the thread yourself.")
                    .scaledFont(.system(size: 13))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
