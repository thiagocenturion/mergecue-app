import Foundation
import os
import MergeCueCore

/// The production transport: an ephemeral `URLSession` with no cookies, no URL cache and no stored URL
/// credentials, a 30 s request timeout and `User-Agent: MergeCue/<version>`.
///
/// Redirects are followed, but credential-bearing headers are stripped when a redirect leaves the original origin
/// (e.g. GitHub Actions log downloads redirect to blob storage), and `https` → `http` downgrades are refused (the
/// 3xx response is returned as-is).
public final class URLSessionTransport: HTTPTransport {
    /// Default per-request timeout in seconds.
    public static let defaultTimeout: TimeInterval = 30
    /// Largest response body accepted (L1): 64 MiB, far above any API page or CI log MergeCue reads. A larger body
    /// fails with `URLError(.dataLengthExceedsMaximum)` as soon as it is announced or received, instead of being
    /// buffered whole.
    public static let defaultMaxResponseBytes = 64 * 1024 * 1024

    public let timeout: TimeInterval
    public let userAgent: String
    /// See `defaultMaxResponseBytes`.
    public let maxResponseBytes: Int
    private let session: URLSession

    /// - Parameters:
    ///   - timeout: Idle timeout per request (default 30 s). The whole transfer may take up to 10× longer so large
    ///     CI logs can finish downloading.
    ///   - userAgent: Defaults to `MergeCue/<CFBundleShortVersionString>` (or `MergeCue/dev`).
    public convenience init(timeout: TimeInterval = URLSessionTransport.defaultTimeout, userAgent: String = URLSessionTransport.defaultUserAgent) {
        self.init(timeout: timeout, userAgent: userAgent, maxResponseBytes: Self.defaultMaxResponseBytes, protocolClasses: nil)
    }

    /// Tests: a smaller body cap and `URLProtocol` stubs in front of the network.
    init(timeout: TimeInterval, userAgent: String, maxResponseBytes: Int, protocolClasses: [AnyClass]?) {
        let timeout = timeout.isFinite && timeout > 0 ? timeout : Self.defaultTimeout
        self.timeout = timeout
        self.userAgent = userAgent
        self.maxResponseBytes = max(1, maxResponseBytes)
        let configuration = Self.makeConfiguration(timeout: timeout, userAgent: userAgent)
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        self.session = URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    // MARK: Configuration

    /// The session configuration used by the transport (exposed for tests).
    public static func makeConfiguration(timeout: TimeInterval, userAgent: String) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 10
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return configuration
    }

    /// `MergeCue/<version>` from the main bundle's `CFBundleShortVersionString`, or `MergeCue/dev`.
    public static var defaultUserAgent: String {
        userAgent(forVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    /// `MergeCue/<version>`; a missing, empty or malformed version becomes `dev`.
    public static func userAgent(forVersion version: String?) -> String {
        let allowed = CharacterSet(charactersIn: "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.-_+")
        let trimmed = (version ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isValid = !trimmed.isEmpty && trimmed.count <= 64
            && trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
        return "MergeCue/\(isValid ? trimmed : "dev")"
    }

    // MARK: HTTPTransport

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let urlRequest = makeURLRequest(request)
        let counter = BoundedDataTask(limit: maxResponseBytes)
        let (data, response) = try await counter.run(urlRequest, in: session)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            guard let name = key as? String else { continue }
            headers[name] = (value as? String) ?? String(describing: value)
        }
        let hops = counter.hops
        if hops > 0 { headers[HTTPHeaders.redirectHops] = String(hops) }
        return HTTPResponse(status: http.statusCode, headers: headers, body: data, url: http.url ?? request.url)
    }

    func makeURLRequest(_ request: HTTPRequest) -> URLRequest {
        var urlRequest = URLRequest(url: request.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        urlRequest.httpMethod = request.method
        urlRequest.httpShouldHandleCookies = false
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        if urlRequest.value(forHTTPHeaderField: "User-Agent") == nil {
            urlRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }
        urlRequest.httpBody = request.body
        return urlRequest
    }
}

// MARK: - Redirects

/// Decides how a redirect is followed without leaking credentials to another origin.
public enum RedirectPolicy {
    /// Headers removed when a redirect changes scheme, host or port.
    public static let credentialHeaders = ["Authorization", "Proxy-Authorization", "PRIVATE-TOKEN", "JOB-TOKEN", "Cookie"]

    /// The request to follow for a redirect from `original` to `proposed`, or nil to stop (the 3xx is returned).
    /// Cross-origin redirects lose credential-bearing headers; `https` → `http` downgrades are refused.
    public static func followRequest(original: URLRequest?, proposed: URLRequest) -> URLRequest? {
        guard let target = proposed.url, let scheme = target.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            return nil
        }
        guard let source = original?.url else {
            return stripCredentials(proposed)
        }
        if source.scheme?.lowercased() == "https", scheme == "http" {
            return nil
        }
        guard Origin(source) == Origin(target) else { return stripCredentials(proposed) }
        // URLSession drops `Authorization` from the proposed request even for a same-origin redirect (Bitbucket's
        // PR diffstat/commits redirect within api.bitbucket.org), so carry the original credentials over.
        return restoringCredentials(from: original, into: proposed)
    }

    private static func restoringCredentials(from original: URLRequest?, into proposed: URLRequest) -> URLRequest {
        guard let original else { return proposed }
        var copy = proposed
        for name in credentialHeaders {
            if let value = original.value(forHTTPHeaderField: name), copy.value(forHTTPHeaderField: name) == nil {
                copy.setValue(value, forHTTPHeaderField: name)
            }
        }
        return copy
    }

    private static func stripCredentials(_ request: URLRequest) -> URLRequest {
        var copy = request
        for name in credentialHeaders {
            copy.setValue(nil, forHTTPHeaderField: name)
        }
        return copy
    }
}

/// Scheme + host + effective port.
struct Origin: Hashable {
    let scheme: String
    let host: String
    let port: Int?

