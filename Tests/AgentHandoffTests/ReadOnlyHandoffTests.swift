import Foundation
import Testing
@testable import AgentHandoff

/// M3: "Review with AI" starts the agent without write or command permissions.
@Suite("Read-only review handoffs (M3)")
struct ReadOnlyHandoffTests {
    @Test func readOnlyFlagsPerAgent() throws {
        let directory = URL(filePath: "/tmp/scratch dir")
        let claude = try HandoffCommandBuilder.promptCommand(agent: .claudeCode, label: "review-cr_0123456789", directory: directory,
                                                             prompt: "Review it.", readOnly: true)
        #expect(claude.shellCommand == "cd '/tmp/scratch dir' && claude --permission-mode plan " + ShellQuoting.quote("Review it."))
        #expect(claude.readOnly)
        let codex = try HandoffCommandBuilder.promptCommand(agent: .codex, label: "review-cr_0123456789", directory: directory,
                                                            prompt: "Review it.", readOnly: true)
        #expect(codex.shellCommand == "cd '/tmp/scratch dir' && codex --sandbox read-only " + ShellQuoting.quote("Review it."))
        let normal = try HandoffCommandBuilder.promptCommand(agent: .codex, label: "mc_abc123", directory: directory, prompt: "Fix it.")
        #expect(normal.shellCommand == "cd '/tmp/scratch dir' && codex " + ShellQuoting.quote("Fix it."))
        #expect(!normal.readOnly)
    }

    @Test func launcherKeepsAndChecksTheReadOnlyFlag() async throws {
        let handoff = FileManager.default.temporaryDirectory.appending(path: "mergecue-ro-\(UUID().uuidString)/handoff", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: handoff.deletingLastPathComponent()) }
        let command = try HandoffCommandBuilder.promptCommand(agent: .claudeCode, label: "review-cr_0123456789", directory: URL(filePath: "/tmp"),
                                                              prompt: "Review this pull request.", readOnly: true)
        let opener = RecordingOpener()
        let script = try await AgentLauncher(opener: opener).openInTerminal(prompt: command, handoffDir: handoff)
        #expect(try String(contentsOf: script, encoding: .utf8).contains("claude --permission-mode plan '"))
        // Dropping the flag from a read-only command is tampering.
        var stripped = command
        stripped.readOnly = false
        await #expect(throws: AgentLauncherError.self) {
            _ = try await AgentLauncher(opener: opener).openInTerminal(prompt: stripped, handoffDir: handoff)
        }
    }
}
