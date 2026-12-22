import MergeCueCore
import SwiftUI

/// What a handoff gives the agent (D60): a task (investigate or fix) or someone else's pull request to review.
enum HandoffTarget {
    case task(TaskRecord)
    case review(ChangeRequestSnapshot, ReviewFocus)
    /// One thread of your own change request (D76).
    case thread(ChangeRequestSnapshot, ReviewThread, ThreadAIGoal)

    /// Identifies the handoff for its MCP or full prompt choice (D130).
    @MainActor var subject: String {
        switch self {
        case .task(let record): AppModel.handoffSubject(record)
        case .review(let snapshot, _): AppModel.handoffSubject(review: snapshot.key)
        case .thread(_, let thread, _): AppModel.handoffSubject(thread: thread.key)
        }
    }
}

/// "1 Open in your coding agent": the agent picker, the MCP command or the full prompt (D130), the exact text,
/// Open / Copy and a terminal-style preview. Used by a task's handoff and by "Review with AI".
struct HandoffStepView: View {
    @Bindable var model: AppModel
    let target: HandoffTarget
    var wide: Bool
    var number: String
    var title: String
    var message: String?
    @State private var showsDetailsInfo = false
    /// The owner's edit of the prompt before Copy / Open (D70); never stored.
    @State private var draft = PromptDraft()

    init(model: AppModel, record: TaskRecord, wide: Bool, number: String, title: String, message: String?) {
        self.init(model: model, target: .task(record), wide: wide, number: number, title: title, message: message)
    }

    init(model: AppModel, target: HandoffTarget, wide: Bool, number: String, title: String, message: String?) {
        self.model = model
        self.target = target
        self.wide = wide
        self.number = number
        self.title = title
        self.message = message
    }

    private var agentKind: AgentKind { model.effectiveAgentKind }
    private var isTask: Bool { if case .task = target { true } else { false } }
    /// A review with its task (D101): MergeCue MCP shares the pull request of a task, so no read-access note.
    private var hasReviewTask: Bool {
        if case .review(let snapshot, _) = target { model.reviewTask(for: snapshot.key) != nil } else { false }
    }

    /// Which prompts the picker offers (D77): reviews, or your own pull request's feedback and tests.
    private var scenario: PromptScenario {
        switch target {
        case .task: .address
        case .review: .review
        case .thread(_, _, let goal): AppModel.scenario(for: goal)
        }
    }
    private var detected: AgentStatus? { model.state.agents.first { $0.kind == agentKind } }
    /// MCP when it is set up for the picked agent, else the full prompt (D130).
    private var mode: AgentPromptMode { model.promptMode(for: target.subject) }
    private var setupHint: MCPSetupHint? { model.mcpSetupHint(for: agentKind) }

    /// The repository and what the handoff is about, for the prompt editor's skills (D106). Stays on this Mac.
    private var skillContext: SkillEditorContext {
        let text = switch target {
        case .task(let record):
            ([record.task.type.rawValue, record.task.origin.title] + record.task.trigger.quoted.prefix(3).map { String($0.text.prefix(500)) })
                .joined(separator: " ")
        case .review(let snapshot, let focus): "\(focus.rawValue) \(snapshot.summary.title)"
        case .thread(let snapshot, let thread, let goal):
            "\(goal.rawValue) \(snapshot.summary.title) " + (thread.comments.last.map { String($0.body.prefix(500)) } ?? "")
        }
        return SkillEditorContext(repositoryPath: directory, taskText: text)
    }

    /// The repository's folder on this Mac, where Open starts the agent (D61); nil when it isn't mapped.
    private var directory: String? {
        switch target {
        case .task(let record): model.localCheckout(for: record.task.origin.changeRequest, task: record)
        case .review(let snapshot, _), .thread(let snapshot, _, _): model.localCheckout(for: snapshot.key)
        }
    }

    private var repoFullPath: String {
        switch target {
        case .task(let record): record.task.origin.changeRequestRef.repoFullPath
        case .review(let snapshot, _), .thread(let snapshot, _, _): snapshot.summary.repository.fullPath
        }
    }

    private var providerKind: ProviderKind {
        switch target {
        case .task(let record): record.task.origin.providerKind
        case .review(let snapshot, _), .thread(let snapshot, _, _): snapshot.summary.providerKind
        }
    }

