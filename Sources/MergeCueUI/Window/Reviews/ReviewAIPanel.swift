import MergeCueCore
import SwiftUI

/// "Review with AI" (D60, D72): a side panel to the right of the pull/merge request's detail, so its status,
/// checks, approvals and threads stay in view while the owner hands it to an agent. It holds the same "Open in your
/// coding agent" step a task has, with a review prompt (With MCP / Without MCP), and follows the selected change
/// request. The review is a task (D101): the agent hands back findings (MCP `submit_review_findings`, or pasted
/// Without MCP) and they show here as draft comments the owner edits, discards or posts after approving each. Works on others' change requests and, as a self-review, on your own (D72, D78); on
/// your own it can also hand one thread to the agent ("Address with AI" / "Write tests with AI", D76).
struct ReviewAIPanel: View {
    @Bindable var model: AppModel

    var body: some View {
        let request = model.reviewHandoff
        let snapshot = model.snapshot(id: request?.changeRequestID)
        let focus = request?.focus ?? .full
        VStack(alignment: .leading, spacing: 0) {
            Group {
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
                    .scrollEdgeFade()
                } else {
                    NothingSelected(title: "Nothing to review", symbol: "sparkles",
                                    message: "Pick an open pull or merge request to hand it to your coding agent.")
                }
            }
            .scrollHeader {
                header(snapshot, focus: focus)
                    .padding(.horizontal, 22)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
        let own = isOwn(snapshot)
        return VStack(alignment: .leading, spacing: 0) {
            if let record = model.reviewTask(for: snapshot.key) {
                reviewTask(record, snapshot: snapshot, focus: focus)
            } else {
                startCard(snapshot)
            }
            ThemeDivider().padding(.top, 24)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .scaledFont(.system(size: 15))
                Text(own ? "Nothing is posted. You decide what to change before asking for reviews."
                         : "Nothing is posted until you approve it. You decide what to comment, approve or ask for.")
                    .scaledFont(.system(size: 13))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// No review task yet (the panel followed another selection, or the last review finished): one click starts one.
    private func startCard(_ snapshot: ChangeRequestSnapshot) -> some View {
        let noun = snapshot.summary.providerKind.changeRequestNoun
        let finished = model.latestReviewTask(for: snapshot.key)
        let posted = finished?.task.findings.filter { $0.status == .posted }.count ?? 0
        return VStack(alignment: .leading, spacing: 14) {
            if let finished, finished.state == .done {
                Label(posted > 0 ? "Last review: \(posted) comment\(posted == 1 ? "" : "s") posted." : "Last review finished.",
                      systemImage: "checkmark.circle")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            Text("Hand this \(noun) to your coding agent. Its findings come back here as draft comments on the diff: edit, discard or post each one.")
                .scaledFont(.system(size: 13.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start Review") { Task { await model.send(.startReviewTask(snapshot.key)) } }
                .buttonStyle(GradientButtonStyle(size: .small))
        }
    }

    /// The review task in its state: hand it over, the agent at work, or its findings (D101).
    @ViewBuilder
    private func reviewTask(_ record: TaskRecord, snapshot: ChangeRequestSnapshot, focus: ReviewFocus) -> some View {
        let own = isOwn(snapshot)
        let noun = snapshot.summary.providerKind.changeRequestNoun
        switch record.state {
        case .readyForReview, .approvedAction:
            FindingsPanel(model: model, record: record)
                .id(record.id)
        case .working where record.hasRealClaim:
            WorkingView(model: model, record: record)
        case .blocked, .failed:
            StatusCallout(tone: record.state == .failed ? .critical : .attention, symbol: record.state.symbolName,
                          title: record.state == .failed ? "The review failed" : "The review is blocked",
                          message: record.task.lastError?.message ?? "No details were reported.") {
                Button("Retry") { Task { await model.send(.retryTask(record.id)) } }.buttonStyle(GradientButtonStyle(size: .small))
                Button("Cancel") { Task { await model.send(.cancelTask(record.id)) } }.buttonStyle(SecondaryButtonStyle(size: .small))
            }
        default:
            VStack(alignment: .leading, spacing: 16) {
                HandoffStepView(model: model, target: .review(snapshot, focus), wide: false, number: "1", title: "Open in your coding agent",
                                message: own
                                    ? "MergeCue wrote a review prompt for your \(noun), to catch issues before others review it. Its findings come back here as draft comments."
                                    : "MergeCue wrote a review prompt for this \(noun). Its findings come back here as draft comments.")
                    // A fresh prompt (and no leftover edit) for each change request the panel follows.
                    .id(snapshot.id)
                if model.promptMode(for: record) == .standalone, model.offersPastedAnswer(record) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Without MCP, your agent prints its findings at the end of its answer. Paste them here when it's done.")
                            .scaledFont(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        PasteResultButton(model: model, record: record)
                    }
                }
            }
        }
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
            .cardBackground()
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
