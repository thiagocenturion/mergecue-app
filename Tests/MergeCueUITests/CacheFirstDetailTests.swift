import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

/// Cache-first detail in the UI (D66): what is stored shows at once, the provider read refreshes it in place, and
/// the shimmer is only for "nothing stored yet". The backend is a fake: no network, no store.
@Suite("Cache-first detail (diff and CI log)", .serialized)
@MainActor
struct CacheFirstDetailTests {
    // MARK: Diff

    @Test func aCurrentFreshStoredDiffShowsWithoutAProviderRead() async throws {
        let (model, backend, snapshot) = try await setUp()
        backend.storedDiff = (Self.diff("stored"), CacheStamp(fetchedAt: testNow.addingTimeInterval(-60), isCurrent: true))
        await model.loadDiffIfNeeded(snapshot)
        #expect(model.diffFiles(for: snapshot)?.first?.path == "stored.swift")
        #expect(backend.calls == ["cachedDiff"])
    }

    @Test func anOldStoredDiffShowsAtOnceAndIsReplacedWhenTheRefreshLands() async throws {
        let (model, backend, snapshot) = try await setUp()
        backend.storedDiff = (Self.diff("stored"), CacheStamp(fetchedAt: testNow.addingTimeInterval(-86_400), isCurrent: true))
        backend.fetchedDiff = Self.diff("fresh")
        let load = Task { await model.loadDiffIfNeeded(snapshot) }
        try await until { model.diffFiles(for: snapshot) != nil }
        #expect(model.diffFiles(for: snapshot)?.first?.path == "stored.swift", "stored diff first")
        #expect(!model.isLoadingDiff(snapshot), "no shimmer while something is shown")
        try await until { backend.calls.contains("loadDiff") }

        backend.network.open()
        await load.value
        #expect(model.diffFiles(for: snapshot)?.first?.path == "fresh.swift", "updated in place")
        #expect(!model.isLoadingDiff(snapshot))
    }

    @Test func nothingStoredShimmersUntilTheProviderAnswers() async throws {
        let (model, backend, snapshot) = try await setUp()
        backend.fetchedDiff = Self.diff("fresh")
        let load = Task { await model.loadDiffIfNeeded(snapshot) }
        try await until { backend.calls.contains("loadDiff") }
        #expect(model.isLoadingDiff(snapshot), "shimmer: nothing to show yet")
        #expect(model.diffFiles(for: snapshot) == nil)

        backend.network.open()
        await load.value
        #expect(model.diffFiles(for: snapshot)?.first?.path == "fresh.swift")
        #expect(!model.isLoadingDiff(snapshot))
    }

    @Test func aDiffStoredForAnOlderHeadIsNotShown() async throws {
        let (model, backend, snapshot) = try await setUp()
        backend.storedDiff = (Self.diff("stored"), CacheStamp(fetchedAt: testNow, isCurrent: false))
        backend.fetchedDiff = Self.diff("fresh")
        let load = Task { await model.loadDiffIfNeeded(snapshot) }
        try await until { backend.calls.contains("loadDiff") }
        #expect(model.diffFiles(for: snapshot) == nil, "line numbers of another head would point at the wrong code")
        #expect(model.isLoadingDiff(snapshot))
        backend.network.open()
        await load.value
        #expect(model.diffFiles(for: snapshot)?.first?.path == "fresh.swift")
    }

    @Test func aFailedRefreshKeepsTheStoredDiff() async throws {
        let (model, backend, snapshot) = try await setUp()
        backend.storedDiff = (Self.diff("stored"), CacheStamp(fetchedAt: testNow.addingTimeInterval(-86_400), isCurrent: true))
        backend.failsFetch = true
        backend.network.open()
        await model.loadDiffIfNeeded(snapshot)
        #expect(model.diffFiles(for: snapshot)?.first?.path == "stored.swift")
        #expect(model.banners.isEmpty)
    }

    // MARK: CI log

    @Test func aCurrentStoredLogShowsWithoutAProviderRead() async throws {
        let (model, backend, _) = try await setUp()
        let check = try #require(model.state.changeRequests.flatMap(\.checks).first?.key)
        backend.storedLog = (LogExcerpt(text: "stored log", truncated: false), CacheStamp(fetchedAt: testNow, isCurrent: true))
        await model.loadLog(for: check)
        #expect(model.logExcerpts[check.id]?.text == "stored log")
        #expect(backend.calls == ["cachedCheckLog"])
    }

    @Test func aStaleStoredLogShowsAtOnceAndARefreshReplacesIt() async throws {
        let (model, backend, _) = try await setUp()
        let check = try #require(model.state.changeRequests.flatMap(\.checks).first?.key)
        backend.storedLog = (LogExcerpt(text: "stored log", truncated: false), CacheStamp(fetchedAt: testNow, isCurrent: false))
        backend.fetchedLog = LogExcerpt(text: "fresh log", truncated: false)
        let load = Task { await model.loadLog(for: check) }
        try await until { backend.calls.contains("loadCheckLog") }
        #expect(model.logExcerpts[check.id]?.text == "stored log")
        backend.network.open()
        await load.value
        #expect(model.logExcerpts[check.id]?.text == "fresh log")
    }