    /// The prompt MergeCue generates for the target, mode and details switch, with the custom instructions.
    private var generatedPrompt: String {
        switch target {
        case .task(let record): model.taskPrompt(record, mode: mode)
        case .review(let snapshot, let focus): model.reviewPrompt(snapshot, focus: focus, mode: mode)
        case .thread(let snapshot, let thread, let goal): model.threadPrompt(snapshot, thread: thread, goal: goal, mode: mode)
        }
    }

    /// An edit belongs to one target, mode and details choice; changing any of them shows the generated prompt (D70).
    private var draftKey: String {
        let subject = switch target {
        case .task(let record): "task:\(record.id.rawValue)"
        case .review(let snapshot, let focus): "review:\(snapshot.key.id):\(focus.rawValue)"
        case .thread(let snapshot, let thread, let goal): "thread:\(snapshot.key.id):\(thread.key.id):\(goal.rawValue)"
        }
        // Picking another prompt (D77) also shows the generated text again.
        let selected = model.promptLibrary.selected(for: scenario)
        let prompt = selected?.id ?? PromptLibrary.defaultID
        // A prompt with skills (D106) is written in the chosen agent's syntax, so switching agents rebuilds it.
        let agent = selected.map { PromptTemplate.skillTokens(in: $0.body).isEmpty } == false ? "|\(agentKind.rawValue)" : ""
        return "\(subject)|\(mode.rawValue)|\(model.agentPromptIncludesDetails)|\(prompt)\(agent)"
    }

    /// The exact text Copy puts on the clipboard and Open hands to the agent: the owner's edit, else the generated
    /// prompt.
    private var promptText: String {
        draft.resolved(generated: generatedPrompt, key: draftKey)
    }

    /// With MCP the command is a few lines; the owner's own prompt follows it (D77), so leave room to see it. In a
    /// narrow column (the Review with AI side panel) the full prompt gets less height, so Open and Copy stay above
    /// the fold in a default-size window (B7); the field scrolls.
    private var fieldHeight: CGFloat {
        guard mode == .mcp else { return wide ? 240 : 170 }
        return model.promptLibrary.selected(for: scenario) == nil ? 96 : 190
    }

    /// The picked prompt leaves out `{{context}}` (D90): With MCP a task then has no command to claim it, and any
    /// prompt that names no pull request leaves the agent guessing.
    private var contextNote: String? {
        guard let prompt = model.promptLibrary.selected(for: scenario), !PromptTemplate.placesContext(prompt.body) else { return nil }
        if isTask, mode == .mcp {
            return "“\(prompt.name)” leaves out {{context}}, so there is no task or handoff code here and your agent can't claim "
                + "the task. Add {{context}} to the prompt, or copy the full prompt instead."
        }
        guard !PromptTemplate.locatesChangeRequest(prompt.body) else { return nil }
        return "“\(prompt.name)” leaves out {{context}}, so nothing here says which \(providerKind.changeRequestNoun) it is."
    }

    private var editablePrompt: Binding<String> {
        Binding(get: { promptText }, set: { draft.edit($0, generated: generatedPrompt, key: draftKey) })
    }

    var body: some View {
        if model.handoffCollapsed {
            compact
        } else if wide {
            HStack(alignment: .top, spacing: 22) {
                controls
                TerminalPreview(model: model, target: target, agent: agentKind, prompt: promptText)
                    .frame(width: 250)
            }
        } else {
            // The terminal preview is illustration only; below the controls it just makes the panel taller.
            controls
        }
    }

