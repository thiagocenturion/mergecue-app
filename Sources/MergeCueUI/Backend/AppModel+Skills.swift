import AgentHandoff
import Foundation
import MergeCueCore

/// Where the prompt editor was opened from, so skills of that repository come first and matching ones are
/// suggested (D106).
public struct SkillEditorContext: Sendable, Hashable {
    /// The checkout of the pull request being handed off, when it is mapped.
    public var repositoryPath: String?
    /// What the handoff is about, for "Suggested for this task" (never sent anywhere).
    public var taskText: String

    public init(repositoryPath: String? = nil, taskText: String = "") {
        self.repositoryPath = repositoryPath
        self.taskText = taskText
    }

    public static let none = SkillEditorContext()
}

/// The owner's Claude Code and Codex skills in prompts (D106): consent per scope, reading the skill folders,
/// suggestions, rendering a skill for the chosen agent, and saving an edited `SKILL.md` after confirmation.
extension AppModel {
    /// The skills UI shows only with AI on (Prompts only and MCP), never under No AI.
    public var skillsAvailable: Bool {
        aiEnabled && (environment.skillDiscovery != nil || showsPreviewSkills)
    }

    /// The owner allowed at least one scope, and AI is on.
    public var skillsAllowed: Bool { skillsAvailable && (skillAccess?.allowsAny ?? false) }

    /// Skills the editor offers: none unless allowed.
    public var visibleSkills: SkillCatalog { skillsAllowed ? skillCatalog : .empty }

    /// The consent card's Allow, or a Settings toggle: remembers the scopes and reads the folders they allow.
    public func setSkillAccess(_ access: SkillAccess, repositoryPath: String? = nil) async {
        skillAccess = access
        skillCatalog = skillCatalog.restricted(to: access)
        await refreshSkills(repositoryPath: repositoryPath)
    }

    /// Reads the allowed skill folders again (off the main thread). Reads nothing without consent or under No AI.
    public func refreshSkills(repositoryPath: String? = nil) async {
        guard let access = skillAccess, access.allowsAny, aiEnabled, let discovery = environment.skillDiscovery else {
            if !showsPreviewSkills { skillCatalog = .empty }
            return
        }
        let repositories = skillRepositories(preferring: repositoryPath)
        let catalog = await Task.detached(priority: .userInitiated) {
            discovery.discover(access: access, repositories: repositories)
        }.value
        // The owner may have revoked a scope while the folders were read.
        skillCatalog = catalog.restricted(to: skillAccess ?? .none)
    }

    /// Mapped checkouts whose skills may be read: the one being handed off first, then the others.
    func skillRepositories(preferring path: String?) -> [SkillRepository] {
        var repositories: [SkillRepository] = []
        func add(_ path: String, name: String) {
            guard path.hasPrefix("/"), !repositories.contains(where: { $0.path == path }) else { return }
            repositories.append(SkillRepository(path: path, name: name))
        }
        let mappings = state.mappings.filter { $0.confidence != .mismatch }
        if let path {
            let name = mappings.first { $0.checkoutPath == path }.map { Self.repositoryName($0.repoFullPath) }
            add(path, name: name ?? URL(filePath: path).lastPathComponent)
        }
        for mapping in mappings.sorted(by: { $0.repoFullPath < $1.repoFullPath }) {
            add(mapping.checkoutPath, name: Self.repositoryName(mapping.repoFullPath))
        }
        return repositories
    }

    static func repositoryName(_ fullPath: String) -> String {
        fullPath.split(separator: "/").last.map(String.init) ?? fullPath
    }

    /// "Suggested for this task": skills matching the scenario and what the handoff is about.
    public func suggestedSkills(for scenario: PromptScenario, context: SkillEditorContext) -> [AgentSkill] {
        SkillSuggester.suggestions(for: scenario.skillKeywords + " " + context.taskText, in: visibleSkills.skills)
    }

    /// How `{{skill:name}}` reads in a prompt for the chosen agent (`/name` for Claude Code, `$name` for Codex).
    /// Repository skills resolve only from `repositoryPath`, the checkout being handed off (S2-M1).
    func skillInstruction(_ name: String, repositoryPath: String?) -> String {
        let agent = effectiveAgentKind
        let skill = visibleSkills.skill(named: name, for: agent, repositoryPath: repositoryPath)
        return SkillInvocation.instruction(name: name, skill: skill, target: agent)
    }

    /// What a handoff is about, in words, for skill suggestions (never leaves the Mac).
    func skillTaskText(_ snapshot: ChangeRequestSnapshot?, extra: [String] = []) -> String {
        ([snapshot?.summary.title ?? ""] + extra).joined(separator: " ")
    }

    // MARK: Editing a skill

    /// The file's current text, read from disk for the editor; nil when it can't be read.
    public func skillFileText(_ skill: AgentSkill) -> String? {
        guard skillsAllowed else { return nil }
        if showsPreviewSkills { return skill.text }
        return SkillFileWriter().currentText(of: skill)
    }

    /// Writes the owner's edit after they saw the diff and confirmed. The only file the skills feature writes.
    public func saveSkill(_ skill: AgentSkill, original: String, edited: String, repositoryPath: String? = nil) async throws(SkillWriteError) {
        guard skillsAllowed, skillAccess?.allows(skill.scope) == true,
              visibleSkills.skills.contains(where: { $0.fileURL == skill.fileURL }) else { throw .notASkillFile }
        try SkillFileWriter().write(edited, to: skill, expectedOriginal: original)
        showBanner(.success, "Saved the \(skill.name) skill.")
        await refreshSkills(repositoryPath: repositoryPath ?? skill.repository?.path)
    }

    public func revealSkill(_ skill: AgentSkill) {
        guard skillsAllowed else { return }
        environment.revealInFinder(skill.fileURL)
    }
}

extension PromptScenario {
    /// Words that describe the scenario, for matching skills.
    var skillKeywords: String {
        switch self {
        case .review: "review code quality conventions security performance bugs"
        case .address: "address feedback review comments fix refactor"
        case .tests: "write tests testing test coverage"
        }
    }
}
