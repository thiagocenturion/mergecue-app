import Foundation
import MergeCueCore
import MergeCueLicensing
import MergeCueNetworking
import Testing

@Suite("LicenseService")
struct LicenseServiceTests {
    let day = Fixtures.day

    // MARK: Trial

    @Test func firstLaunchStartsFourteenDayTrialAndStoresAnonymousID() async {
        let vault = MemoryVault()
        let service = Fixtures.service(vault: vault, transport: RecordingTransport(RecordingTransport.offline))
        let state = await service.currentState()
        #expect(state == .trial(daysLeft: 14, endsAt: Fixtures.start.addingTimeInterval(14 * day)))
        #expect(vault.record?.appUserID == Fixtures.appUserID)
        #expect(vault.record?.trialStartedAt == Fixtures.start)
        #expect(await service.licenseCode() == Fixtures.appUserID)
    }

    @Test func trialCountsDown() async {
        let clock = TestClock()
        let service = Fixtures.service(transport: RecordingTransport(RecordingTransport.offline), clock: clock)
        _ = await service.currentState()
        clock.advance(by: 1)
        #expect(await service.currentState().daysLeft == 14)
        clock.advance(by: day)
        #expect(await service.currentState().daysLeft == 13)
        clock.advance(by: 12 * day)
        #expect(await service.currentState().daysLeft == 1)
        #expect(await service.featureGate().canUseRules)
    }

    @Test func trialExpiresAfterFourteenDays() async {
        let clock = TestClock()
        let service = Fixtures.service(transport: RecordingTransport(RecordingTransport.offline), clock: clock)
        _ = await service.currentState()
        clock.advance(by: 14 * day)
        let state = await service.currentState()
        #expect(state == .trialExpired(endedAt: Fixtures.start.addingTimeInterval(14 * day)))
        #expect(state.tier == .free)
        let gate = await service.featureGate()
        #expect(!gate.canUseMCPTaskLoop)
        #expect(gate.canConnectAnotherAccount(currentAccountCount: 0))
        #expect(!gate.canConnectAnotherAccount(currentAccountCount: 1))
    }

    @Test func storedTrialStartSurvivesANewServiceInstance() async {
        let clock = TestClock()
        let vault = MemoryVault()
        _ = await Fixtures.service(vault: vault, transport: RecordingTransport(RecordingTransport.offline), clock: clock)
            .currentState()
        clock.advance(by: 20 * day)
        let relaunched = LicenseService(
            configuration: Fixtures.configuration, vault: vault,
            client: RevenueCatEntitlementClient(configuration: Fixtures.configuration, transport: RecordingTransport(RecordingTransport.offline)),
            clock: clock, makeAppUserID: { "mc_should-not-be-used" }
        )
        #expect(await relaunched.currentState() == .trialExpired(endedAt: Fixtures.start.addingTimeInterval(14 * day)))
        #expect(await relaunched.licenseCode() == Fixtures.appUserID)
    }

    @Test func lockedStoreRunsOnSessionRecordWithoutOverwriting() async {
        let vault = MemoryVault(failLoad: true)
        let service = Fixtures.service(vault: vault, transport: RecordingTransport(RecordingTransport.offline))
        #expect(await service.currentState().daysLeft == 14)
        #expect(vault.saves == 0)
    }

    // MARK: Pro