    /// Collapsed: the title, the mode, Open and Copy, nothing else.
    private var compact: some View {
        VStack(alignment: .leading, spacing: 16) {
            header(showsMessage: false)
            setupBanner
            VStack(spacing: 10) {
                openButton(fullWidth: true)
                copyButton.buttonStyle(SecondaryButtonStyle(size: .tall, fullWidth: true))
            }
            modeLink
            agentNote
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func header(showsMessage: Bool) -> some View {
        HStack(alignment: .top, spacing: 16) {
            StepNumber(text: number)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .scaledFont(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if showsMessage, let message {
                    Text(message)
                        .scaledFont(.system(size: 13.5))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Button {
                withAnimation(.snappy(duration: 0.25)) { model.handoffCollapsed.toggle() }
            } label: {
                Image(systemName: model.handoffCollapsed ? "chevron.down" : "chevron.up")
            }
            .buttonStyle(IconButtonStyle(size: 30, filled: false))
            .help(model.handoffCollapsed ? "Show the command and agent options" : "Collapse to make room for the comment")
            .accessibilityLabel(model.handoffCollapsed ? "Expand agent handoff" : "Collapse agent handoff")
        }
    }

    /// MCP is allowed but not ready for the picked agent: one quiet line and the way to set it up (D130). Hidden
    /// under "Prompts only".
    @ViewBuilder private var setupBanner: some View {
        if let hint = setupHint {
            HStack(alignment: .center, spacing: 12) {
                Label(hint.message(agent: agentKind.shortName), systemImage: hint == .needsPro ? "checkmark.seal" : "powerplug")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(hint.actionTitle) { model.performMCPSetupHint(hint, agent: agentKind) }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .overlay(SmoothRect().strokeBorder(Theme.border, lineWidth: 1))
        }
    }

    /// With MCP set up, the full prompt stays one click away (an agent or a computer that isn't connected), and back.
    @ViewBuilder private var modeLink: some View {
        if model.mcpReady(for: agentKind) {
            Button(mode == .mcp ? "Copy full prompt instead" : "Use MCP instead") {
                if mode == .mcp {
                    model.useFullPrompt(true, for: target.subject)
                    copy()
                } else {
                    model.useFullPrompt(false, for: target.subject)
                }
            }
            .buttonStyle(PlainRowButtonStyle())
            .scaledFont(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.accentText)
            .help(mode == .mcp ? "For an agent or a computer without MergeCue MCP. You paste the answer back."
                : "The agent gets a short command and reports back on its own.")
        }
    }

    /// Without MCP: copy the pull request's details into the prompt, or only point the agent at it (D69).
    private var detailsToggle: some View {
        HStack(spacing: 6) {
            Toggle(isOn: Binding(get: { model.agentPromptIncludesDetails }, set: { model.agentPromptIncludesDetails = $0 })) {
                Text("Include \(providerKind.changeRequestNoun) details")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .fixedSize()
            Button { showsDetailsInfo.toggle() } label: {
                Image(systemName: "info.circle")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.plain)
            .help(detailsInfo)
            .accessibilityLabel("About \(providerKind.changeRequestNoun) details")
            .popover(isPresented: $showsDetailsInfo, arrowEdge: .bottom) {
                Text(detailsInfo)
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 280, alignment: .leading)
                    .padding(14)
            }
        }
    }

    private var detailsInfo: String {
        let noun = providerKind.changeRequestNoun
        return "On: the prompt carries the \(noun)'s title, author, description, comments and other details. "
            + "Turn it off when your agent can already read \(providerKind.displayName) \(noun)s on its own, through its MCP "
            + "connection, the API or a CLI. The prompt then only points it at the \(noun) (repository, number, link, branches "
            + "and head commit) and states the goal, so it isn't filled with text the agent can get itself."
    }

    // MARK: Open target (D71)

    private var openTarget: AgentOpenTarget { model.openTarget(for: agentKind) }
    private var desktopApp: DesktopAgentApp? { model.desktopApp(for: agentKind) }

    /// The prompt is longer than the desktop app takes through a link (Claude: about 14,000 characters).
    private var promptTooLongForLink: Bool {
        openTarget == .desktopApp && !DesktopAgentLink.fits(promptText, for: agentKind)
    }

    private var canOpen: Bool {
        guard directory != nil else { return false }
        return switch openTarget {
        case .terminal: detected?.canOpenTasks ?? false
        case .desktopApp: desktopApp != nil && !promptTooLongForLink
        }
    }

    /// "Open in Claude Code" (Terminal) or "Open in Claude" (the desktop app).
    private var openTitle: String {
        if openTarget == .desktopApp, let desktopApp { return "Open in \(desktopApp.name)" }
        return "Open in \(agentKind.shortName)"
    }

    private func openButton(fullWidth: Bool) -> some View {
        OpenSplitButton(isEnabled: canOpen, fullWidth: fullWidth, prominent: true, help: openHelp, action: open) {
            HStack(spacing: 9) {
                AgentMark(kind: agentKind, size: 16, monochrome: canOpen ? .white : nil)
                Text(openTitle)
                Image(systemName: openTarget == .desktopApp ? "macwindow" : "arrow.right")
                    .scaledFont(.system(size: 13, weight: .semibold))
            }
        } menu: {
            Section("Open \(agentKind.shortName) in") {
                Toggle("Terminal", isOn: Binding(get: { openTarget == .terminal },
                                                 set: { if $0 { model.setOpenTarget(.terminal, for: agentKind) } }))
                if let desktopApp {
                    Toggle("\(desktopApp.name) desktop app", isOn: Binding(get: { openTarget == .desktopApp },
                                                                            set: { if $0 { model.setOpenTarget(.desktopApp, for: agentKind) } }))
                } else {
                    Button("Desktop app: not found on this Mac") {}
                        .disabled(true)
                }
            }
        }
    }

    private var copyButton: some View {
        Button(action: copy) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.doc")
                Text(copyTitle)
            }
            .lineLimit(1)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            header(showsMessage: true)
            SegmentedTrack(options: AgentKind.allCases, selection: Binding(get: { agentKind }, set: { model.selectedAgentKind = $0 }), height: 44) { kind, selected in
                HStack(spacing: 10) {
                    AgentMark(kind: kind, size: 20)
                    Text(kind.shortName)
                        .scaledFont(.system(size: 14, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                }
            }
            .padding(.top, 20)
            .accessibilityLabel("Coding agent")
            setupBanner
                .padding(.top, 10)
            // The section title sits above its controls, so a narrow panel never squeezes it.
            VStack(alignment: .leading, spacing: 8) {
                Text(mode == .mcp ? "Command" : "Prompt")
                    .scaledFont(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
                // The picker and the details switch side by side when they fit; the switch drops below the picker
                // in a narrow column (the Review with AI side panel), which they used to overflow on both sides.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 8) {
                        PromptPicker(model: model, scenario: scenario, skillContext: skillContext)
                        Spacer(minLength: 8)
                        if mode == .standalone { detailsToggle }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        PromptPicker(model: model, scenario: scenario, skillContext: skillContext)
                        if mode == .standalone { detailsToggle }
                    }
                }
            }
            .padding(.top, 18)
            EditablePromptField(text: editablePrompt, height: fieldHeight, onCopy: copy)
                // A new field for each target, mode, details choice and picked prompt: TextEditor can keep showing
                // stale text when only its binding's value changes, which hid a newly picked prompt (D88).
                .id(draftKey)
                .padding(.top, 8)
            PromptFooter(model: model, isEdited: draft.isEdited(key: draftKey)) { draft.reset() }
                .padding(.top, 8)
            if let contextNote {
                note(symbol: "exclamationmark.triangle.fill", color: Theme.waitingText, text: contextNote)
                    .padding(.top, 8)
            }
            // Side by side when they fit; stacked in a narrow column (the Review with AI side panel, D72).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    openButton(fullWidth: false)
                    copyButton.fixedSize().buttonStyle(SecondaryButtonStyle(size: .tall))
                }
                VStack(spacing: 10) {
                    openButton(fullWidth: true)
                    copyButton.buttonStyle(SecondaryButtonStyle(size: .tall, fullWidth: true))
                }
            }
            .padding(.top, 16)
            modeLink
                .padding(.top, 12)
            agentNote
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func copy() {
        switch (target, mode) {
        case (.task(let record), .mcp):
            Task { await model.send(.copyHandoffCommand(record.id, agent: agentKind, prompt: promptText)) }
        case (.task, .standalone):
            model.copyToPasteboard(promptText, confirmation: AppModel.promptCopied(agent: agentKind.displayName))
        case (.review(let snapshot, _), _):
            model.copyToPasteboard(promptText, confirmation: "Review prompt copied. Paste it into \(agentKind.displayName).")
            model.markReviewStarted(snapshot.key)
        case (.thread, _):
            model.copyToPasteboard(promptText, confirmation: "Prompt copied. Paste it into \(agentKind.displayName).")
        }
    }

    private func open() {
        guard let directory else { return }
        let prompt = promptText
        let kind = agentKind
        if openTarget == .desktopApp {
            // The desktop app gets the same text Copy uses; it only fills in the prompt (D71).
            let opened = model.openInDesktopApp(kind, prompt: prompt, directory: directory)
            if opened, case .review(let snapshot, _) = target { model.markReviewStarted(snapshot.key) }
            return
        }
        switch (target, mode) {
        case (.task(let record), .mcp): Task { await model.send(.openInAgent(record.id, agent: kind, directory: directory, prompt: prompt)) }
        case (.task(let record), .standalone): Task { await model.send(.openPromptInAgent(record.id, agent: kind, directory: directory, prompt: prompt)) }
        case (.review(let snapshot, _), _):
            model.markReviewStarted(snapshot.key)
            Task { await model.send(.openReviewInAgent(snapshot.key, agent: kind, directory: directory, prompt: prompt)) }
        case (.thread(let snapshot, _, _), _):
            Task { await model.send(.openThreadPromptInAgent(snapshot.key, agent: kind, directory: directory, prompt: prompt)) }
        }
    }

    private var copyTitle: String { mode == .mcp ? "Copy command" : "Copy prompt" }

    private var openHelp: String {
        if openTarget == .desktopApp, let desktopApp {
            guard let directory else { return "Map \(repoFullPath) to its folder in Settings › Repositories to open \(desktopApp.name) there." }
            if promptTooLongForLink {
                return "This prompt is too long for a \(desktopApp.name) link. Use \(copyTitle)."
            }
            let confirm = agentKind == .claudeCode ? " Claude asks you to confirm the folder." : ""
            return "Opens the \(desktopApp.name) desktop app on \(UIFormat.abbreviatedPath(directory)) with the prompt filled in. "
                + "Press Return there to start.\(confirm)"
        }
        guard let detected else { return "\(agentKind.shortName) wasn't found on this Mac. Use \(copyTitle)." }
        guard detected.canOpenTasks else { return "Opening \(detected.name) isn't verified yet. Use \(copyTitle)." }
        guard let directory else { return "Map \(repoFullPath) to its folder in Settings › Repositories to open \(detected.name) there." }
        return "Opens \(detected.name) in \(UIFormat.abbreviatedPath(directory))"
    }

    // MARK: Notes

    @ViewBuilder
    private var agentNote: some View {
        if directory == nil {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                note(symbol: "folder.badge.questionmark", color: Theme.waitingText,
                     text: "MergeCue doesn't know where \(repoFullPath) is on this Mac, so it can't open your agent there. Map it, or use \(copyTitle).")
                Button("Map…") { model.showSettings(.repositories) }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
            }
            .padding(.bottom, 4)
        }
        if promptTooLongForLink, let desktopApp, let limit = DesktopAgentLink.maxPromptCharacters(for: agentKind) {
            note(symbol: "exclamationmark.triangle.fill", color: Theme.waitingText,
                 text: "This prompt has \(promptText.count.formatted()) characters, more than a \(desktopApp.name) link takes "
                    + "(about \(limit.formatted())). Use \(copyTitle) and paste it there, or open it in Terminal.")
                .padding(.bottom, 4)
        }
        switch mode {
        case .standalone:
            note(symbol: "info.circle", color: Theme.textSecondary, text: standaloneNote)
        case .mcp:
            VStack(alignment: .leading, spacing: 8) {
                if !model.mcpCanReadAnyChangeRequest, !isTask, !hasReviewTask {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        note(symbol: "lock.shield", color: Theme.waitingText,
                             text: "MergeCue MCP only shares pull requests of your tasks. Allow reads of the whole inbox to hand this one over with MCP, or copy the full prompt instead.")
                        Button("Allow") { Task { await model.send(.setAgentReadAccess(.allInbox)) } }
                            .buttonStyle(SecondaryButtonStyle(size: .small))
                            .fixedSize()
                            .help("Settings › Agents › Agent read access: Whole inbox")
                    }
                }
                registrationNote
            }
        }
    }

    private var standaloneNote: String {
        if !model.agentPromptIncludesDetails {
            let reads = "Your agent reads the \(providerKind.changeRequestNoun) itself through its own \(providerKind.displayName) access."
            return switch target {
            case .task: reads + " When the agent is done, paste its answer back here."
            case .review, .thread: reads
            }
        }
        let everything = "Everything the agent needs is in the prompt."
        return switch target {
        case .task: everything + " When the agent is done, paste its answer back here."
        case .review, .thread: everything
        }
    }

    @ViewBuilder
    private var registrationNote: some View {
        if let detected, !detected.mcpRegistration.isVerified {
            note(symbol: "exclamationmark.triangle.fill", color: Theme.waitingText,
                 text: "\(detected.name) is set up but not verified yet. Verify it in Settings › Agents.")
        }
    }

    private func note(symbol: String, color: Color, text: String) -> some View {
        Label(text, systemImage: symbol)
            .scaledFont(.system(size: 12))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}
