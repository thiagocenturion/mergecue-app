import Foundation
import MergeCueCore
import MergeCueRuntime

/// What the alert says, and offers, when MergeCue can't open.
nonisolated struct LaunchProblem: Equatable {
    enum Action: Equatable {
        /// Moves the damaged database at `path` into a folder next to it and launches again.
        case startNewDatabase(path: String)
        case showInFinder(path: String)
        case quit

        var title: String {
            switch self {
            case .startNewDatabase: "Start with a New Database"
            case .showInFinder: "Show in Finder"
            case .quit: "Quit"
            }
        }
    }

    var title: String
    var message: String
    var isCritical = true
    /// In button order; the first one is the default.
    var actions: [Action] = [.quit]

    /// - Parameter otherCopyIsRunning: another MergeCue may have the database open, so it must not be moved.
    init(_ error: any Error, otherCopyIsRunning: Bool) {
        switch error as? RuntimeError {
        case .alreadyRunning(let socketPath):
            title = "MergeCue is already running"
            message = "Another copy of MergeCue is serving the local agent channel (\(socketPath)). Use the MergeCue icon in the menu bar, or quit the other copy and open MergeCue again."
            isCritical = false
        case .databaseDamaged(let path, _) where otherCopyIsRunning:
            title = "MergeCue can't read its data"
            message = "The database is damaged, and another copy of MergeCue is running. Quit the other copy, then open MergeCue again."
            actions = [.quit, .showInFinder(path: path)]
        case .databaseDamaged(let path, let isDemo):
            title = isDemo ? "MergeCue can't read its demo data" : "MergeCue can't read its data"
            message = isDemo
                ? "The demo database is damaged. Start with a new one to open the demo again. Your own accounts and data are not affected."
                : "The database is damaged. If you have a backup of it, quit and put it back. Otherwise start with a new one: you connect your accounts again, and tasks, rules, checkout mappings and most settings start over. Your code and your pull requests are not affected.\n\nMergeCue keeps the damaged database in a folder next to the new one."
            actions = [.startNewDatabase(path: path), .showInFinder(path: path), .quit]
        case .databaseTooNew:
            title = "This version of MergeCue is too old for your data"
            message = "A newer version of MergeCue saved it. Install the latest version, then open MergeCue again. Your data was not changed."
        default:
            title = "MergeCue couldn't start"
            message = SecretRedactor.redact((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}
