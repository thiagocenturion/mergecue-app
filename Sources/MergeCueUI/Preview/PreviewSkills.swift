import AgentHandoff
import Foundation
import SwiftUI

/// Synthetic Claude Code and Codex skills for snapshots (D106). Preview data: no folder is read, the paths are
/// made up under `/Users/preview`.
extension MergeCuePreview {
    /// The preview catalog: global and repository skills of both agents.
    public static func previewSkills(now: Date = referenceDate()) -> SkillCatalog {
        let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)
        let checkout = SkillRepository(path: "/Users/preview/code/api", name: "api")
        func skill(_ agent: AgentKind, _ scope: SkillScope, _ name: String, _ description: String, arguments: [String] = [],
                   daysAgo: Double, body: String) -> AgentSkill {
            let folder = switch (agent, scope) {
            case (.claudeCode, .global): home.appending(path: ".claude/skills")
            case (.codex, .global): home.appending(path: ".agents/skills")
            case (.claudeCode, .repository): URL(filePath: checkout.path).appending(path: ".claude/skills")
            case (.codex, .repository): URL(filePath: checkout.path).appending(path: ".agents/skills")
            }
            let argumentsLine = arguments.isEmpty ? "" : "arguments: [\(arguments.joined(separator: ", "))]\n"
            let text = "---\nname: \(name)\ndescription: \(description)\n\(argumentsLine)---\n\n\(body)\n"
            return AgentSkill(agent: agent, scope: scope, name: name, description: description, arguments: arguments,
                              fileURL: folder.appending(path: "\(name)/SKILL.md"), folderURL: folder,
                              repository: scope == .repository ? checkout : nil,
                              modifiedAt: now.addingTimeInterval(-daysAgo * 86_400), text: text)
        }
        return SkillCatalog(skills: [
            skill(.claudeCode, .global, "swift-testing-style",
                  "Write tests the team's way: Swift Testing, one behavior per test, fixtures in temp folders, no network.",
                  daysAgo: 3, body: "# Swift Testing style\n\n1. Use `@Test` and `#expect`.\n2. One behavior per test.\n3. Never touch the network."),
            skill(.claudeCode, .global, "security-audit",
                  "Audit a change for injection, leaked secrets and unsafe file access before it ships.",
                  daysAgo: 12, body: "# Security audit\n\nCheck every input that reaches a shell, SQL or a file path."),
            skill(.claudeCode, .global, "reply-tone",
                  "Draft review replies in our tone: short, kind, specific, never defensive.",
                  daysAgo: 30, body: "# Reply tone\n\nThank, answer, link the commit."),
            skill(.claudeCode, .repository, "migration-checklist",
                  "Checklist for database migrations: reversible, batched backfill, behind a flag.",
                  arguments: ["migration", "branch"], daysAgo: 1,
                  body: "# Migration checklist\n\nFor $migration on $branch:\n- reversible\n- batched backfill\n- behind a flag"),
            skill(.claudeCode, .repository, "flaky-test-triage",
                  "Diagnose a failing or flaky CI test: rerun, isolate timing, fix the root cause instead of retrying.",
                  arguments: ["ci_log"], daysAgo: 6, body: "# Flaky test triage\n\nRead the log, find the first failure, reproduce it locally."),
            skill(.codex, .global, "go-table-tests",
                  "Write table-driven Go tests with subtests and golden files.",
                  daysAgo: 9, body: "# Go table tests\n\nUse `t.Run` per case."),
            skill(.codex, .repository, "api-conventions",
                  "The api repository's conventions: error envelopes, pagination, idempotency keys.",
                  daysAgo: 2, body: "# API conventions\n\nEvery error has a code and a message."),
        ])
    }

    /// Shows the skills UI with the preview catalog (`allowed`) or the consent card, without reading any folder.
    public static func enableSkills(_ model: AppModel, allowed: Bool) {
        model.showsPreviewSkills = true
        model.skillAccess = allowed ? .all : nil
        model.skillCatalog = allowed ? previewSkills(now: model.now) : .empty
    }

    /// A skill's details popover on its own (snapshots).
    public static func skillDetail(model: AppModel, name: String) -> some View {
        let skill = model.visibleSkills.skills.first { $0.name == name } ?? previewSkills(now: model.now).skills[0]
        return SkillDetailView(skill: skill, actions: SkillActions(edit: { _ in }, reveal: { _ in }), insert: { _ in })
            .background(Theme.popoverBackground)
    }

    /// The skill editor on its own (snapshots); `edited` opens it on the reviewed change.
    public static func skillEditSheet(model: AppModel, name: String, edited: ((String) -> String)? = nil) -> some View {
        let skill = model.visibleSkills.skills.first { $0.name == name } ?? previewSkills(now: model.now).skills[0]
        return SkillEditSheet(model: model, skill: skill, previewEdit: edited.map { $0(skill.text) })
    }

    /// The prompt editor sheet opened from a handoff, with a task text for suggestions (snapshots).
    public static func promptEditorSheet(model: AppModel, scenario: PromptScenario, name: String, body: String, typing: String? = nil,
                                         taskText: String) -> some View {
        PromptEditorSheet(model: model, prompt: SavedPrompt(scenario: scenario, name: name, body: body, updatedAt: model.now),
                          isNew: false, skillContext: SkillEditorContext(repositoryPath: "/Users/preview/code/api", taskText: taskText),
                          simulatedTyping: typing)
    }
}
