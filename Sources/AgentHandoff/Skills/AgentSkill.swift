import Foundation
import MergeCueCore

/// Where a skill comes from (D106): the owner's own skill folders, or a repository's checkout.
public enum SkillScope: String, Sendable, Hashable, Codable, CaseIterable {
    /// `~/.claude/skills`, `~/.agents/skills`, `$CODEX_HOME/skills`.
    case global
    /// `<checkout>/.claude/skills`, `<checkout>/.agents/skills`. Written by anyone who can push: untrusted.
    case repository
}

/// What the owner allowed MergeCue to read (D106). Nothing is read for a scope that is not allowed.
public struct SkillAccess: Sendable, Hashable, Codable {
    public var global: Bool
    public var repository: Bool

    public init(global: Bool, repository: Bool) {
        self.global = global
        self.repository = repository
    }

    public static let none = SkillAccess(global: false, repository: false)
    public static let all = SkillAccess(global: true, repository: true)

    public func allows(_ scope: SkillScope) -> Bool {
        switch scope {
        case .global: global
        case .repository: repository
        }
    }

    public var allowsAny: Bool { global || repository }
}

/// A checkout whose skill folders may be read.
public struct SkillRepository: Sendable, Hashable, Codable {
    /// Absolute path of the checkout.
    public var path: String
    /// Short name shown in the editor ("api").
    public var name: String

    public init(path: String, name: String) {
        self.path = path
        self.name = name
    }
}

/// A `SKILL.md` found in a known skill folder (D106). Read-only data: MergeCue never runs a skill, it only names it
/// in a prompt. Repository skills are untrusted text.
public struct AgentSkill: Sendable, Hashable, Codable, Identifiable {
    public var agent: AgentKind
    public var scope: SkillScope
    /// How the agent invokes it (`/name` in Claude Code, `$name` in Codex).
    public var name: String
    /// From the frontmatter, else the first paragraph of the instructions. Bounded.
    public var description: String
    /// Named inputs the skill expects (Claude Code `arguments`, else the names in `argument-hint`).
    public var arguments: [String]
    public var argumentHint: String?
    /// The `SKILL.md` file.
    public var fileURL: URL
    /// The skill folder it was found in (resolved); writes never leave it.
    public var folderURL: URL
    /// The checkout, for repository skills.
    public var repository: SkillRepository?
    public var modifiedAt: Date?
    /// The whole file as read (bounded by `SkillDiscovery.Limits.maxFileBytes`).
    public var text: String
    /// Invisible or bidi characters in the file ("U+202E ×2"), or nil.
    public var invisibleCharacters: String?

    public init(agent: AgentKind, scope: SkillScope, name: String, description: String, arguments: [String] = [],
                argumentHint: String? = nil, fileURL: URL, folderURL: URL, repository: SkillRepository? = nil,
                modifiedAt: Date? = nil, text: String) {
        self.agent = agent
        self.scope = scope
        self.name = name
        self.description = description
        self.arguments = arguments
        self.argumentHint = argumentHint
        self.fileURL = fileURL
        self.folderURL = folderURL
        self.repository = repository
        self.modifiedAt = modifiedAt
        self.text = text
        self.invisibleCharacters = InvisibleText.summary(text).map(\.codes)
    }

    public var id: String { "\(agent.rawValue)|\(scope.rawValue)|\(fileURL.path(percentEncoded: false))" }

    /// Repository skills were written by anyone with push access: shown as data, never trusted.
    public var isUntrusted: Bool { scope == .repository }

    /// The instructions after the frontmatter.
    public var instructions: String { SkillFrontmatter.parse(text).body }

    /// "Claude Code: Global", "Codex: api".
    public var sourceTitle: String {
        "\(agent.skillsProductName): \(scope == .global ? "Global" : repository?.name ?? "Repository")"
    }
}

/// A skill that was not listed, and why (shown as a count; never the file's content).
public struct SkippedSkill: Sendable, Hashable, Codable {
    public enum Reason: String, Sendable, Hashable, Codable {
        case tooLarge = "too_large"
        case outsideFolder = "outside_folder"
        case invalidName = "invalid_name"
        case unreadable
        case limitReached = "limit_reached"
    }

    public var path: String
    public var reason: Reason

    public init(path: String, reason: Reason) {
        self.path = path
        self.reason = reason
    }
}

/// Every skill MergeCue found, in a stable order (agent, scope, repository, name).
public struct SkillCatalog: Sendable, Hashable, Codable {
    public var skills: [AgentSkill]
    public var skipped: [SkippedSkill]

    public init(skills: [AgentSkill] = [], skipped: [SkippedSkill] = []) {
        self.skills = skills
        self.skipped = skipped
    }

    public static let empty = SkillCatalog()

    /// The skill `name` resolves to for `agent` (S2-M1): the owner's global skills before a repository's (Claude
    /// Code's own order is personal before project), and repository skills only from `repositoryPath`, the checkout
    /// being handed off (none when nil). The agent's own skills before the other agent's.
    public func skill(named name: String, for agent: AgentKind, repositoryPath: String? = nil) -> AgentSkill? {
        let matching = skills.filter { skill in
            guard skill.name == name else { return false }
            guard skill.scope == .repository else { return true }
            return repositoryPath != nil && skill.repository?.path == repositoryPath
        }
        func best(_ list: [AgentSkill]) -> AgentSkill? { list.first { $0.scope == .global } ?? list.first }
        return best(matching.filter { $0.agent == agent }) ?? best(matching)
    }

    /// One group per source, in display order.
    public var groups: [SkillGroup] {
        var order: [String] = []
        var grouped: [String: [AgentSkill]] = [:]
        for skill in skills {
            let key = skill.sourceTitle
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(skill)
        }
        return order.map { SkillGroup(title: $0, skills: grouped[$0] ?? []) }
    }

    /// Skills whose name or description contains `query` (case-insensitive); all of them for an empty query.
    public func filtered(_ query: String) -> SkillCatalog {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return self }
        return SkillCatalog(skills: skills.filter { $0.name.lowercased().contains(needle) || $0.description.lowercased().contains(needle) },
                            skipped: skipped)
    }

    /// Without the skills of scopes the owner no longer allows.
    public func restricted(to access: SkillAccess) -> SkillCatalog {
        SkillCatalog(skills: skills.filter { access.allows($0.scope) }, skipped: skipped)
    }
}

/// Skills from one source ("Claude Code: Global").
public struct SkillGroup: Sendable, Hashable, Identifiable {
    public var title: String
    public var skills: [AgentSkill]
    public var id: String { title }
}

extension AgentKind {
    /// "Claude Code", "Codex": the product whose skills these are.
    public var skillsProductName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        }
    }
}
