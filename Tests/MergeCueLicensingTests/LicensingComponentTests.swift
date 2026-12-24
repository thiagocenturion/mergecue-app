import Foundation
import MergeCueCore
import MergeCueLicensing
import MergeCueNetworking
import Testing

@Suite("FeatureGate")
struct FeatureGateTests {
    static let date = Date(timeIntervalSince1970: 1_767_225_600)

    static let proStates: [LicenseState] = [
        .licensingOff,
        .trial(daysLeft: 3, endsAt: date),
        .pro(expiresAt: nil),
        .proOfflineGrace(lastVerifiedAt: date, graceEndsAt: date),
    ]
    static let freeStates: [LicenseState] = [.trialExpired(endedAt: date), .free]

    @Test(arguments: proStates)
    func proStatesAllowEverything(state: LicenseState) {
        let gate = FeatureGate(state: state)
        #expect(gate.canConnectAnotherAccount(currentAccountCount: 7))
        #expect(gate.canUseMCPTaskLoop)
        #expect(gate.canUseRules)
        #expect(gate.canUseFixAll)
        #expect(ProFeature.allCases.allSatisfy(gate.allows))
    }

    @Test(arguments: freeStates)
    func freeStatesKeepOneAccountAndTheInboxOnly(state: LicenseState) {
        let gate = FeatureGate(state: state)
        #expect(gate.canConnectAnotherAccount(currentAccountCount: 0))
        #expect(!gate.canConnectAnotherAccount(currentAccountCount: 1))
        #expect(!gate.canUseMCPTaskLoop)
        #expect(!gate.canUseRules)
        #expect(!gate.canUseFixAll)
    }

    @Test func unrestrictedGateIsLicensingOff() {
        #expect(FeatureGate.unrestricted.state == .licensingOff)
        #expect(FeatureGate.unrestricted.canUseFixAll)
    }
}

@Suite("LicensingConfiguration")
struct LicensingConfigurationTests {
    @Test func emptyOrMissingKeysTurnLicensingOff() {
        #expect(LicensingConfiguration.fromInfoDictionary(nil) == nil)
        #expect(LicensingConfiguration.fromInfoDictionary([:]) == nil)
        #expect(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": "", "MCLicensingCheckoutURL": "",
        ]) == nil)
        #expect(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": "appl_x", "MCLicensingCheckoutURL": "",
        ]) == nil)
        #expect(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": "$(MC_LICENSING_RC_PUBLIC_KEY)", "MCLicensingCheckoutURL": "https://pay.rev.cat/t",
        ]) == nil)
        #expect(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": "appl_x", "MCLicensingCheckoutURL": "http://insecure.example/t",
        ]) == nil)
    }

    @Test func presentKeysTurnLicensingOn() throws {
        let configuration = try #require(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": " appl_x ",
            "MCLicensingCheckoutURL": "https://pay.rev.cat/token",
            "MCLicensingRCAPIBaseURL": "https://rc.example.test/v1",
        ]))
        #expect(configuration.publicAPIKey == "appl_x")
        #expect(configuration.apiBaseURL.absoluteString == "https://rc.example.test/v1")
        #expect(configuration.entitlementID == "pro")
        #expect(configuration.trialLength == 14 * 86_400)
        #expect(configuration.offlineGracePeriod == 7 * 86_400)
        let defaults = try #require(LicensingConfiguration.fromInfoDictionary([
            "MCLicensingRCPublicKey": "appl_x", "MCLicensingCheckoutURL": "https://pay.rev.cat/token",
        ]))
        #expect(defaults.apiBaseURL.absoluteString == "https://api.revenuecat.com/v1")
    }

    @Test func purchaseURLPlaceholderOrAppendedPath() {
        let placeholder = LicensingConfiguration(
            publicAPIKey: "k", checkoutURL: URL(string: "https://buy.example/checkout?user={app_user_id}&p=pro")!
        )
        #expect(placeholder.purchaseURL(appUserID: "mc_1").absoluteString == "https://buy.example/checkout?user=mc_1&p=pro")
        #expect(Fixtures.configuration.purchaseURL(appUserID: "mc_1").absoluteString == "https://pay.rev.cat/testtoken/mc_1")
    }
}