    @Test func onlyAFailureWithNothingShownRaisesABanner() async throws {
        let (model, backend, _) = try await setUp()
        let checks = model.state.changeRequests.flatMap(\.checks).map(\.key)
        let (stale, missing) = (try #require(checks.first), try #require(checks.dropFirst().first))
        backend.failsFetch = true
        backend.network.open()

        backend.storedLog = (LogExcerpt(text: "stored log", truncated: false), CacheStamp(fetchedAt: testNow, isCurrent: false))
        await model.loadLog(for: stale)
        #expect(model.logExcerpts[stale.id]?.text == "stored log")
        #expect(model.banners.isEmpty, "a failed background refresh stays quiet")

        backend.storedLog = nil
        await model.loadLog(for: missing)
        #expect(model.logExcerpts[missing.id] == nil)
        #expect(model.banners.count == 1)
    }

    // MARK: Markdown memo

    @Test func twoGenerationCacheKeepsRecentEntriesAndStaysBounded() {
        var cache = TwoGenerationCache<Int, String>(limit: 3)
        for key in 0..<3 { cache.insert("\(key)", for: key) }
        #expect(cache.value(for: 0) == "0")
        for key in 3..<6 { cache.insert("\(key)", for: key) }
        #expect(cache.count <= 6)
        #expect(cache.value(for: 5) == "5")
        for key in 6..<12 { cache.insert("\(key)", for: key) }
        #expect(cache.value(for: 1) == nil, "old entries are dropped")
        #expect(cache.count <= 6)
    }

    @Test func memoizedMarkdownMatchesAFreshParse() {
        let body = "Preview data: **bold** and `code`, see [docs](https://example.com).\n\n- one\n- two"
        #expect(MarkdownMemo.blocks(body) == MarkdownParser.parse(UIFormat.untrustedDisplay(body)))
        #expect(MarkdownMemo.blocks(body) == MarkdownMemo.blocks(body))
        let rendered = MarkdownMemo.inline("**x** `y`", codeSize: 12, textScale: 1, allowsLinks: true)
        #expect(rendered == MarkdownInline.render("**x** `y`", codeSize: 12, textScale: 1, allowsLinks: true))
    }

    // MARK: Helpers

    /// A model over preview data whose first change request has a line comment without a provider hunk.
    private func setUp() async throws -> (AppModel, CachingBackend, ChangeRequestSnapshot) {
        var state = previewState()
        let index = try #require(state.changeRequests.firstIndex { $0.threads.contains { $0.anchor != nil } })
        let threadIndex = try #require(state.changeRequests[index].threads.firstIndex { $0.anchor != nil })
        state.changeRequests[index].threads[threadIndex].anchor?.diffHunk = nil
        state.changeRequests[index].threads[threadIndex].anchor?.isOutdated = false
        state.changeRequests[index].threads[threadIndex].anchor?.line = 3
        let backend = CachingBackend(state: state)
        let model = AppModel(backend: backend, environment: EnvironmentRecorder().environment)
        await model.reload()
        let snapshot = state.changeRequests[index]
        #expect(model.needsDiff(snapshot))
        return (model, backend, snapshot)
    }

    private static func diff(_ name: String) -> DiffPayload {
        DiffPayload(unifiedDiff: "diff --git a/\(name).swift b/\(name).swift\n@@ -1,3 +1,3 @@\n a\n-b\n+c\n d\n", files: [], truncated: false)
    }

    private func until(_ condition: () -> Bool) async throws {
        let waitEnd = ContinuousClock.now + .seconds(30) // time-based: counted sleeps run out under load
        while !condition(), ContinuousClock.now < waitEnd { try await Task.sleep(for: .milliseconds(5)) }
        #expect(condition(), "condition not reached")
    }
}

/// A gate the fake provider reads wait on.
nonisolated final class NetworkGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func open() {
        lock.lock()
        isOpen = true
        let pending = waiters
        waiters = []
        lock.unlock()
        pending.forEach { $0.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isOpen {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }
}

/// A backend with a detail cache and a slow provider (both fakes).
nonisolated final class CachingBackend: AppBackend, @unchecked Sendable {
    let mode = BackendMode.preview
    let state: AppState
    let network = NetworkGate()
    private let lock = NSLock()
    private var _calls: [String] = []
    var storedDiff: (DiffPayload, CacheStamp)?
    var fetchedDiff: DiffPayload?
    var storedLog: (LogExcerpt, CacheStamp)?
    var fetchedLog: LogExcerpt?
    var failsFetch = false

    init(state: AppState) { self.state = state }

    var calls: [String] {
        lock.lock()
        defer { lock.unlock() }
        return _calls
    }

    private func record(_ call: String) {
        lock.lock()
        _calls.append(call)
        lock.unlock()
    }

    func loadState() async -> AppState { state }
    func changes() -> AsyncStream<Void> { AsyncStream { _ in } }
    func refresh() async {}

    func perform(_ command: AppCommand) async throws -> AppCommandResult {
        switch command {
        case .cachedDiff:
            record("cachedDiff")
            guard let (diff, stamp) = storedDiff else { return .none }
            return AppCommandResult(diff: diff, cached: stamp)
        case .loadDiff:
            record("loadDiff")
            await network.wait()
            if failsFetch { throw AppBackendError.failed("offline") }
            return AppCommandResult(diff: fetchedDiff)
        case .cachedCheckLog:
            record("cachedCheckLog")
            guard let (log, stamp) = storedLog else { return .none }
            return AppCommandResult(logExcerpt: log, cached: stamp)
        case .loadCheckLog:
            record("loadCheckLog")
            await network.wait()
            if failsFetch { throw AppBackendError.failed("offline") }
            return AppCommandResult(logExcerpt: fetchedLog)
        default:
            return .none
        }
    }
}
