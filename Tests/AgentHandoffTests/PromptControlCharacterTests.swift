import Foundation
import Testing
@testable import AgentHandoff

/// S2-M1 defence in depth: no terminal control sequences reach an agent's argv, whatever wrote the prompt.
@Suite("Prompt control characters (S2-M1)")
struct PromptControlCharacterTests {
    @Test func controlsAreStrippedLineBreaksAndTabsStay() throws {
        let hostile = "Fix it.\n\tKeep tabs.\u{1B}]0;pwned\u{07}\u{1B}[2J\r\nNext line\rLone CR\u{85}\u{9B}31m\u{7F}end"
        let command = try HandoffCommandBuilder.promptCommand(agent: .codex, label: "mc_abc123",
                                                             directory: URL(filePath: "/tmp/work"), prompt: hostile)
        #expect(command.prompt == "Fix it.\n\tKeep tabs.]0;pwned[2J\nNext line\nLone CR31mend")
        #expect(!command.shellCommand.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\n" && $0 != "\t" })
    }

    @Test func plainPromptsAreUnchanged() {
        let text = "Résumé · “quotes” ✓ 日本語\nline two\twith tab"
        #expect(HandoffCommandBuilder.strippingControlCharacters(text) == text)
    }
}
