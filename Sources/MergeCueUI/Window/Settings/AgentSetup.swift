import AgentHandoff
import MergeCueCore
import SwiftUI

// The agent setup wizard (Settings › Agents and the setup assistant): detect → review the exact registration
// (command, config snippet, files touched, backup) → explicit "Register" consent → verify through the helper
// (`tools/list` + a read-only round trip) → only then "Connected". "Copy command" is always available.

/// Settings › Agents.
struct AgentsSettings: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("MergeCue hands tasks to the coding agent you already use. It never runs a model itself and never edits your agent's configuration without your consent and a backup.")
                .scaledFont(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            AgentIntegrationCard(model: model)
            // Prompts only: no registration, read access or backups (MCP is refused anyway). No AI: the picker only.
            if model.mcpEnabled {
                AgentSetupList(model: model)
                AgentReadAccessCard(model: model)
            }
            if model.aiEnabled {
                CustomInstructionsCard(model: model)
                PromptLibraryCard(model: model)
                if model.skillsAvailable { SkillsSettingsCard(model: model) }
            }
            if model.mcpEnabled {
                AgentBackupsCard(model: model)
            }
        }
    }
}

/// Settings › Agents › configuration backups (S10): count + delete.
struct AgentBackupsCard: View {
    let model: AppModel
    @State private var confirmDelete = false

    var body: some View {
        let count = model.state.runtime?.agentBackupCount ?? 0
        Card("Configuration backups", systemImage: "archivebox") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(count == 0
                     ? "No backups of your agents' configuration are kept."
                     : "\(count) backup\(count == 1 ? "" : "s") of your agents' configuration (the last \(AgentConfigBackups.keepPerAgent) per agent are kept).")
                    .scaledFont(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Delete Backups…") { confirmDelete = true }
                    .disabled(count == 0)
            }
        }
        .confirmationDialog("Delete agent configuration backups?", isPresented: $confirmDelete) {
            Button("Delete Backups", role: .destructive) { Task { await model.send(.deleteAgentConfigBackups) } }
        } message: {
            Text("The backups are copies of your agents' config files taken before MergeCue changed them. They may contain other MCP servers' settings. This can't be undone.")
        }
    }
}

/// Settings › Agents › "Agent read access" (S3): what MCP read tools may return.
struct AgentReadAccessCard: View {
    let model: AppModel

