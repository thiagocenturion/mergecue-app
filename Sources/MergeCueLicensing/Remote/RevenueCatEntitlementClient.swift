import Foundation
import MergeCueNetworking

/// Why a remote entitlement check failed. Messages never contain the API key.
public enum EntitlementCheckError: Error, Sendable, Hashable {
    /// The request did not reach the server (offline, DNS, TLS, timeout).
    case network(String)
    /// The key was rejected (401/403): a configuration problem, not a downgrade.
    case unauthorized(status: Int)
    /// Any other non-2xx answer (429, 5xx, …).
    case server(status: Int)
    /// The body was not the expected JSON.
    case malformedResponse(String)
}

/// Fetches the current entitlement for an anonymous app user ID.
public protocol EntitlementChecking: Sendable {
    /// The entitlement named by the configuration, or nil when the user does not have it (never had it).
    func fetchEntitlement(appUserID: String) async throws(EntitlementCheckError) -> Entitlement?
}

/// RevenueCat REST v1 client: `GET {base}/subscribers/{app_user_id}` with the **public** app key.
///
/// The request carries only the public key and the anonymous app user ID: no provider tokens, account names or
/// e-mail. `X-Platform` is not sent, so the check is informational (RevenueCat creates the customer on first call
/// and answers 201).
public struct RevenueCatEntitlementClient: EntitlementChecking {
    public let configuration: LicensingConfiguration
    private let transport: any HTTPTransport

    public init(configuration: LicensingConfiguration, transport: any HTTPTransport = URLSessionTransport()) {
        self.configuration = configuration
        self.transport = transport
    }

    /// The request for `appUserID` (exposed for tests).
    public func request(appUserID: String) -> HTTPRequest {
        let url = configuration.apiBaseURL
            .appendingPathComponent("subscribers")
            .appendingPathComponent(appUserID)
        return HTTPRequest(
            method: "GET",
            url: url,
            headers: [
                "Authorization": "Bearer \(configuration.publicAPIKey)",
                "Accept": "application/json",
            ]
        )
    }

    public func fetchEntitlement(appUserID: String) async throws(EntitlementCheckError) -> Entitlement? {
        let response: HTTPResponse
        do {
            response = try await transport.send(request(appUserID: appUserID))
        } catch let error as URLError {
            throw .network("URLError \(error.code.rawValue)")
        } catch {
            throw .network(String(describing: type(of: error)))
        }
        switch response.status {
        case 200, 201:
            return try Self.parseEntitlement(response.body, entitlementID: configuration.entitlementID)
        case 401, 403:
            throw .unauthorized(status: response.status)
        default:
            throw .server(status: response.status)
        }
    }

    // MARK: Parsing

    private struct Body: Decodable {
        struct Subscriber: Decodable {
            let entitlements: [String: RawEntitlement]?
            let management_url: String?
        }
        struct RawEntitlement: Decodable {
            let expires_date: String?
            let grace_period_expires_date: String?
            let product_identifier: String?
            let purchase_date: String?
        }
        let subscriber: Subscriber
    }

    /// Parses a RevenueCat subscriber body and returns `entitlementID`'s entitlement, or nil when absent.
    public static func parseEntitlement(_ data: Data, entitlementID: String) throws(EntitlementCheckError) -> Entitlement? {
        let body: Body
        do {
            body = try JSONDecoder().decode(Body.self, from: data)
        } catch {
            throw .malformedResponse("The subscriber response could not be decoded.")
        }
        guard let raw = body.subscriber.entitlements?[entitlementID] else { return nil }
        return Entitlement(
            identifier: entitlementID,
            expiresAt: try date(raw.expires_date, field: "expires_date"),
            gracePeriodExpiresAt: try date(raw.grace_period_expires_date, field: "grace_period_expires_date"),
            productIdentifier: raw.product_identifier,
            purchasedAt: try date(raw.purchase_date, field: "purchase_date"),
            managementURL: httpsURL(body.subscriber.management_url)
        )
    }

    /// `management_url` only when it is an https URL with a host (anything else is ignored, never an error).
    static func httpsURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme?.lowercased() == "https", let host = url.host,
              !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        return url
    }

    private static func date(_ string: String?, field: String) throws(EntitlementCheckError) -> Date? {
        guard let string else { return nil }
        if let date = try? Date(string, strategy: Date.ISO8601FormatStyle()) { return date }
        if let date = try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        throw .malformedResponse("\(field) is not an ISO 8601 date.")
    }
}
