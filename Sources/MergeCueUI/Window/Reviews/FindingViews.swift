import MergeCueCore
import SwiftUI

/// The findings of a Review with AI task (D101) as draft inline comments: the code each one points at, the agent's
/// text (untrusted, shown as plain text) and Edit, Discard and Post. Posting goes through the review gate (an exact
/// preview to approve); when the account may not write, Copy and "Open on <provider>" take its place (D59).
struct FindingsPanel: View {
    let model: AppModel
    let record: TaskRecord
    @State private var selection: Set<String> = []

    private var task: MCTask { record.task }
    private var drafts: [ReviewFinding] { task.findings.filter(\.isDraft) }

    var body: some View {
        let route = model.findingsRoute(record)
        VStack(alignment: .leading, spacing: 14) {
            header(route)
            ForEach(Self.ordered(task.findings)) { finding in
                FindingCard(model: model, record: record, finding: finding, route: route,
                            isSelected: Binding(get: { selection.contains(finding.id) },
                                                set: { if $0 { selection.insert(finding.id) } else { selection.remove(finding.id) } }))
            }
            if task.state == .readyForReview { footer(route) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { selection = Set(drafts.map(\.id)) }
        .onChange(of: drafts.map(\.id)) { _, ids in selection.formIntersection(ids) }
    }

    private func header(_ route: ActionRoute) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let posted = task.findings.filter { $0.status == .posted }.count
            Text(Self.headline(drafts: drafts.count, posted: posted, total: task.findings.count))
                .scaledFont(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let summary = task.resultSummary, !summary.isEmpty {
                Text(verbatim: UIFormat.untrustedDisplay(summary))
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .help("The agent's summary. Untrusted: shown as text.")
            }
            if let note = Self.cleanNote(model.cleanReviewStep(record), approval: model.approvalRoute(task.origin.changeRequest)) {
                Label(note, systemImage: "info.circle")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .browser(_, let reason) = route, !drafts.isEmpty {
                Label(reason, systemImage: "info.circle")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What to know before the next step of a review with nothing left to post (D148).
    static func cleanNote(_ step: AppModel.CleanReviewStep?, approval: ActionRoute?) -> String? {
        switch step {
        case .approve?:
            if case .browser(_, let reason)? = approval { "Look over the changes before you approve. \(reason)" }
            else { "Look over the changes before you approve." }
        case .runAgain?: "New commits arrived after this review started. Run it again to cover them."
        case .finish?, nil: nil
        }
    }

    /// One primary action: Post (or Copy) the selected drafts, or the next step when none is left (D148); the rest is
    /// secondary. In a narrow column (the side panel) the buttons take two rows,
    /// and wrap when the panel is at its narrowest (D149).
    private func footer(_ route: ActionRoute) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                mainActions(route)
                againActions
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 10) {
                FlowLayout(spacing: 10, centersRows: true) { mainActions(route) }
                FlowLayout(spacing: 10, centersRows: true) { againActions }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func mainActions(_ route: ActionRoute) -> some View {
        let chosen = drafts.filter { selection.contains($0.id) }
        let step = model.cleanReviewStep(record)
        let key = task.origin.changeRequest
        Group {
            if step == .approve { ApproveButton(model: model, changeRequest: key, fullWidth: false, size: .small) }
            if !drafts.isEmpty {
                Button {
                    Task { await model.postFindings(record, ids: chosen.map(\.id)) }
                } label: {
                    HStack(spacing: 6) {
                        Text(Self.postTitle(count: chosen.count, inApp: !route.opensBrowser))
                        if route.opensBrowser { OutsideLinkGlyph() }
                    }
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .disabled(chosen.isEmpty)
                .help(route.opensBrowser
                      ? "Copies the selected comments and opens \(task.origin.providerKind.displayName)"
                      : "Shows the exact comments to approve before anything is posted")
            }
            if step == .runAgain { runAgainButton.buttonStyle(GradientButtonStyle(size: .small)) }
            if step != nil, step != .approve, model.showsApprove(key) {
                ApproveButton(model: model, changeRequest: key, fullWidth: false, prominent: false, size: .small)
            }
            if step == .finish {
                markDoneButton.buttonStyle(GradientButtonStyle(size: .small))
            } else {
                markDoneButton.buttonStyle(SecondaryButtonStyle(size: .small))
            }
        }
        .fixedSize()
    }

    private var markDoneButton: some View {
        Button("Mark Done") { Task { await model.send(.markTaskDone(task.id)) } }
            .help(drafts.isEmpty ? "Finish the review" : "Finish the review; drafts that are left are not posted")
    }

    private var runAgainButton: some View {
        Button("Run Again") { Task { await model.send(.rejectResult(task.id, note: nil)) } }
            .help(task.findings.isEmpty ? "Hand the review to the agent again" : "Discard these findings and hand the review to the agent again")
    }

    @ViewBuilder
    private var againActions: some View {
        if model.cleanReviewStep(record) != .runAgain {
            runAgainButton.buttonStyle(SecondaryButtonStyle(size: .small)).fixedSize()
        }
        SendBackButton(model: model, record: record, size: .small)
    }

    /// Drafts first (blocking, question, suggestion, nit), then posted, then discarded.
    static func ordered(_ findings: [ReviewFinding]) -> [ReviewFinding] {
        let severity: [FindingSeverity: Int] = [.blocking: 0, .question: 1, .suggestion: 2, .nit: 3]
        let status: [FindingStatus: Int] = [.draft: 0, .posted: 1, .discarded: 2]
        return findings.enumerated().sorted { lhs, rhs in
            let left = (status[lhs.element.status] ?? 3, severity[lhs.element.severity] ?? 4, lhs.offset)
            let right = (status[rhs.element.status] ?? 3, severity[rhs.element.severity] ?? 4, rhs.offset)
            return left < right
        }.map(\.element)
    }

    static func headline(drafts: Int, posted: Int, total: Int) -> String {
        if total == 0 { return "The agent found nothing to comment on" }
        if drafts == 0 { return posted == 0 ? "No draft comments left" : "\(posted) comment\(posted == 1 ? "" : "s") posted" }
        return "\(drafts) draft comment\(drafts == 1 ? "" : "s")" + (posted > 0 ? ", \(posted) posted" : "")
    }

    static func postTitle(count: Int, inApp: Bool) -> String {
        let verb = inApp ? "Post" : "Copy"
        return count <= 1 ? "\(verb) Selected" : "\(verb) \(count) Selected"
    }
}

/// One finding: severity, the line, its code, the comment (or its editor) and the actions for its status.
struct FindingCard: View {
    let model: AppModel
    let record: TaskRecord
    let finding: ReviewFinding
    var route: ActionRoute
    var isSelected: Binding<Bool>?
    var showsCode = true
    @State private var isEditing = false
    @State private var draft = ""

    private var origin: TaskOrigin { record.task.origin }
    private var canChange: Bool { record.state == .readyForReview }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let isSelected, finding.isDraft, canChange {
                    Toggle("", isOn: isSelected)
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .accessibilityLabel("Select the comment on \(finding.location)")
                }
                SeverityChip(severity: finding.severity)
                Text(finding.location)
                    .scaledFont(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(finding.location)
                Spacer(minLength: 6)
                statusChip
            }
            if showsCode {
                CodeContextCard(anchor: finding.anchor, lines: CodeContext.lines(for: finding.anchor, diffFiles: nil),
                                checkoutPath: model.mapping(for: origin.changeRequest.repo)?.checkoutPath,
                                onOpen: { model.openLink($0) })
            }
            if isEditing {
                editor
            } else {
                Text(verbatim: UIFormat.untrustedDisplay(finding.text))
                    .scaledFont(.system(size: 13.5))
                    .foregroundStyle(finding.status == .discarded ? Theme.textSecondary : Theme.textPrimary)
                    .strikethrough(finding.status == .discarded)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(finding.editedBody == nil
                     ? "Written by the agent. Shown as text: links and formatting aren't followed."
                     : "Edited by you. The agent's text is kept in the history.")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
            }
            if canChange, !isEditing { actions }
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .opacity(finding.status == .discarded ? 0.7 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(finding.severity.displayName) on \(finding.location)")
    }

    @ViewBuilder
    private var statusChip: some View {
        switch finding.status {
        case .draft: Chip(text: "Draft", symbol: "pencil", tone: .neutral)
        case .posted: Chip(text: "Posted", symbol: "checkmark", tone: .success)
        case .discarded: Chip(text: "Discarded", symbol: "trash", tone: .neutral)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $draft)
                .scrollContentBackground(.hidden)
                .scaledFont(.system(size: 13.5))
                .frame(minHeight: 90)
                .well(horizontal: 6, vertical: 6)
                .accessibilityLabel("Comment text")
            HStack(spacing: 8) {
                Button("Save") {
                    let body = draft
                    isEditing = false
                    Task { await model.send(.editFinding(record.id, findingID: finding.id, body: body)) }
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.return, modifiers: .command)
                Button("Cancel") { isEditing = false }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                if finding.editedBody != nil {
                    Button("Use the Agent's Text") { draft = finding.body }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                }
            }
        }
    }

    /// On one row when they fit; in a narrow column (the side panel) the post buttons and the edit buttons get a row each.
    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                postActions
                editActions
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                FlowLayout(spacing: 8, centersRows: true) { postActions }
                FlowLayout(spacing: 8, centersRows: true) { editActions }
            }
        }
    }

    @ViewBuilder
    private var editActions: some View {
        if finding.status == .draft {
            Button("Edit") {
                draft = finding.text
                isEditing = true
            }
            .buttonStyle(SecondaryButtonStyle(size: .small))
            .fixedSize()
            Button("Discard") { Task { await model.send(.setFindingDiscarded(record.id, findingID: finding.id, discarded: true)) } }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .fixedSize()
        }
    }

    @ViewBuilder
    private var postActions: some View {
        Group {
            switch finding.status {
            case .draft:
                switch route {
                case .inApp:
                    Button("Post…") { Task { await model.postFindings(record, ids: [finding.id]) } }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .help("Shows the exact comment to approve before it is posted")
                case .browser(_, let reason):
                    Button("Copy") { model.copyFinding(finding) }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                    Button {
                        Task { await model.postFindings(record, ids: [finding.id]) }
                    } label: {
                        HStack(spacing: 5) {
                            Text("Open on \(origin.providerKind.displayName)")
                            OutsideLinkGlyph()
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .help(reason)
                }
            case .discarded:
                Button("Restore") { Task { await model.send(.setFindingDiscarded(record.id, findingID: finding.id, discarded: false)) } }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
            case .posted:
                if let url = finding.postedURL {
                    Button {
                        model.openLink(url)
                    } label: {
                        HStack(spacing: 5) {
                            Text("View on \(origin.providerKind.displayName)")
                            OutsideLinkGlyph()
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                }
            }
        }
        .fixedSize()
    }
}

/// "Blocking", "Suggestion", "Nit", "Question" in their tones.
struct SeverityChip: View {
    let severity: FindingSeverity

    var body: some View {
        switch severity {
        case .blocking: Chip(text: severity.displayName, symbol: "exclamationmark.octagon", tone: .critical)
        case .question: Chip(text: severity.displayName, symbol: "questionmark.bubble", tone: .progress)
        case .suggestion: Chip(text: severity.displayName, symbol: "lightbulb", tone: .attention)
        case .nit: Chip(text: severity.displayName, symbol: "text.magnifyingglass", tone: .neutral)
        }
    }
}

/// The review's draft comments on the pull request's own detail (D101): the same cards, under the PR's threads.
struct DraftFindingsSection: View {
    let model: AppModel
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        if let (record, drafts) = model.draftFindings(for: snapshot.key) {
            let route = model.findingsRoute(record)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SparkleIcon(size: 13)
                    Text("Draft comments from Review with AI · \(drafts.count)")
                        .scaledFont(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Review All") { model.startReview(snapshot.key) }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .help("Open the Review with AI panel to post, edit or discard them")
                }
                Text("Nothing is posted until you approve it.")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                ForEach(FindingsPanel.ordered(drafts)) { finding in
                    FindingCard(model: model, record: record, finding: finding, route: route)
                }
            }
            .padding(.bottom, 8)
        }
    }
}
