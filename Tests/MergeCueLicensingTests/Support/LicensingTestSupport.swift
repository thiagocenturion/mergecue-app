import Foundation
import MergeCueCore
import MergeCueLicensing
import MergeCueNetworking
import Synchronization

/// Closure-backed transport that records every request. Never touches the network.
final class RecordingTransport: HTTPTransport {
    typealias Handler = @Sendable (HTTPRequest) throws -> HTTPResponse

    private let state: Mutex<(handler: Handler, requests: [HTTPRequest])>

    init(_ handler: @escaping Handler) {
        state = Mutex((handler, []))
    }

    func setHandler(_ handler: @escaping Handler) {
        state.withLock { $0.handler = handler }
    }

    var requests: [HTTPRequest] { state.withLock { $0.requests } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let handler = state.withLock { state -> Handler in
            state.requests.append(request)
            return state.handler
        }
        return try handler(request)
    }

    static func json(_ status: Int, _ body: String) -> Handler {
        { request in HTTPResponse(status: status, body: Data(body.utf8), url: request.url) }
    }

    static let offline: Handler = { _ in throw URLError(.notConnectedToInternet) }
}

/// Clean-room record store for tests.
final class MemoryVault: LicenseRecordStoring {
    private let state: Mutex<(record: LicenseRecord?, saves: Int, failLoad: Bool)>

    init(record: LicenseRecord? = nil, failLoad: Bool = false) {
        state = Mutex((record, 0, failLoad))
    }

    var record: LicenseRecord? { state.withLock { $0.record } }
    var saves: Int { state.withLock { $0.saves } }

    func loadRecord() throws -> LicenseRecord? {
        try state.withLock { state in
            if state.failLoad { throw CredentialStoreError.unavailable("locked") }
            return state.record
        }
    }

    func saveRecord(_ record: LicenseRecord) throws {
        state.withLock { state in
            state.record = record
            state.saves += 1
        }
    }
}

enum Fixtures {
    static let day: TimeInterval = 86_400
    static let start = Date(timeIntervalSince1970: 1_767_225_600) // TestClock default, 2026-01-01T00:00:00Z
    static let appUserID = "mc_00000000-0000-4000-8000-000000000001"

    static let configuration = LicensingConfiguration(
        publicAPIKey: "appl_test_public_key",
        checkoutURL: URL(string: "https://pay.rev.cat/testtoken")!,
        apiBaseURL: URL(string: "https://rc.example.test/v1")!
    )

    static func iso(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }

    /// A RevenueCat subscriber body with the `pro` entitlement expiring at `expires` (nil = lifetime).
    static func proBody(expires: Date?, grace: Date? = nil) -> String {
        let expiresJSON = expires.map { "\"\(iso($0))\"" } ?? "null"
        let graceJSON = grace.map { "\"\(iso($0))\"" } ?? "null"
        return """
        {"request_date":"2026-01-01T00:00:00Z","request_date_ms":1767225600000,
         "subscriber":{"original_app_user_id":"\(appUserID)","entitlements":{
           "pro":{"expires_date":\(expiresJSON),"grace_period_expires_date":\(graceJSON),
                  "product_identifier":"mergecue_pro_yearly","purchase_date":"2025-12-31T10:00:00Z"}},
         "subscriptions":{},"non_subscriptions":{}}}
        """
    }

    static let noEntitlementBody = """
    {"request_date":"2026-01-01T00:00:00Z","subscriber":{"original_app_user_id":"\(appUserID)","entitlements":{},
     "subscriptions":{}}}
    """

    static func service(
        configuration: LicensingConfiguration? = Fixtures.configuration,
        vault: MemoryVault = MemoryVault(),
        transport: RecordingTransport,
        clock: TestClock = TestClock()
    ) -> LicenseService {
        let client = configuration.map { RevenueCatEntitlementClient(configuration: $0, transport: transport) }
        return LicenseService(
            configuration: configuration, vault: vault, client: client, clock: clock,
            makeAppUserID: { Fixtures.appUserID }
        )
    }
}
