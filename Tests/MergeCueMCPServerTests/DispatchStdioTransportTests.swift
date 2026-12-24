import Darwin
import Foundation
import Testing
@testable import MergeCueMCPServer

/// `mergecue-mcp`'s event-driven stdio transport: same newline framing as the SDK's, no polling, blocking descriptors.
@Suite("Dispatch stdio transport", .timeLimit(.minutes(1)))
struct DispatchStdioTransportTests {
    private static func pipePair() throws -> (read: Int32, write: Int32) {
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { throw POSIXError(.EIO) }
        return (fds[0], fds[1])
    }

    private static func write(_ text: String, to fd: Int32) {
        _ = DispatchStdioTransport.writeAll(Data(text.utf8), to: fd)
    }

    @Test func framesSplitAcrossReadsAndBatchedInOneReadAreDelivered() async throws {
        let input = try Self.pipePair(), output = try Self.pipePair()
        defer { close(input.read); close(output.read); close(output.write) }
        let transport = DispatchStdioTransport(input: input.read, output: output.write)
        try await transport.connect()
        var iterator = await transport.receive().makeAsyncIterator()

        Self.write("{\"id\":1}\n{\"id\":2}\n\n{\"id\"", to: input.write)
        #expect(try await iterator.next().map { String(decoding: $0, as: UTF8.self) } == "{\"id\":1}")
        #expect(try await iterator.next().map { String(decoding: $0, as: UTF8.self) } == "{\"id\":2}")
        Self.write(":3}\n", to: input.write)
        #expect(try await iterator.next().map { String(decoding: $0, as: UTF8.self) } == "{\"id\":3}")

        // The descriptors stay blocking (the SDK transport set O_NONBLOCK and polled every 10 ms).
        #expect(fcntl(input.read, F_GETFL) & O_NONBLOCK == 0)

        // End of input ends the stream.
        close(input.write)
        #expect(try await iterator.next() == nil)
        await transport.disconnect()
    }

    @Test func sendWritesOneNewlineTerminatedFramePerMessageInOrder() async throws {
        let input = try Self.pipePair(), output = try Self.pipePair()
        defer { close(input.read); close(input.write); close(output.read) }
        let transport = DispatchStdioTransport(input: input.read, output: output.write)
        try await transport.connect()
        for index in 0..<50 {
            try await transport.send(Data("{\"n\":\(index)}".utf8))
        }
        await transport.disconnect()
        close(output.write)
        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(output.read, &buffer, buffer.count)
            if count <= 0 { break }
            received.append(contentsOf: buffer[..<count])
        }
        let expected = (0..<50).map { "{\"n\":\($0)}\n" }.joined()
        #expect(String(decoding: received, as: UTF8.self) == expected)
        await #expect(throws: (any Error).self) { try await transport.send(Data("{}".utf8)) }
    }
}
