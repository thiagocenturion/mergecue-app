import Foundation
import MergeCueCore
import MergeCueLicensing
import Synchronization
import Testing
@testable import MergeCueUI

/// payments.md P2 (after Buy Pro, look for the purchase) and P3 (Manage Subscription).
@MainActor
@Suite("After Buy Pro")
struct PurchaseFollowUpTests {
    final class MemoryVault: LicenseRecordStoring, @unchecked Sendable {
        let record = Mutex<LicenseRecord?>(nil)
        func loadRecord() throws -> LicenseRecord? { record.withLock { $0 } }
        func saveRecord(_ record: LicenseRecord) throws { self.record.withLock { $0 = record } }
    }

    /// Answers "no Pro" until `paid` is set, like a checkout finishing in the browser.
    final class SwitchClient: EntitlementChecking, @unchecked Sendable {
        let paid = Mutex<Entitlement?>(nil)
        let calls = Mutex(0)
        func fetchEntitlement(appUserID: String) async throws(EntitlementCheckError) -> Entitlement? {
            calls.withLock { $0 += 1 }
            return paid.withLock { $0 }
        }
    }

    struct Clock: MCClock {
        var now: Date
        func sleep(for seconds: TimeInterval) async throws {}
    }

    final class Now: @unchecked Sendable {
        let value = Mutex(testNow)
    }

    func makeModel(client: SwitchClient, now: Now, recorder: EnvironmentRecorder) async throws -> AppModel {
        let vault = MemoryVault()
        try vault.saveRecord(LicenseRecord(appUserID: "mc_test-license-code", trialStartedAt: testNow.addingTimeInterval(-3 * 86_400)))
        let checkout = try #require(URL(string: "https://pay.example.com/mergecue/{app_user_id}"))
        let service = LicenseService(configuration: LicensingConfiguration(publicAPIKey: "appl_public_test", checkoutURL: checkout),
                                     vault: vault, client: client, clock: Clock(now: testNow))
        var environment = recorder.environment
        environment.licenseService = service
        environment.now = { now.value.withLock { $0 } }
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        await model.startLicensing()
        model.licenseTimerTask?.cancel()
        return model
    }

    @Test func windowIsThirtyMinutesAndEndsOnPro() {
        #expect(!PurchaseWatch.isActive(openedAt: nil, now: testNow, isPaidPro: false))
        #expect(PurchaseWatch.isActive(openedAt: testNow.addingTimeInterval(-29 * 60), now: testNow, isPaidPro: false))
        #expect(!PurchaseWatch.isActive(openedAt: testNow.addingTimeInterval(-30 * 60), now: testNow, isPaidPro: false))
        #expect(!PurchaseWatch.isActive(openedAt: testNow, now: testNow, isPaidPro: true))
        #expect(PurchaseWatch.thankYou == "Pro is active. Thank you!")
    }

    @Test func comingBackAfterPayingTurnsProOnAndThanks() async throws {
        let client = SwitchClient()
        let now = Now()
        let recorder = EnvironmentRecorder()
        let model = try await makeModel(client: client, now: now, recorder: recorder)
        model.purchaseWatchInterval = .seconds(3600)  // the test drives the checks itself
        await model.buyPro()
        model.purchaseWatchTask?.cancel()
        #expect(recorder.opened.first?.host == "pay.example.com")
        #expect(model.isWatchingPurchase)

        // Still unpaid: activating the app asks, nothing changes.
        let before = client.calls.withLock { $0 }
        await model.checkPurchaseIfWaiting()
        #expect(client.calls.withLock { $0 } == before + 1)
        #expect(!model.licenseState.isPaidPro)

        // Paid in the browser; back in the app.
        client.paid.withLock { $0 = Entitlement(identifier: "pro", expiresAt: testNow.addingTimeInterval(30 * 86_400)) }
        await model.checkPurchaseIfWaiting()
        #expect(model.licenseState.isPaidPro)
        #expect(model.banners.contains { $0.message == PurchaseWatch.thankYou })
        #expect(!model.isWatchingPurchase)
        // Not watching any more: no extra calls.
        let after = client.calls.withLock { $0 }
        await model.checkPurchaseIfWaiting()
        #expect(client.calls.withLock { $0 } == after)
    }

    @Test func watchEndsAfterThirtyMinutes() async throws {
        let client = SwitchClient()
        let now = Now()
        let model = try await makeModel(client: client, now: now, recorder: EnvironmentRecorder())
        model.purchaseWatchInterval = .seconds(3600)
        await model.buyPro()
        model.purchaseWatchTask?.cancel()
        now.value.withLock { $0 = testNow.addingTimeInterval(31 * 60) }
        #expect(!model.isWatchingPurchase)
        let calls = client.calls.withLock { $0 }
        await model.checkPurchaseIfWaiting()
        #expect(client.calls.withLock { $0 } == calls)
    }

    @Test func manageSubscriptionUsesRevenueCatsPageElsePaddle() async throws {
        let client = SwitchClient()
        let recorder = EnvironmentRecorder()
        let model = try await makeModel(client: client, now: Now(), recorder: recorder)
        await model.manageSubscription()
        #expect(recorder.opened.last == URL(string: "https://paddle.net"))
        client.paid.withLock {
            $0 = Entitlement(identifier: "pro", expiresAt: testNow.addingTimeInterval(86_400),
                             managementURL: URL(string: "https://customer-portal.paddle.com/cpl_123"))
        }
        await model.refreshLicense()
        await model.manageSubscription()
        #expect(recorder.opened.last == URL(string: "https://customer-portal.paddle.com/cpl_123"))
        #expect(LicenseCopy.offersManageSubscription(.pro(expiresAt: testNow)))
        #expect(!LicenseCopy.offersManageSubscription(.pro(expiresAt: nil)), "lifetime has nothing to manage")
        #expect(!LicenseCopy.offersManageSubscription(.trial(daysLeft: 3, endsAt: testNow)))
    }

    @Test func managementURLIsReadHTTPSOnly() throws {
        func body(_ url: String) -> Data {
            Data(#"{"subscriber":{"management_url":"\#(url)","entitlements":{"pro":{"expires_date":"2027-01-27T00:00:00Z"}}}}"#.utf8)
        }
        let https = try RevenueCatEntitlementClient.parseEntitlement(body("https://customer-portal.paddle.com/cpl_1"), entitlementID: "pro")
        #expect(https?.managementURL?.absoluteString == "https://customer-portal.paddle.com/cpl_1")
        let http = try RevenueCatEntitlementClient.parseEntitlement(body("http://customer-portal.paddle.com/cpl_1"), entitlementID: "pro")
        #expect(http?.managementURL == nil)
        let js = try RevenueCatEntitlementClient.parseEntitlement(body("javascript:alert(1)"), entitlementID: "pro")
        #expect(js?.managementURL == nil)
    }
}
