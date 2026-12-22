import Darwin
import Dispatch
import Foundation
import Logging
import MCP

/// The MCP stdio transport of `mergecue-mcp`: newline-delimited JSON-RPC messages on stdin/stdout, like the SDK's
/// `StdioTransport`, but event driven. The SDK transport puts stdin in non-blocking mode and polls it every 10 ms
/// for the whole agent session; this one waits on a `DispatchSourceRead`, so an idle helper does not wake up at
/// all. Reads and writes run on GCD queues, never on Swift's cooperative pool, and the descriptors stay blocking.
///
/// stdout carries the protocol frames this transport writes and nothing else.
public actor DispatchStdioTransport: Transport {
    public nonisolated let logger: Logger

    private let input: Int32
    private let output: Int32
    private let readQueue = DispatchQueue(label: "dev.mergecue.mcp.stdin")
    private let writeQueue = DispatchQueue(label: "dev.mergecue.mcp.stdout")
    private let messages: AsyncThrowingStream<Data, Swift.Error>
    private let continuation: AsyncThrowingStream<Data, Swift.Error>.Continuation
    private var source: DispatchSourceRead?
    private var isConnected = false

    /// - Parameters:
    ///   - input: Descriptor read for incoming messages (default stdin).
    ///   - output: Descriptor written with outgoing messages (default stdout).
    public init(input: Int32 = STDIN_FILENO, output: Int32 = STDOUT_FILENO, logger: Logger? = nil) {
        self.input = input
        self.output = output
        self.logger = logger ?? Logger(label: "dev.mergecue.mcp.transport", factory: { _ in SwiftLogNoOpLogHandler() })
        (messages, continuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()
    }

    public func connect() async throws {
        guard !isConnected else { return }
        isConnected = true
        let reader = FrameReader(descriptor: input, continuation: continuation)
        let source = DispatchSource.makeReadSource(fileDescriptor: input, queue: readQueue)
        source.setEventHandler { [weak source] in
            if !reader.readAvailable() { source?.cancel() }
        }
        source.setCancelHandler { reader.finish() }
        self.source = source
        source.resume()
    }

    public func disconnect() async {
        guard isConnected else { return }
        isConnected = false
        source?.cancel()
        source = nil
        continuation.finish()
    }

    public func send(_ data: Data) async throws {
        guard isConnected else { throw MCPError.transportError(POSIXError(.ENOTCONN)) }
        var line = data
        line.append(UInt8(ascii: "\n"))
        let frame = line
        let output = output
        // Enqueued before the first suspension, so frames keep the order of the `send` calls.
        let failure: Int32? = await withCheckedContinuation { done in
            writeQueue.async { done.resume(returning: Self.writeAll(frame, to: output)) }
        }
        if let failure {
            throw MCPError.transportError(POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO))
        }
    }

    public func receive() -> AsyncThrowingStream<Data, Swift.Error> {
        messages
    }

    /// Writes every byte of `data` with blocking `write(2)` (retrying interrupted and would-block writes). Returns
    /// the errno of a failure, nil on success.
    static func writeAll(_ data: Data, to descriptor: Int32) -> Int32? {
        data.withUnsafeBytes { buffer -> Int32? in
            guard let base = buffer.baseAddress else { return nil }
            var offset = 0
            while offset < buffer.count {
                let written = write(descriptor, base.advanced(by: offset), buffer.count - offset)
                if written > 0 {
                    offset += written
                    continue
                }
                let error = errno
                if written < 0, error == EINTR { continue }
                if written < 0, error == EAGAIN {
                    // Only if another process made the shared descriptor non-blocking: wait until it is writable.
                    var descriptorState = pollfd(fd: descriptor, events: Int16(POLLOUT), revents: 0)
                    _ = poll(&descriptorState, 1, 1_000)
                    continue
                }
                return written < 0 ? error : EIO
            }
            return nil
        }
    }
}

/// Splits what the read source delivers into newline-delimited frames. Used only on the transport's read queue.
private final class FrameReader: @unchecked Sendable {
    private let descriptor: Int32
    private let continuation: AsyncThrowingStream<Data, Swift.Error>.Continuation
    private var pending = Data()
    private var buffer = [UInt8](repeating: 0, count: 64 * 1024)

    init(descriptor: Int32, continuation: AsyncThrowingStream<Data, Swift.Error>.Continuation) {
        self.descriptor = descriptor
        self.continuation = continuation
    }

    /// Reads what is available; false at end of input or on a read error (the source is then cancelled).
    func readAvailable() -> Bool {
        let count = buffer.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
        if count > 0 {
            pending.append(contentsOf: buffer[..<count])
            yieldCompleteFrames()
            return true
        }
        if count < 0, errno == EINTR || errno == EAGAIN { return true }
        return false
    }

    /// End of input: the stream ends (an unterminated last line is dropped, as in the SDK's `StdioTransport`).
    func finish() {
        pending.removeAll()
        continuation.finish()
    }

    private func yieldCompleteFrames() {
        while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
            let frame = pending[pending.startIndex..<newline]
            pending = Data(pending[pending.index(after: newline)...])
            if frame.contains(where: { !Self.isWhitespace($0) }) {
                continuation.yield(Data(frame))
            }
        }
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\r") || byte == UInt8(ascii: "\t")
    }
}
