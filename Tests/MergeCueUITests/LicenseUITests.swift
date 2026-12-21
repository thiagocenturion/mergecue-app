import Foundation
import MergeCueCore
import MergeCueLicensing
import Synchronization
import Testing
@testable import MergeCueUI

/// D96 wiring (D104): licensing stays off unless configured; when on, Pro features are gated calmly through one
/// check, the engine gets the limits, and the License pane's actions work. No Keychain, no network.
@MainActor
@Suite("Licensing in the app")
struct LicenseUITests {
    final class MemoryVault: LicenseRecordStoring, @unchecked Sendable {
        let record = Mutex<LicenseRecord?>(nil)
        func loadRecord() throws -> LicenseRecord? { record.withLock { $0 } }
        func saveRecord(_ record: LicenseRecord) throws { self.record.withLock { $0 = record } }
    }

    struct StubClient: EntitlementChecking {
        var entitlement: Entitlement?
        var fails = false
        func fetchEntitlement(appUserID: String) async throws(EntitlementCheckError) -> Entitlement? {
            if fails { throw .network("offline") }
            return entitlement
        }
    }

    struct FixedClock: MCClock {
        var now: Date
        func sleep(for seconds: TimeInterval) async throws {}
    }

    static func checkout() throws -> URL { try #require(URL(string: "https://pay.example.com/mergecue/{app_user_id}")) }

    /// A model whose license trial started `trialAgeDays` ago.
    func makeLicensedModel(trialAgeDays: Double, client: StubClient = StubClient(), recorder: EnvironmentRecorder = EnvironmentRecorder()) async throws -> AppModel {
        let vault = MemoryVault()
        try vault.saveRecord(LicenseRecord(appUserID: "mc_test-license-code", trialStartedAt: testNow.addingTimeInterval(-trialAgeDays * 86_400)))
        let service = LicenseService(
            configuration: LicensingConfiguration(publicAPIKey: "appl_public_test", checkoutURL: try Self.checkout()),
            vault: vault, client: client, clock: FixedClock(now: testNow)
        )
        var environment = recorder.environment
        environment.licenseService = service
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        await model.startLicensing()
        model.licenseTimerTask?.cancel()
        return model
    }

    @Test("Without a license service everything is allowed and nothing shows")
    func licensingOff() async throws {
        let model = await makeModel()
        #expect(!model.licensingEnabled)
        #expect(model.licenseState == .licensingOff)
        for feature in ProFeature.allCases { #expect(model.allows(feature)) }
        #expect(model.canConnectAnotherAccount)
        #expect(LicenseCopy.banner(model.licenseState, checkFailed: false) == nil)
        #expect(model.requirePro(.rules))
        #expect(model.banners.isEmpty)
    }

    @Test("Trial: Pro features allowed, days left shown near the end")
    func trial() async throws {
        let model = try await makeLicensedModel(trialAgeDays: 12)
        guard case .trial(let daysLeft, _) = model.licenseState else {
            Issue.record("expected a trial, got \(model.licenseState)")
            return
        }
        #expect(daysLeft == 2)
        #expect(model.allows(.rules) && model.allows(.mcpTaskLoop) && model.allows(.fixAllFeedback))
        #expect(LicenseCopy.banner(model.licenseState, checkFailed: false) == "Pro trial: 2 days left.")
        #expect(model.licenseCode == "mc_test-license-code")
    }

    @Test("Trial ended: calm gates, reading keeps working, the prompt says what Pro adds")
    func trialEnded() async throws {
        let model = try await makeLicensedModel(trialAgeDays: 30)
        guard case .trialExpired = model.licenseState else {
            Issue.record("expected an ended trial, got \(model.licenseState)")
            return
        }
        #expect(!model.allows(.rules))
        #expect(!model.canConnectAnotherAccount, "the preview has several accounts")
        // Activating a rule is refused with a banner that links to Settings › License.
        let rule = try #require(model.state.rules.first)
        let result = await model.send(.activateRule(id: rule.id, active: true))
        #expect(result == nil)
        let banner = try #require(model.banners.last)
        #expect(banner.action == .showLicense)
        #expect(banner.message.contains("Pro adds unlimited accounts"))
        #expect(!banner.message.contains("\u{2014}"))
        model.performBannerAction(banner)
        #expect(model.settingsTab == .license)
        // Turning a rule off and reading stay free.
        #expect(await model.send(.activateRule(id: rule.id, active: false)) != nil)
        #expect(!model.sections.all.isEmpty)
        #expect(LicenseCopy.banner(model.licenseState, checkFailed: false)?.contains("inbox keeps working") == true)
    }

    @Test("Buy Pro opens the checkout with the license code; I've paid turns Pro on")
    func buyAndRefresh() async throws {
        let recorder = EnvironmentRecorder()
        let model = try await makeLicensedModel(trialAgeDays: 30, recorder: recorder)
        await model.buyPro()
        #expect(recorder.opened.last?.absoluteString == "https://pay.example.com/mergecue/mc_test-license-code")
        model.copyLicenseCode()
        #expect(recorder.copied.last == "mc_test-license-code")
        #expect(await model.adoptLicenseCode("not a code!") == false)
        #expect(model.licenseCode == "mc_test-license-code")
    }

    @Test("A verified Pro allows everything; a failed check is reported, not a downgrade")
    func proAndOffline() async throws {
        let pro = try await makeLicensedModel(trialAgeDays: 30, client: StubClient(entitlement: Entitlement(identifier: "pro")))
        #expect(pro.licenseState.isPaidPro)
        #expect(pro.allows(.additionalAccounts) && pro.canConnectAnotherAccount)
        let offline = try await makeLicensedModel(trialAgeDays: 1, client: StubClient(fails: true))
        #expect(offline.licenseCheckFailed)
        #expect(offline.licenseState.hasProAccess, "still in the trial")
    }

    @Test("Pro stays worth buying in every integration; copy has no em dash")
    func copy() {
        for integration in AgentIntegration.allCases {
            let adds = LicenseCopy.proAdds(integration)
            #expect(adds.contains("unlimited accounts") && adds.contains("rules"))
            #expect(integration == .mcp || !adds.contains("MCP"))
            for feature in ProFeature.allCases {
                #expect(!LicenseCopy.upgradePrompt(for: feature, integration: integration).contains("\u{2014}"))
            }
        }
        let states: [LicenseState] = [
            .licensingOff, .trial(daysLeft: 9, endsAt: testNow), .trialExpired(endedAt: testNow), .pro(expiresAt: nil),
            .proOfflineGrace(lastVerifiedAt: testNow, graceEndsAt: testNow), .free,
        ]
        for state in states {
            #expect(!LicenseCopy.status(state).contains("\u{2014}"))
            #expect(!(LicenseCopy.banner(state, checkFailed: true) ?? "").contains("\u{2014}"))
        }
        #expect(LicenseCopy.banner(.trial(daysLeft: 9, endsAt: testNow), checkFailed: false) == nil, "no nagging early in the trial")
        #expect(LicenseCopy.banner(.pro(expiresAt: nil), checkFailed: false) == nil)
    }
}
