import Dispatch
import Foundation
import Testing
@testable import WorkspaceInspector

/// The checkout walk blocks on the file system, so it runs on GCD and never holds a cooperative-pool thread.
@Suite("Checkout walk off the cooperative pool")
struct OffPoolWalkTests {
    @Test func blockingWorkRunsOnADispatchQueue() async {
        let label = await GitWorkspaceInspector.offCooperativePool { _ in String(cString: __dispatch_queue_get_label(nil)) }
        #expect(!label.contains("cooperative"))
        #expect(label.contains("utility"))
    }

    @Test func cancellingTheCallerStopsTheBlockingWork() async {
        let started = DispatchSemaphore(value: 0)
        let task = Task {
            await GitWorkspaceInspector.offCooperativePool { isCancelled in
                started.signal()
                // Bounded: about 20 s at most, so a broken flag fails the test instead of hanging it.
                for _ in 0..<20_000 {
                    if isCancelled() { return true }
                    usleep(1_000)
                }
                return false
            }
        }
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                started.wait()
                continuation.resume()
            }
        }
        task.cancel()
        #expect(await task.value, "the walk sees the caller's cancellation")
    }

    @Test func walkStopsWhenItsFlagIsSet() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "walk-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "a/b"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var walk = CheckoutWalk(maxDepth: 4, maxDirectories: 100, maxCheckouts: 10)
        walk.isCancelled = { true }
        walk.walk(root: root.path)
        #expect(walk.wasCancelled)
        #expect(walk.visited == 0)
    }
}
