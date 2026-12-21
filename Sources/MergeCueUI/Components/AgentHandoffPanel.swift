import MergeCueCore
import SwiftUI

/// What a handoff gives the agent (D60): a task (investigate or fix) or someone else's pull request to review.
enum HandoffTarget {
    case task(TaskRecord)
    case review(ChangeRequestSnapshot, ReviewFocus)
    /// One thread of your own change request (D76).
    case thread(ChangeRequestSnapshot, ReviewThread, ThreadAIGoal)
}

/// "1 Open in your coding agent": With MCP / Without MCP tabs, the agent picker, the exact command or prompt,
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
    private var mode: AgentPromptMode { model.agentPromptMode }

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
                + "the task. Add {{context}} to the prompt, or use Without MCP."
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
            modeTabs
            VStack(spacing: 10) {
                primaryButtons(fullWidth: true)
                copyButton.buttonStyle(SecondaryButtonStyle(size: .tall, fullWidth: true))
            }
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

    /// "With MCP" (the agent fetches context through MergeCue) / "Without MCP" (everything in the prompt). Hidden
    /// when the agent integration is "Prompts only": the prompt is the only way.
    @ViewBuilder private var modeTabs: some View {
        if model.mcpEnabled { mcpTabs }
    }

    private var mcpTabs: some View {
        UnderlineTabs(options: AgentPromptMode.allCases.map { ($0, $0.title, nil) },
                      selection: Binding(get: { model.agentPromptMode }, set: { model.agentPromptMode = $0 }))
            .accessibilityLabel("How the agent gets the context")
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

    /// With MCP, an agent set up with another copy of MergeCue can't reach this one (B3): fixing that is the primary
    /// and Open steps down. Without MCP the registration doesn't matter.
    private var registrationNeedsFix: Bool {
        mode == .mcp && (detected?.mcpRegistration.needsFix ?? false)
    }

    @ViewBuilder
    private func primaryButtons(fullWidth: Bool) -> some View {
        if registrationNeedsFix {
            Button { model.fixAgentRegistration(agentKind) } label: {
                Label("Fix Registration…", systemImage: "wrench.and.screwdriver")
                    .lineLimit(1)
            }
            .buttonStyle(GradientButtonStyle(size: .tall, fullWidth: fullWidth))
            .help("\(agentKind.displayName) points to another copy of MergeCue. Fix it in Settings › Agents.")
        }
        openButton(fullWidth: fullWidth)
    }

    private func openButton(fullWidth: Bool) -> some View {
        OpenSplitButton(isEnabled: canOpen, fullWidth: fullWidth, prominent: !registrationNeedsFix, help: openHelp, action: open) {
            HStack(spacing: 9) {
                AgentMark(kind: agentKind, size: 16, monochrome: canOpen && !registrationNeedsFix ? .white : nil)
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
            modeTabs
                .padding(.top, 20)
            SegmentedTrack(options: AgentKind.allCases, selection: Binding(get: { agentKind }, set: { model.selectedAgentKind = $0 }), height: 44) { kind, selected in
                HStack(spacing: 10) {
                    AgentMark(kind: kind, size: 20)
                    Text(kind.shortName)
                        .scaledFont(.system(size: 14, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                }
            }
            .padding(.top, 18)
            .accessibilityLabel("Coding agent")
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
                    primaryButtons(fullWidth: false)
                    copyButton.fixedSize().buttonStyle(SecondaryButtonStyle(size: .tall))
                }
                VStack(spacing: 10) {
                    primaryButtons(fullWidth: true)
                    copyButton.buttonStyle(SecondaryButtonStyle(size: .tall, fullWidth: true))
                }
            }
            .padding(.top, 16)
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
            model.copyToPasteboard(promptText, confirmation: "Prompt copied. Paste it into \(agentKind.displayName). "
                + "MergeCue doesn't track the agent from here: mark the task done when it's finished.")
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
                if isTask, !model.allows(.mcpTaskLoop) {
                    // The engine refuses claim_task on Free (D96); Without MCP still hands the task over.
                    note(symbol: "checkmark.seal", color: Theme.waitingText,
                         text: "Handing tasks over MCP is part of MergeCue Pro. Use Without MCP to give your agent this task with a prompt.")
                }
                if !model.mcpCanReadAnyChangeRequest, !isTask, !hasReviewTask {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        note(symbol: "lock.shield", color: Theme.waitingText,
                             text: "MergeCue MCP only shares pull requests of your tasks. Allow reads of the whole inbox to hand this one over with MCP, or use Without MCP.")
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
            case .task: reads + " MergeCue won't see the agent's progress: mark the task done when it's finished."
            case .review, .thread: reads
            }
        }
        let everything = model.mcpEnabled ? "Everything is in the prompt, no MCP setup needed." : "Everything the agent needs is in the prompt."
        return switch target {
        case .task: everything + " MergeCue won't see the agent's progress: mark the task done when it's finished."
        case .review, .thread: everything
        }
    }

    @ViewBuilder
    private var registrationNote: some View {
        if let detected {
            if !detected.mcpRegistration.isVerified {
                note(symbol: "exclamationmark.triangle.fill", color: Theme.waitingText,
                     text: HandoffRegistrationCopy.note(detected.mcpRegistration, agent: detected.name))
            }
        } else {
            note(symbol: "exclamationmark.triangle.fill", color: Theme.waitingText,
                 text: "\(agentKind.shortName) wasn't detected on this Mac. Copy the command into any MCP-capable agent, or use Without MCP.")
        }
    }

    private func note(symbol: String, color: Color, text: String) -> some View {
        Label(text, systemImage: symbol)
            .scaledFont(.system(size: 12))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A terminal-style illustration of what to run. Not live output: it lists only context MergeCue really has.
struct TerminalPreview: View {
    let model: AppModel
    let target: HandoffTarget
    var agent: AgentKind
    var prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(hex: UInt32($0))).frame(width: 11, height: 11) }
                Spacer()
                Text(agent.shortName)
                    .scaledFont(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: 0xC9D1E0))
                Spacer()
                Color.clear.frame(width: 47, height: 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 34)
            .background(Color.black.opacity(0.25))
            VStack(alignment: .leading, spacing: 4) {
                line("> ", firstSentence, prompt: true)
                    .padding(.bottom, 8)
                ForEach(Array(comments.enumerated()), id: \.offset) { comment($0.element) }
                HStack(spacing: 6) {
                    Text(">").foregroundStyle(Theme.cyan)
                    Rectangle().fill(Color(hex: 0xE6EAF2)).frame(width: 8, height: 15)
                }
                .padding(.top, 10)
            }
            .scaledFont(.system(size: 11.5, design: .monospaced))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A dark terminal on glass: the tint keeps its light text readable in light mode too.
        .background(Theme.terminalBackground.opacity(0.82))
        .clipShape(SmoothRect())
        .glassCard()
        .help("Illustration of the handoff, not live output from your agent.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the handoff in \(agent.shortName). Illustration, not live output.")
    }

    /// The commented lines under the command.
    private var comments: [String] {
        switch target {
        case .task(let record):
            let ready = Presentation.handoffContext(record, state: model.state).filter { $0.status == .ready }.map { "- \($0.title)" }
            if model.agentPromptMode == .mcp {
                return ["MergeCue has prepared the context", "for this task, including:"] + ready
                    + ["", "The agent will start working", "after you run this command."]
            }
            if !model.agentPromptIncludesDetails {
                return ["The prompt points the agent", "at the \(record.task.origin.providerKind.changeRequestNoun). It reads", "the details with its own access.",
                        "", "Mark the task done", "when the agent finishes."]
            }
            return ["The prompt carries the context", "itself, including:"] + ready + ["", "Mark the task done", "when the agent finishes."]
        case .review(_, let focus):
            let points = switch focus {
            case .full: ["- business logic gaps", "- edge cases and performance", "- codebase parity and nits"]
            case .conventions: ["- code and design patterns", "- architecture and naming", "- nits"]
            case .logic: ["- bugs and logic gaps", "- edge cases", "- performance"]
            }
            return ["The agent reviews the changes for:"] + points + ["", "Findings only. Nothing is", "changed or published."]
        case .thread(_, _, let goal):
            let points = switch goal {
            case .address: ["- reads the thread and its code", "- makes the change it asks for", "- runs the relevant tests"]
            case .tests: ["- reads the thread and its code", "- writes focused tests", "- runs them"]
            }
            return ["The agent works in your checkout:"] + points + ["", "Nothing is committed,", "pushed or posted."]
        }
    }

    private var firstSentence: String {
        let first = prompt.split(separator: "\n").first.map(String.init) ?? prompt
        return first.split(separator: ".").first.map(String.init) ?? first
    }

    private func line(_ prefix: String, _ text: String, prompt: Bool) -> some View {
        (Text(prefix).foregroundStyle(Theme.cyan) + Text(text).foregroundStyle(Color(hex: 0xE6EAF2)))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func comment(_ text: String) -> some View {
        Text("# " + text)
            .foregroundStyle(Color(hex: 0x98A2B6))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The handoff's registration note in plain language (B3): no paths, one next step. Pure, so tests read it.
enum HandoffRegistrationCopy {
    static func note(_ state: MCPConnectionState, agent: String) -> String {
        switch state {
        case .registeredElsewhere:
            "\(agent) points to another copy of MergeCue, so this task wouldn't reach it. Fix the registration, or use Without MCP."
        case .notRegistered:
            "\(agent) isn't set up for MergeCue MCP yet. Set it up in Settings › Agents, or use Without MCP."
        case .registered:
            "\(agent) is set up but not verified yet. Verify it in Settings › Agents, or use Without MCP."
        case .unreadable:
            "MergeCue couldn't check how \(agent) is set up. Check it in Settings › Agents, or use Without MCP."
        case .needsAttention(let message):
            "\(message) Or use Without MCP."
        }
    }
}
