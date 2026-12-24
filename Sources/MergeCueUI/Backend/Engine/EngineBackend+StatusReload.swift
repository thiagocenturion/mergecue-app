import Foundation
import MergeCueCore
import MergeCueEngine

// Status-only reloads (bug-perf audit BP-M7 c, D115). Sync reports account status several times per cycle per
// account (`.syncStatus`); each used to rebuild the whole `AppState` from a full engine snapshot (every attention
// item, change request and task). When nothing but `.syncStatus` arrived since the last load, only the fields that
// change carries are re-read and the rest of the last state is reused.

extension EngineBackend {
    /// What `loadState()` has to read again.
    enum PendingReload: Sendable, Equatable {
        /// Nothing recorded (a reload the model asked for on its own): read everything, to be safe.
        case none
        /// Only `.syncStatus` changes since the last load.
        case statusOnly
        /// Anything else (a command, a local change, any other engine change, the first load).
        case full
    }

    struct ReloadCounts: Sendable, Equatable {
        var full = 0
        var statusOnly = 0
    }

    /// The next `loadState()` reads the whole snapshot.
    func markFullReload() {
        pendingReload = .full
    }

    func noteEngineChange(_ change: EngineChange) {
        switch (change, pendingReload) {
        case (.syncStatus, .none): pendingReload = .statusOnly
        case (.syncStatus, _): break
        default: pendingReload = .full
        }
    }

    /// The last state with what a `.syncStatus` change can touch read again: account statuses, the notification
    /// pause, quiet hours, notification and tracking preferences, runtime info. Nil when the read fails (the caller
    /// falls back to a full snapshot).
    func loadStatusOnly(from previous: AppState) async -> AppState? {
        let engine = runtime.engine
        guard let accounts = try? await engine.accountStates() else { return nil }
        // A different set of accounts is never status-only (`.accounts` is emitted then, but be safe).
        guard accounts.map(\.account.id) == previous.accounts.map(\.id) else { return nil }
        var state = previous
        state.accounts = Self.accountStates(accounts)
        state.notificationsPausedUntil = await engine.notificationsPausedUntil()
        state.quietHours = await engine.quietHours()
        state.notificationPreferences = await engine.notificationPreferences()
        state.trackingPreferences = await engine.trackingPreferences()
        state.runtime = await runtimeInfo()
        reloadCounts.statusOnly += 1
        lastState = state
        return state
    }
}
