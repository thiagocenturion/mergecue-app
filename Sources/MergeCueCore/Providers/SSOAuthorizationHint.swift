import Foundation

/// GitHub SAML single sign-on: the token works but is not yet authorized for an organization that enforces SSO
/// (access-modes report §4.1). GitHub says so in the `X-GitHub-SSO` response header:
/// - `required; url=https://github.com/orgs/<org>/sso?authorization_request=…` on a refused request;
/// - `partial-results; organizations=21955855,20582480` when results from those organizations were left out.
///
/// The hint travels as plain text inside `ProviderError.forbidden`'s message (and from there in
/// `AccountSyncState.permissionDenied`), so no stored type changes: `userMessage` writes it and `find(in:)` reads it
/// back for the "Authorize for <org>" button.
public struct SSOAuthorizationHint: Sendable, Codable, Hashable {
    public enum Kind: String, Sendable, Codable, Hashable {
        /// The request was refused until the token is authorized (`required`).
        case required
        /// Some organizations' results were omitted (`partial-results`).
        case partialResults = "partial_results"
    }

    public var kind: Kind
    /// Organization login, when the authorize URL names it (`/orgs/<org>/sso`).
    public var organization: String?
    /// The page where the owner authorizes the token for the organization (https only).
    public var authorizeURL: URL?
    /// Organization IDs from `partial-results`.
    public var organizationIDs: [String]

    public init(kind: Kind, organization: String? = nil, authorizeURL: URL? = nil, organizationIDs: [String] = []) {
        self.kind = kind
        self.organization = organization
        self.authorizeURL = authorizeURL
        self.organizationIDs = organizationIDs
    }

    /// The header GitHub sends.
    public static let headerName = "X-GitHub-SSO"

    /// Parses an `X-GitHub-SSO` header value; nil when it is neither form.
    public static func parse(headerValue: String) -> SSOAuthorizationHint? {
        let parts = headerValue.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first?.lowercased() else { return nil }
        var parameters: [String: String] = [:]
        for part in parts.dropFirst() {
            guard let equals = part.firstIndex(of: "=") else { continue }
            let key = part[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
            parameters[key] = part[part.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        }
        switch first {
        case "required":
            guard let raw = parameters["url"], let url = safeURL(raw) else {
                return SSOAuthorizationHint(kind: .required)
            }
            return SSOAuthorizationHint(kind: .required, organization: organization(in: url), authorizeURL: url)
        case "partial-results":
            let ids = (parameters["organizations"] ?? "").split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return SSOAuthorizationHint(kind: .partialResults, organizationIDs: ids)
        default:
            return nil
        }
    }

    /// The sentence shown to the owner (no em dash). For `required` it ends with the authorize URL so `find(in:)`
    /// can recover it from a stored status message.
    public var userMessage: String {
        switch kind {
        case .required:
            let who = organization.map { "\($0)'s" } ?? "this organization's"
            let base = "Your token isn't authorized for \(who) single sign-on yet."
            guard let authorizeURL else { return base + " Authorize it on GitHub under Settings › Personal access tokens." }
            return base + " Authorize it at \(authorizeURL.absoluteString)"
        case .partialResults:
            return "Some organizations need single sign-on authorization for this token, so their pull requests are missing."
        }
    }

    /// Recovers a hint from a message written by `userMessage` (or any text naming single sign-on and a GitHub
    /// `/sso` URL); nil otherwise.
    public static func find(in message: String) -> SSOAuthorizationHint? {
        let lowered = message.lowercased()
        guard lowered.contains("single sign-on") || lowered.contains("saml") else { return nil }
        if lowered.contains("need single sign-on authorization") {
            return SSOAuthorizationHint(kind: .partialResults)
        }
        let url = message.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:()<>\"'")) }
            .compactMap(safeURL)
            .first { $0.path.lowercased().hasSuffix("/sso") }
        guard let url else { return SSOAuthorizationHint(kind: .required) }
        return SSOAuthorizationHint(kind: .required, organization: organization(in: url), authorizeURL: url)
    }

    /// Button title: "Authorize for acme" / "Authorize single sign-on".
    public var actionTitle: String {
        organization.map { "Authorize for \($0)" } ?? "Authorize single sign-on"
    }

    private static func safeURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    /// `/orgs/<org>/sso` → `<org>`.
    private static func organization(in url: URL) -> String? {
        let components = url.path.split(separator: "/").map(String.init)
        guard let index = components.firstIndex(of: "orgs"), components.indices.contains(index + 1) else { return nil }
        let org = components[index + 1]
        return org.isEmpty || org.lowercased() == "sso" ? nil : org
    }
}
