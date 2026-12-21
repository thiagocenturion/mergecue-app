import AgentHandoff
import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// B3: plain-language agent registration status, "Fix Registration" as the primary, paths only behind Details.
@Suite("Agent registration status in plain language (B3)")
@MainActor
struct AgentRegistrationStatusTests {
    let helper = URL(filePath: "/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp")
    let devPath = NSHomeDirectory() + "/Library/Developer/Xcode/DerivedData/MergeCue-abc/Build/Products/Debug/MergeCue.app/Contents/MacOS/mergecue-mcp"

    @Test func anotherCopyIsPlainLanguageWithThePathAsDetail() {
        let status = AgentRegistrationStatus.registered(RegisteredMCPServer(command: devPath))
        let state = EngineBackend.connectionState(status, helper: helper, verification: nil)
        guard case .registeredElsewhere(let command) = state else {
            Issue.record("expected registeredElsewhere, got \(state)")
            return
        }
        #expect(command.hasPrefix("~/Library/Developer"))
        #expect(state.displayText == "Points to another copy of MergeCue")
        #expect(!state.displayText.contains("/"))
        #expect(!state.explanation(agent: "Claude Code").contains("DerivedData"))
        #expect(state.technicalDetail?.contains("DerivedData") == true)
        #expect(state.needsFix)
        #expect(!state.isRegistered)
    }

    @Test func sameHelperIsRegisteredAndVerifiedOnlyForThatHelper() {
        let status = AgentRegistrationStatus.registered(RegisteredMCPServer(command: MergeCuePaths.fileSystemPath(helper)))
        let date = testNow
        let verified = EngineBackend.connectionState(status, helper: helper,
                                                     verification: VerificationRecord(helperPath: MergeCuePaths.fileSystemPath(helper), verifiedAt: date))
        #expect(verified == .registered(verifiedAt: date))
        #expect(!verified.needsFix)
        let other = EngineBackend.connectionState(status, helper: helper,
                                                  verification: VerificationRecord(helperPath: devPath, verifiedAt: date))
        #expect(other == .registered(verifiedAt: nil))
    }

    @Test func unreadableCLIKeepsItsMessageBehindDetails() {
        let state = EngineBackend.connectionState(.unknown("claude mcp get timed out"), helper: helper, verification: nil)
        #expect(state == .unreadable(detail: "claude mcp get timed out"))
        #expect(state.displayText == "Couldn't check the setup")
        #expect(state.technicalDetail == "claude mcp get timed out")
        #expect(!state.needsFix)
    }

    @Test func missingAndNotRegistered() {
        #expect(EngineBackend.connectionState(nil, helper: helper, verification: nil) == .notRegistered)
        #expect(EngineBackend.connectionState(.notRegistered, helper: helper, verification: nil) == .notRegistered)
        let noHelper = EngineBackend.connectionState(.registered(RegisteredMCPServer(command: devPath)), helper: nil, verification: nil)
        #expect(!noHelper.displayText.contains("/"))
    }

    @Test func handoffNoteNamesTheFixWithoutAPath() {
        let note = HandoffRegistrationCopy.note(.registeredElsewhere(command: "~/Library/Developer/Xcode/DerivedData/x"), agent: "Claude Code")
        #expect(note.contains("another copy of MergeCue"))
        #expect(note.contains("Fix the registration"))
        #expect(!note.contains("DerivedData"))
        for state in [MCPConnectionState.notRegistered, .registered(verifiedAt: nil), .unreadable(detail: "boom /tmp/x"),
                      .registeredElsewhere(command: "/x/y")] {
            let text = HandoffRegistrationCopy.note(state, agent: "Codex")
            #expect(!text.contains("/x/y") && !text.contains("/tmp"))
            #expect(!text.contains("\u{2014}"))
        }
    }

    @Test func fixIsTwoReviewedSteps() {
        #expect(RegistrationFixCopy.stepNote(.unregister, agent: "Codex").hasPrefix("Step 1 of 2"))
        #expect(RegistrationFixCopy.stepNote(.register, agent: "Codex").hasPrefix("Step 2 of 2"))
        #expect(RegistrationFixCopy.applyTitle(.unregister, fixing: true) == "Remove Old Entry")
        #expect(RegistrationFixCopy.applyTitle(.unregister, fixing: false) == "Remove")
        #expect(RegistrationFixCopy.applyTitle(.register, fixing: true) == "Register")
    }

    @Test func fixFromAHandoffOpensSettingsAgents() async {
        let model = await makeModel()
        model.fixAgentRegistration(.claudeCode)
        #expect(model.screen == .settings)
        #expect(model.settingsTab == .agents)
        #expect(model.pendingRegistrationFix == .claudeCode)
    }
}
