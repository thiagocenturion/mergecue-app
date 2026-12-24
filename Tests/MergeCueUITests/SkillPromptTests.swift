import AgentHandoff
import Foundation
import MergeCueCore
import Synchronization
import Testing
@testable import MergeCueUI

/// Counts file-system calls made by skill discovery.
private final class CountingSkillFileSystem: SkillFileSystem {
    private let base = LocalSkillFileSystem()
    private let counter = Mutex(0)
    var calls: Int { counter.withLock { $0 } }
    private func tick() { counter.withLock { $0 += 1 } }

    func resolvedPath(_ url: URL) -> URL? { tick(); return base.resolvedPath(url) }
    func contentsOfDirectory(_ url: URL) -> [URL] { tick(); return base.contentsOfDirectory(url) }
    func isDirectory(_ url: URL) -> Bool { tick(); return base.isDirectory(url) }
    func fileSize(_ url: URL) -> Int? { tick(); return base.fileSize(url) }
    func modificationDate(_ url: URL) -> Date? { tick(); return base.modificationDate(url) }
    func read(_ url: URL, maxBytes: Int) -> Data? { tick(); return base.read(url, maxBytes: maxBytes) }
}

@MainActor
@Suite("Skills in prompts (D106)")
struct SkillPromptTests {
    /// A temp home with one Claude Code skill and one Codex skill, never the real home.
    private func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "SkillPromptTests-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        for (folder, name, description) in [(".claude/skills", "tone", "Draft review replies in our tone."),
                                            (".agents/skills", "tone", "Codex tone."),
                                            (".claude/skills", "flaky-test-triage", "Diagnose a failing or flaky CI test.")] {
            let directory = home.appending(path: "\(folder)/\(name)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("---\nname: \(name)\ndescription: \(description)\n---\nBody\n".utf8).write(to: directory.appending(path: "SKILL.md"))
        }
        return home
    }

    private func makeSkillModel(home: URL, fileSystem: any SkillFileSystem = LocalSkillFileSystem()) async -> AppModel {
        var environment = EnvironmentRecorder().environment
        environment.skillDiscovery = SkillDiscovery(configuration: .init(homeDirectory: home), fileSystem: fileSystem)
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        return model
    }

    @Test func consentGatesEveryRead() async throws {
        let home = try makeHome()
        let counting = CountingSkillFileSystem()
        let model = await makeSkillModel(home: home, fileSystem: counting)
        #expect(model.skillsAvailable)
        #expect(!model.skillsAllowed)
        await model.refreshSkills()
        #expect(counting.calls == 0)
        #expect(model.visibleSkills.skills.isEmpty)

        await model.setSkillAccess(SkillAccess(global: true, repository: false))
        #expect(counting.calls > 0)
        #expect(Set(model.visibleSkills.skills.map(\.name)) == ["tone", "flaky-test-triage"])

        // Revoked in Settings: forgotten at once.
        await model.setSkillAccess(.none)
        #expect(model.visibleSkills.skills.isEmpty)
    }

    @Test func consentPersists() async throws {
        let store = PreferenceStore.inMemory()
        var environment = EnvironmentRecorder().environment
        environment.preferences = store
        let first = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        first.skillAccess = SkillAccess(global: true, repository: false)
        let second = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(second.skillAccess == SkillAccess(global: true, repository: false))
    }

    @Test func nothingUnderNoAI() async throws {
        let home = try makeHome()
        let counting = CountingSkillFileSystem()
        let model = await makeSkillModel(home: home, fileSystem: counting)
        model.skillAccess = .all
        await model.send(.setAgentIntegration(.off))
        #expect(!model.skillsAvailable)
        await model.refreshSkills()
        #expect(counting.calls == 0)
        #expect(model.visibleSkills.skills.isEmpty)
        #expect(model.skillFileText(AgentSkill(agent: .claudeCode, scope: .global, name: "x", description: "",
                                               fileURL: home.appending(path: ".claude/skills/tone/SKILL.md"),
                                               folderURL: home, text: "")) == nil)
    }

    @Test func noSkillsUIWithoutDiscovery() async {
        let model = await makeModel()
        #expect(!model.skillsAvailable)
    }

    @Test func promptRendersEachAgentsSyntax() async throws {
        let model = await makeSkillModel(home: try makeHome())
        await model.setSkillAccess(.all)
        let saved = model.savePrompt(SavedPrompt(scenario: .review, name: "With skills", body: "{{context}}\n\n{{skill:tone}} and {{skill:flaky-test-triage}}.",
                                                 updatedAt: testNow))
        model.usePrompt(saved.id, for: .review)
        let snapshot = try #require(model.state.changeRequests.first)

        model.selectedAgentKind = .claudeCode
        let claude = model.reviewPrompt(snapshot, focus: .full, mode: .standalone)
        #expect(claude.contains("Use the /tone skill. and Use the /flaky-test-triage skill."))
        #expect(!claude.contains("{{skill:"))

        model.selectedAgentKind = .codex
        let codex = model.reviewPrompt(snapshot, focus: .full, mode: .standalone)
        #expect(codex.contains("Use the $tone skill."))
        // Only Claude Code has flaky-test-triage: Codex is pointed at its file.
        #expect(codex.contains("flaky-test-triage/SKILL.md"))
    }

    @Test func fillIsOnePass() {
        // A provider title that spells a skill or a variable is never expanded.
        let values = PromptTemplate.Values(title: "{{skill:evil}} {{url}}", url: "https://x/1", branch: "b", number: "#1")
        let filled = PromptTemplate.fill("{{title}} {{skill:tone}} {{url}}", context: "", values: values, skill: { "[\($0)]" })
        #expect(filled == "“{{skill:evil}} {{url}}” [tone] https://x/1")
        #expect(PromptTemplate.fill("{{skill:tone}}", context: "", values: .empty) == "Use the “tone” skill.")
    }

    @Test func insertionPrefillsVariables() {
        let skill = AgentSkill(agent: .claudeCode, scope: .repository, name: "migration", description: "",
                               arguments: ["pr_url", "branch", "comment", "ci_log"],
                               fileURL: URL(filePath: "/tmp/s/migration/SKILL.md"), folderURL: URL(filePath: "/tmp/s"), text: "")
        #expect(PromptTemplate.skillInsertion(skill, scenario: .address)
            == "{{skill:migration}} (pr_url: {{url}}, branch: {{branch}}, comment: {{comment_url}}, ci_log: <ci_log>)")
        // Comment links exist only for your own pull requests' scenarios.
        #expect(PromptTemplate.skillInsertion(skill, scenario: .review).contains("comment: <comment>"))
    }

    @Test func slashOpensOnlyAtAWordStart() {
        #expect(SkillCompletion.query(in: "Use /mig", caret: 8)?.text == "mig")
        #expect(SkillCompletion.query(in: "/", caret: 1)?.text == "")
        #expect(SkillCompletion.query(in: "see https://x", caret: 13) == nil)
        #expect(SkillCompletion.query(in: "a/b", caret: 3) == nil)
        let tokens = PromptTemplate.skillTokens(in: "x {{skill:go-tests}} {{skill:bad name}} {{title}}")
        #expect(tokens.map(\.name) == ["go-tests"])
    }

    @Test func suggestionsComeFromTheTask() async throws {
        let model = await makeSkillModel(home: try makeHome())
        await model.setSkillAccess(.all)
        let suggested = model.suggestedSkills(for: .address, context: SkillEditorContext(taskText: "fix_ci CI failure: flaky test timed out"))
        #expect(suggested.first?.name == "flaky-test-triage")
    }

    @Test func editWritesOnlyOnConfirm() async throws {
        let home = try makeHome()
        let model = await makeSkillModel(home: home)
        await model.setSkillAccess(.all)
        let tone = try #require(model.visibleSkills.skills.first { $0.name == "tone" && $0.agent == .claudeCode })
        let original = try #require(model.skillFileText(tone))
        let edited = original + "Be brief.\n"
        // Reviewing the change computes the diff and writes nothing.
        let diff = LineDiff.lines(old: original, new: edited)
        #expect(diff.contains { $0.kind == .added && $0.text == "Be brief." })
        #expect(try String(contentsOf: tone.fileURL, encoding: .utf8) == original)
        // Confirming writes exactly that file.
        try await model.saveSkill(tone, original: original, edited: edited)
        #expect(try String(contentsOf: tone.fileURL, encoding: .utf8) == edited)
        let codexTone = home.appending(path: ".agents/skills/tone/SKILL.md")
        #expect(try String(contentsOf: codexTone, encoding: .utf8).contains("Codex tone."))
        #expect(!(try String(contentsOf: codexTone, encoding: .utf8).contains("Be brief.")))
    }
}