    init(_ url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        self.scheme = scheme
        self.host = url.host(percentEncoded: false)?.lowercased() ?? ""
        switch (url.port, scheme) {
        case (.some(let port), _): self.port = port
        case (nil, "https"): self.port = 443
        case (nil, "http"): self.port = 80
        default: self.port = nil
        }
    }
}

/// One request as a data task with its own delegate: applies `RedirectPolicy`, counts the redirects that were
/// followed, and collects the body up to `limit` bytes (L1), cancelling the transfer as soon as it is exceeded.
private final class BoundedDataTask: NSObject, URLSessionDataDelegate, Sendable {
    private struct State: Sendable {
        var body = Data()
        var response: URLResponse?
        var hops = 0
        var tooLarge = false
        var continuation: CheckedContinuation<(Data, URLResponse), any Error>?
    }

    private let limit: Int
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(limit: Int) {
        self.limit = limit
    }

    var hops: Int { state.withLock { $0.hops } }

    func run(_ request: URLRequest, in session: URLSession) async throws -> (Data, URLResponse) {
        let task = session.dataTask(with: request)
        task.delegate = self
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.withLock { $0.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        let follow = RedirectPolicy.followRequest(original: task.originalRequest, proposed: request)
        if follow != nil { state.withLock { $0.hops += 1 } }
        return follow
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        let announced = response.expectedContentLength
        let tooLarge = announced > Int64(limit)
        state.withLock {
            $0.response = response
            $0.tooLarge = $0.tooLarge || tooLarge
            if !tooLarge, announced > 0 { $0.body.reserveCapacity(Int(announced)) }
        }
        completionHandler(tooLarge ? .cancel : .allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let exceeded = state.withLock { state -> Bool in
            guard !state.tooLarge else { return true }
            if state.body.count + data.count > limit {
                state.tooLarge = true
                state.body = Data()
                return true
            }
            state.body.append(data)
            return false
        }
        if exceeded { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (continuation, result) = state.withLock { state -> (CheckedContinuation<(Data, URLResponse), any Error>?, Result<(Data, URLResponse), any Error>) in
            let continuation = state.continuation
            state.continuation = nil
            if state.tooLarge { return (continuation, .failure(URLError(.dataLengthExceedsMaximum))) }
            if let error { return (continuation, .failure(error)) }
            guard let response = state.response ?? task.response else { return (continuation, .failure(URLError(.badServerResponse))) }
            return (continuation, .success((state.body, response)))
        }
        continuation?.resume(with: result)
    }
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        RedirectPolicy.followRequest(original: task.originalRequest, proposed: request)
    }
}
