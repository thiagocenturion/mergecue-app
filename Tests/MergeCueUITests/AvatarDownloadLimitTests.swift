import Foundation
@testable import MergeCueUI
import Testing

/// The avatar download stops at its size limit instead of taking in whatever a host sends (S3-I1).
@Suite struct AvatarDownloadLimitTests {
    private let loader = AvatarHTTPLoader(protocolClasses: [AvatarHostStub.self])

    private func load(_ path: String) async throws -> Data {
        try await loader.imageData(for: #require(URL(string: "https://avatars.example.test/\(path)")))
    }

    @Test func aNormalImageArrivesWhole() async throws {
        #expect(try await load("small") == Data(repeating: 7, count: 5000))
    }

    @Test func aHostThatAnnouncesTooMuchIsRefused() async {
        await #expect { try await load("announced") } throws: { Self.isTooLarge($0) }
    }

    @Test func aHostThatKeepsSendingIsCutOff() async {
        await #expect { try await load("endless") } throws: { Self.isTooLarge($0) }
    }

    @Test func anythingButAnImageIsRefused() async {
        await #expect(throws: AvatarHTTPLoader.LoadError.self) { try await load("page") }
    }

    private static func isTooLarge(_ error: any Error) -> Bool {
        if case AvatarHTTPLoader.LoadError.tooLarge = error { true } else { false }
    }
}

/// Answers `avatars.example.test` in process.
private final class AvatarHostStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == "avatars.example.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let limit = AvatarImageStore.maxImageBytes
        var headers = ["Content-Type": "image/png"], body = Data(repeating: 7, count: 5000)
        switch url.lastPathComponent {
        case "announced": headers["Content-Length"] = "\(limit + 1)"
        case "endless": body = Data(repeating: 7, count: limit + 100_000)
        case "page": headers["Content-Type"] = "text/html"
        default: headers["Content-Length"] = "\(body.count)"
        }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}