@Suite("RevenueCatEntitlementClient")
struct RevenueCatEntitlementClientTests {
    @Test func requestCarriesOnlyThePublicKeyAndAnonymousID() async throws {
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        let client = RevenueCatEntitlementClient(configuration: Fixtures.configuration, transport: transport)
        let entitlement = try await client.fetchEntitlement(appUserID: Fixtures.appUserID)
        #expect(entitlement?.identifier == "pro")
        #expect(entitlement?.productIdentifier == "mergecue_pro_yearly")
        let request = try #require(transport.requests.first)
        #expect(request.method == "GET")
        #expect(request.url.absoluteString == "https://rc.example.test/v1/subscribers/\(Fixtures.appUserID)")
        #expect(request.header("Authorization") == "Bearer appl_test_public_key")
        #expect(Set(request.headers.keys) == ["Authorization", "Accept"])
        #expect(request.body == nil)
        // Printing the request never shows the key.
        #expect(!request.debugDescription.contains("appl_test_public_key"))
    }

    @Test func statusCodesMapToErrors() async {
        let transport = RecordingTransport(RecordingTransport.json(401, "{}"))
        let client = RevenueCatEntitlementClient(configuration: Fixtures.configuration, transport: transport)
        await #expect(throws: EntitlementCheckError.unauthorized(status: 401)) {
            try await client.fetchEntitlement(appUserID: "mc_12345678")
        }
        transport.setHandler(RecordingTransport.json(503, ""))
        await #expect(throws: EntitlementCheckError.server(status: 503)) {
            try await client.fetchEntitlement(appUserID: "mc_12345678")
        }
    }

    @Test func parsesFractionalSecondsAndMissingEntitlements() throws {
        let body = """
        {"subscriber":{"entitlements":{"pro":{"expires_date":"2027-01-01T00:00:00.123Z","purchase_date":"2026-01-01T00:00:00Z"}}}}
        """
        let entitlement = try #require(try RevenueCatEntitlementClient.parseEntitlement(Data(body.utf8), entitlementID: "pro"))
        #expect(entitlement.expiresAt != nil)
        #expect(try RevenueCatEntitlementClient.parseEntitlement(Data(body.utf8), entitlementID: "team") == nil)
        let noEntitlements = #"{"subscriber":{}}"#
        #expect(try RevenueCatEntitlementClient.parseEntitlement(Data(noEntitlements.utf8), entitlementID: "pro") == nil)
    }
}

@Suite("CredentialStoreLicenseVault")
struct CredentialStoreLicenseVaultTests {
    @Test func roundTripsThroughCredentialStore() throws {
        let store = InMemoryCredentialStore()
        let vault = CredentialStoreLicenseVault(store: store)
        #expect(try vault.loadRecord() == nil)
        let record = LicenseRecord(
            appUserID: "mc_abc12345", trialStartedAt: Date(timeIntervalSince1970: 1_767_225_600),
            lastVerified: VerifiedEntitlement(entitlement: Entitlement(identifier: "pro"), verifiedAt: Date(timeIntervalSince1970: 1_767_300_000)),
            hasEverBeenPro: true
        )
        try vault.saveRecord(record)
        #expect(try vault.loadRecord() == record)
        #expect(store.accounts == [CredentialStoreLicenseVault.recordKey])
    }

    @Test func corruptedItemThrowsAndServiceStartsFresh() async throws {
        let store = InMemoryCredentialStore()
        try store.save(.bearer("not json"), for: CredentialStoreLicenseVault.recordKey)
        let vault = CredentialStoreLicenseVault(store: store)
        #expect(throws: CredentialStoreError.corruptedPayload) { try vault.loadRecord() }
        let service = LicenseService(
            configuration: Fixtures.configuration, vault: vault,
            client: RevenueCatEntitlementClient(configuration: Fixtures.configuration, transport: RecordingTransport(RecordingTransport.offline)),
            clock: TestClock(), makeAppUserID: { Fixtures.appUserID }
        )
        #expect(await service.currentState().daysLeft == 14)
        #expect(try vault.loadRecord()?.appUserID == Fixtures.appUserID)
    }

    @Test func generatedAppUserIDsAreRandomAndValid() {
        let first = LicenseRecord.makeAppUserID()
        let second = LicenseRecord.makeAppUserID()
        #expect(first != second)
        #expect(first.hasPrefix("mc_"))
        #expect(LicenseRecord.isValidAppUserID(first))
        #expect(!LicenseRecord.isValidAppUserID("short"))
        #expect(!LicenseRecord.isValidAppUserID("has space in it"))
        #expect(!LicenseRecord.isValidAppUserID("user@example.com"))
    }
}
