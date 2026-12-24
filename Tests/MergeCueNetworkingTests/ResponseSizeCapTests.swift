import Foundation
import Testing
@testable import MergeCueNetworking

/// Serves `size` bytes for any `https://stub.test/<size>?length=<announce|none>` URL, in 64 KiB chunks, without
/// touching the network.
final class SizedBodyProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "stub.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let size = Int(url.lastPathComponent) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let announce = url.query?.contains("length=announce") == true
        var headers = ["Content-Type": "text/plain"]
        if announce { headers["Content-Length"] = String(size) }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
        if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
        var sent = 0
        let chunk = Data(repeating: UInt8(ascii: "x"), count: 64 * 1024)
        while sent < size {
            let count = min(chunk.count, size - sent)
            client?.urlProtocol(self, didLoad: chunk.prefix(count))
            sent += count
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// L1: response bodies are capped instead of buffered whole.
@Suite("URLSession transport: response size cap (L1)")
struct ResponseSizeCapTests {
    static func transport(limit: Int) -> URLSessionTransport {
        URLSessionTransport(timeout: 10, userAgent: "MergeCue/test", maxResponseBytes: limit, protocolClasses: [SizedBodyProtocol.self])
    }

    @Test func bodiesUnderTheCapArriveWhole() async throws {
        let response = try await Self.transport(limit: 1_000_000).send(HTTPRequest(url: URL(string: "https://stub.test/200000?length=none")!))
        #expect(response.status == 200)
        #expect(response.body.count == 200_000)
    }

    @Test(arguments: ["announce", "none"])
    func bodiesOverTheCapAreRejected(_ length: String) async throws {
        let transport = Self.transport(limit: 100_000)
        do {
            _ = try await transport.send(HTTPRequest(url: URL(string: "https://stub.test/500000?length=\(length)")!))
            Issue.record("a 500 kB body passed a 100 kB cap")
        } catch let error as URLError {
            #expect(error.code == .dataLengthExceedsMaximum)
        }
    }

    @Test func defaultCapIsGenerous() {
        #expect(URLSessionTransport().maxResponseBytes == URLSessionTransport.defaultMaxResponseBytes)
        #expect(URLSessionTransport.defaultMaxResponseBytes >= 32 * 1024 * 1024)
    }
}