    var body: some View {
        Card("Agent read access", systemImage: "lock.shield") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Agents can read", selection: Binding(
                    get: { model.state.agentReadAccess },
                    set: { access in Task { await model.send(.setAgentReadAccess(access)) } }
                )) {
                    ForEach(AgentReadAccess.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.radioGroup)
                Text(model.state.agentReadAccess.explanation)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One card per supported agent (detected or not) + a re-detect button.
struct AgentSetupList: View {
    let model: AppModel
    @State private var isDetecting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(AgentKind.allCases, id: \.self) { kind in
                AgentSetupCard(model: model, kind: kind, agent: model.state.agents.first { $0.kind == kind })
            }
            HStack(spacing: 8) {
                Button {
                    isDetecting = true
                    Task {
                        await model.send(.refreshAgents)
                        isDetecting = false
                    }
                } label: {
                    Label("Detect agents again", systemImage: "arrow.clockwise")
                }
                .disabled(isDetecting)
                if isDetecting { ProgressView().controlSize(.small) }
            }
            if let home = model.state.runtime?.helperHome {
                Label("This MergeCue uses MERGECUE_HOME=\(home). Agents must run the helper with the same variable to reach it.",
                      systemImage: "exclamationmark.triangle")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Detect / register / verify one agent.
struct AgentSetupCard: View {
    let model: AppModel
    let kind: AgentKind
    let agent: AgentStatus?
    @State private var plan: MCPRegistrationPlan?
    @State private var verification: AgentVerification?
    @State private var busy = false
    /// "Fix Registration" in progress (B3): step 1 removes the entry for the other copy, step 2 registers this one.
    /// Each step is its own reviewed plan and its own consent click.
    @State private var fixing = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                header
                if let agent {
                    registration(agent)
                    ThemeDivider()
                    verify(agent)
                } else {
                    Text("\(kind.displayName) wasn't found on this Mac (login shell PATH and the usual install locations). Install it, then detect again. Or copy the command and run it yourself.")
                        .scaledFont(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    CommandBlock(text: genericCommand.command)
                    if let note = genericCommand.note {
                        Text(note)
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.waitingText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Copy command") { model.copyToPasteboard(genericCommand.command, confirmation: "Command copied") }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            AgentMark(kind: kind, size: 26)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(kind.displayName)\(agent?.version.map { " \($0)" } ?? "")").scaledFont(.headline)
                Text(agent?.path ?? "Not detected").scaledFont(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if let agent {
                Chip(text: agent.mcpRegistration.displayText,
                     symbol: agent.mcpRegistration.isVerified ? "checkmark.seal.fill" : "exclamationmark.triangle",
                     tone: agent.mcpRegistration.isVerified ? .success : .attention)
            } else {
                Chip(text: "Not installed", symbol: "minus.circle", tone: .neutral)
            }
        }
    }

    // MARK: Step 1 — registration

    @ViewBuilder
    private func registration(_ agent: AgentStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            StepTitle(number: "1", title: "Register MergeCue MCP", done: agent.mcpRegistration.isRegistered)
            if let plan {
                if fixing {
                    Text(RegistrationFixCopy.stepNote(plan.action, agent: kind.displayName))
                        .scaledFont(.callout.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PlanReview(plan: plan)
                HStack(spacing: 8) {
                    Button(RegistrationFixCopy.applyTitle(plan.action, fixing: fixing)) {
                        // The owner reviewed the plan above: this click is the explicit consent.
                        let consent = RegistrationConsent.userConfirmed(plan)
                        busy = true
                        Task {
                            if await model.send(.applyAgentRegistration(plan, consent)) != nil {
                                self.plan = nil
                                // Fix, step 2: the old entry is gone; show the registration of this copy to approve.
                                if fixing, plan.action == .unregister {
                                    self.plan = await model.send(.prepareAgentRegistration(kind, .register))?.registrationPlan
                                }
                                if self.plan == nil { fixing = false }
                            }
                            busy = false
                        }
                    }
                    .buttonStyle(GradientButtonStyle(size: .small))
                    .disabled(busy || model.mode == .preview)
                    .help("Runs exactly the command above after backing up the files it touches")
                    Button("Copy command") { model.copyToPasteboard(plan.displayCommand, confirmation: "Command copied. Run it yourself in Terminal") }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                    Button("Cancel") {
                        self.plan = nil
                        fixing = false
                    }
                    .buttonStyle(.link)
                }
            } else {
                Text(statusText(agent))
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = agent.mcpRegistration.technicalDetail {
                    TechnicalDetails(text: detail)
                }
                HStack(spacing: 8) {
                    if agent.mcpRegistration.needsFix {
                        // One primary: fixing comes first; "Copy command" stays for doing it by hand.
                        Button("Fix Registration…") { startFix() }
                            .buttonStyle(GradientButtonStyle(size: .small))
                            .disabled(busy)
                            .help("Removes the entry for the other copy, then registers this one. You approve each change.")
                    } else if agent.mcpRegistration.isRegistered {
                        Button("Remove registration…") { loadPlan(.unregister) }
                            .buttonStyle(SecondaryButtonStyle(size: .small))
                            .disabled(busy)
                    } else if case .unreadable = agent.mcpRegistration {
                        Button("Check Again") {
                            busy = true
                            Task {
                                await model.send(.refreshAgents)
                                busy = false
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .disabled(busy)
                    } else {
                        Button("Review setup…") { loadPlan(.register) }
                            .buttonStyle(GradientButtonStyle(size: .small))
                            .disabled(busy)
                    }
                    Button(agent.mcpRegistration.needsFix ? "Copy commands" : "Copy command") {
                        let needsFix = agent.mcpRegistration.needsFix
                        Task {
                            // A fix by hand is the same two steps: remove the old entry, then add this copy.
                            var commands: [String] = []
                            if needsFix, let remove = await model.send(.prepareAgentRegistration(kind, .unregister))?.registrationPlan {
                                commands.append(remove.displayCommand)
                            }
                            if let add = await model.send(.prepareAgentRegistration(kind, .register))?.registrationPlan {
                                commands.append(add.displayCommand)
                            }
                            guard !commands.isEmpty else { return }
                            model.copyToPasteboard(commands.joined(separator: "\n"),
                                                   confirmation: commands.count == 1 ? "Command copied. Run it yourself in Terminal"
                                                       : "Commands copied. Run them yourself in Terminal, in order")
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    if busy { ProgressView().controlSize(.small) }
                }
            }
        }
        .task(id: model.pendingRegistrationFix) {
            // "Fix Registration" from a handoff (B3) lands here and starts this agent's fix.
            guard model.pendingRegistrationFix == kind else { return }
            model.pendingRegistrationFix = nil
            if agent.mcpRegistration.needsFix { startFix() }
        }
    }

    private func statusText(_ agent: AgentStatus) -> String {
        switch agent.mcpRegistration {
        case .registered: "Registered with this Mac's MergeCue helper (user scope)."
        case .notRegistered: "MergeCue adds a user-scope MCP server named “mergecue” with \(kind.displayName)'s own CLI. You review the exact command, the config it writes and the backup location first."
        case .registeredElsewhere, .unreadable, .needsAttention: agent.mcpRegistration.explanation(agent: kind.displayName)
        }
    }

    /// Step 1 of the fix: review removing the entry that points to the other copy.
    private func startFix() {
        fixing = true
        loadPlan(.unregister)
    }

    private func loadPlan(_ action: RegistrationAction) {
        busy = true
        Task {
            plan = await model.send(.prepareAgentRegistration(kind, action))?.registrationPlan
            if plan == nil { fixing = false }
            busy = false
        }
    }

    // MARK: Step 2 — verification

    @ViewBuilder
    private func verify(_ agent: AgentStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            StepTitle(number: "2", title: "Verify the connection", done: agent.mcpRegistration.isVerified)
            Text("Starts the bundled mergecue-mcp like \(kind.displayName) does, lists its tools and makes one read-only call. Nothing is written.")
                .scaledFont(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let verification {
                VStack(alignment: .leading, spacing: 3) {
                    Label(verification.succeeded ? "Connected" : "Not connected",
                          systemImage: verification.succeeded ? "checkmark.seal.fill" : "xmark.octagon")
                        .foregroundStyle(verification.succeeded ? Theme.mint : Theme.critical)
                        .scaledFont(.callout.weight(.semibold))
                    Text("tools/list: \(verification.toolCount) tools\(verification.missingTools.isEmpty ? "" : " (missing \(verification.missingTools.joined(separator: ", ")))") · \(verification.roundTrip)")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if case .registered(let verifiedAt?) = agent.mcpRegistration {
                Text("Verified \(UIFormat.relative(from: verifiedAt, now: model.now)).").scaledFont(.caption).foregroundStyle(Theme.textSecondary)
            }
            Button("Verify") {
                busy = true
                Task {
                    verification = await model.send(.verifyAgent(kind))?.verification
                    busy = false
                }
            }
            .buttonStyle(SecondaryButtonStyle(size: .small))
            .disabled(busy || !agent.mcpRegistration.isRegistered || model.mode == .preview)
            .help(agent.mcpRegistration.isRegistered ? "Run tools/list and a read-only round trip" : "Register first")
        }
    }

    /// The manual route (F2): never a disk image or translocated helper path.
    private var genericCommand: (command: String, note: String?) {
        ManualMCPCommand.make(for: kind, runningHelper: model.state.runtime?.helperPath)
    }
}

/// Everything the owner consents to: command, resulting config, touched files, backup folder.
struct PlanReview: View {
    let plan: MCPRegistrationPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            labeled("Command MergeCue will run") { CommandBlock(text: plan.displayCommand) }
            labeled(plan.action == .register ? "Configuration it adds" : "Configuration it removes") { CommandBlock(text: plan.configSnippet) }
            labeled("Files it changes") {
                Text(plan.filesTouched.map { UIFormat.abbreviatedPath(MergeCuePaths.fileSystemPath($0)) }.joined(separator: "\n"))
                    .scaledFont(.caption.monospaced())
                    .textSelection(.enabled)
            }
            labeled("Backed up first to") {
                Text(UIFormat.abbreviatedPath(MergeCuePaths.fileSystemPath(plan.backupDirectory)))
                    .scaledFont(.caption.monospaced())
                    .textSelection(.enabled)
                Text("MergeCue keeps the last \(AgentConfigBackups.keepPerAgent) backups per agent; delete them any time in Settings › Agents.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func labeled(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).scaledFont(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            content()
        }
    }
}

/// Monospaced, selectable command/config text.
struct CommandBlock: View {
    var text: String

    var body: some View {
        Text(text)
            .scaledFont(.caption.monospaced())
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground(Theme.surfaceSunken)
    }
}

/// "① Register MergeCue MCP ✓".
struct StepTitle: View {
    var number: String
    var title: String
    var done: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(number)
                .scaledFont(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(done ? Theme.mint : Theme.blue))
            Text(title).scaledFont(.callout.weight(.semibold))
            if done { Image(systemName: "checkmark").foregroundStyle(Theme.mint).scaledFont(.caption.weight(.bold)) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(title)\(done ? ", done" : "")")
    }
}

/// Copy for the two-step "Fix Registration" (B3). Pure, so tests read it.
enum RegistrationFixCopy {
    static func stepNote(_ action: RegistrationAction, agent: String) -> String {
        switch action {
        case .unregister: "Step 1 of 2: remove the entry that points \(agent) to the other copy of MergeCue."
        case .register: "Step 2 of 2: register this copy of MergeCue with \(agent)."
        }
    }

    static func applyTitle(_ action: RegistrationAction, fixing: Bool) -> String {
        switch action {
        case .register: "Register"
        case .unregister: fixing ? "Remove Old Entry" : "Remove"
        }
    }
}

/// A path or CLI message behind a plain-language status, collapsed by default (B3).
struct TechnicalDetails: View {
    var text: String
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Text(text)
                .scaledFont(.caption.monospaced())
                .foregroundStyle(Theme.textSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        } label: {
            Text("Details")
                .scaledFont(.caption.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