    @Test func activeEntitlementIsPro() async {
        let clock = TestClock()
        let expires = Fixtures.start.addingTimeInterval(365 * day)
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: expires)))
        let vault = MemoryVault()
        let service = Fixtures.service(vault: vault, transport: transport, clock: clock)
        #expect(await service.refresh() == .pro(expiresAt: expires))
        #expect(vault.record?.hasEverBeenPro == true)
        #expect(await service.lastCheckError == nil)
    }

    @Test func lifetimeEntitlementIsProAndCreatedCustomerAnswer201Works() async {
        let transport = RecordingTransport(RecordingTransport.json(201, Fixtures.proBody(expires: nil)))
        let service = Fixtures.service(transport: transport)
        #expect(await service.refresh() == .pro(expiresAt: nil))
    }

    @Test func noEntitlementKeepsTrial() async {
        let transport = RecordingTransport(RecordingTransport.json(201, Fixtures.noEntitlementBody))
        let service = Fixtures.service(transport: transport)
        #expect(await service.refresh().daysLeft == 14)
    }

    @Test func expiredEntitlementIsNotPro() async {
        let clock = TestClock()
        clock.advance(by: 30 * day)
        let vault = MemoryVault(record: LicenseRecord(appUserID: Fixtures.appUserID, trialStartedAt: Fixtures.start))
        let body = Fixtures.proBody(expires: Fixtures.start.addingTimeInterval(29 * day))
        let service = Fixtures.service(vault: vault, transport: RecordingTransport(RecordingTransport.json(200, body)), clock: clock)
        #expect(await service.refresh() == .trialExpired(endedAt: Fixtures.start.addingTimeInterval(14 * day)))
    }

    @Test func storeBillingGracePeriodCountsAsActive() async {
        let clock = TestClock()
        let body = Fixtures.proBody(expires: Fixtures.start.addingTimeInterval(-day), grace: Fixtures.start.addingTimeInterval(3 * day))
        let service = Fixtures.service(transport: RecordingTransport(RecordingTransport.json(200, body)), clock: clock)
        #expect(await service.refresh().isPaidPro)
    }

    @Test func cancelledProDropsToFreeOnSuccessfulCheck() async {
        let clock = TestClock()
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: Fixtures.start.addingTimeInterval(365 * day))))
        let service = Fixtures.service(transport: transport, clock: clock)
        #expect(await service.refresh().isPaidPro)
        clock.advance(by: 20 * day)
        transport.setHandler(RecordingTransport.json(200, Fixtures.noEntitlementBody))
        #expect(await service.refresh() == .free)
    }

    // MARK: Offline grace

    @Test func networkFailureDoesNotDowngradeRecentlyVerifiedPro() async {
        let clock = TestClock()
        let expires = Fixtures.start.addingTimeInterval(365 * day)
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: expires)))
        let service = Fixtures.service(transport: transport, clock: clock)
        _ = await service.refresh()
        transport.setHandler(RecordingTransport.offline)
        clock.advance(by: 3600)
        #expect(await service.refresh() == .pro(expiresAt: expires))
        #expect(await service.lastCheckError == .network("URLError \(URLError.Code.notConnectedToInternet.rawValue)"))
        for status in [500, 503, 429, 401] {
            transport.setHandler(RecordingTransport.json(status, "oops"))
            #expect(await service.refresh() == .pro(expiresAt: expires))
        }
    }

    @Test func offlineGraceWindowAndItsExpiry() async {
        let clock = TestClock()
        let vault = MemoryVault()
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: Fixtures.start.addingTimeInterval(365 * day))))
        let service = Fixtures.service(vault: vault, transport: transport, clock: clock)
        _ = await service.refresh()
        transport.setHandler(RecordingTransport.offline)

        clock.advance(by: day + 1)
        #expect(await service.isRefreshDue())
        let graceEnd = Fixtures.start.addingTimeInterval(7 * day)
        #expect(await service.refreshIfDue() == .proOfflineGrace(lastVerifiedAt: Fixtures.start, graceEndsAt: graceEnd))
        #expect(await service.featureGate().canUseFixAll)

        clock.advance(to: graceEnd.addingTimeInterval(-1))
        #expect(await service.refresh().isPaidPro)

        clock.advance(to: graceEnd)
        // Past the 14-day trial and Pro was verified once: Free, not "trial expired".
        clock.advance(by: 7 * day)
        #expect(await service.refresh() == .free)
        #expect(await !service.featureGate().canUseMCPTaskLoop)
        #expect(vault.record?.lastVerified?.verifiedAt == Fixtures.start)
    }

    @Test func graceEndInsideTrialFallsBackToTrial() async {
        let clock = TestClock()
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        let service = Fixtures.service(transport: transport, clock: clock)
        _ = await service.refresh()
        transport.setHandler(RecordingTransport.offline)
        clock.advance(by: 8 * day)
        #expect(await service.refresh() == .trial(daysLeft: 6, endsAt: Fixtures.start.addingTimeInterval(14 * day)))
    }

    @Test func recoveringNetworkRestoresPro() async {
        let clock = TestClock()
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        let service = Fixtures.service(transport: transport, clock: clock)
        _ = await service.refresh()
        transport.setHandler(RecordingTransport.offline)
        clock.advance(by: 2 * day)
        #expect(await service.refresh().isPaidPro)
        #expect(await service.currentState() != .pro(expiresAt: nil))
        transport.setHandler(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        #expect(await service.refresh() == .pro(expiresAt: nil))
        #expect(await service.lastCheckError == nil)
        #expect(await !service.isRefreshDue())
    }

    // MARK: Malformed responses

    @Test(arguments: [
        "not json",
        "{}",
        "{\"subscriber\": 3}",
        "{\"subscriber\":{\"entitlements\":{\"pro\":{\"expires_date\":\"tomorrow\"}}}}",
        "{\"subscriber\":{\"entitlements\":{\"pro\":{\"expires_date\":42}}}}",
    ])
    func malformedResponseKeepsStateAndReportsError(body: String) async {
        let service = Fixtures.service(transport: RecordingTransport(RecordingTransport.json(200, body)))
        #expect(await service.refresh().daysLeft == 14)
        guard case .malformedResponse = await service.lastCheckError else {
            Issue.record("expected malformedResponse")
            return
        }
    }

    @Test func malformedResponseDoesNotDowngradePro() async {
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        let service = Fixtures.service(transport: transport)
        _ = await service.refresh()
        transport.setHandler(RecordingTransport.json(200, "<html>captive portal</html>"))
        #expect(await service.refresh() == .pro(expiresAt: nil))
    }

    // MARK: Licensing off

    @Test func licensingOffAllowsEverythingAndNeverStoresOrCalls() async {
        let vault = MemoryVault()
        let transport = RecordingTransport(RecordingTransport.offline)
        let service = Fixtures.service(configuration: nil, vault: vault, transport: transport)
        #expect(await service.currentState() == .licensingOff)
        #expect(await service.refresh() == .licensingOff)
        #expect(await service.refreshIfDue() == .licensingOff)
        #expect(await service.purchaseURL() == nil)
        #expect(await service.licenseCode() == nil)
        let gate = await service.featureGate()
        #expect(gate.canConnectAnotherAccount(currentAccountCount: 50))
        #expect(gate.canUseMCPTaskLoop && gate.canUseRules && gate.canUseFixAll)
        #expect(transport.requests.isEmpty)
        #expect(vault.saves == 0)
        #expect(!service.isEnabled)
    }

    // MARK: License code

    @Test func adoptingLicenseCodeKeepsTrialStartAndChecksNewID() async {
        let clock = TestClock()
        let vault = MemoryVault()
        let transport = RecordingTransport(RecordingTransport.json(200, Fixtures.noEntitlementBody))
        let service = Fixtures.service(vault: vault, transport: transport, clock: clock)
        _ = await service.refresh()
        clock.advance(by: 20 * day)
        transport.setHandler(RecordingTransport.json(200, Fixtures.proBody(expires: nil)))
        let code = "mc_aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        #expect(await service.adoptLicenseCode("  \(code)\n") == .pro(expiresAt: nil))
        #expect(vault.record?.appUserID == code)
        #expect(vault.record?.trialStartedAt == Fixtures.start)
        #expect(transport.requests.last?.url.lastPathComponent == code)
        #expect(await service.adoptLicenseCode("bad code/../x") == nil)
        #expect(await service.licenseCode() == code)
    }

    @Test func purchaseURLCarriesAppUserID() async {
        let service = Fixtures.service(transport: RecordingTransport(RecordingTransport.offline))
        #expect(await service.purchaseURL()?.absoluteString == "https://pay.rev.cat/testtoken/\(Fixtures.appUserID)")
    }
}

extension LicenseState {
    var daysLeft: Int? {
        if case .trial(let days, _) = self { return days }
        return nil
    }
}
