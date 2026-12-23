import Foundation
import MergeCueRuntime
import Testing
@testable import MergeCueUI

/// What the owner can do when MergeCue can't open (D141).
@Suite("Launch problems")
struct LaunchProblemTests {
    private let path = "/tmp/MergeCue/mergecue.sqlite"

    @Test func aDamagedDatabaseOffersANewOne() {
        let problem = LaunchProblem(RuntimeError.databaseDamaged(path: path, isDemo: false), otherCopyIsRunning: false)
        #expect(problem.actions == [.startNewDatabase(path: path), .showInFinder(path: path), .quit])
        #expect(problem.message.contains("keeps the damaged database"))
    }

    @Test func aDamagedDemoSaysTheOwnersDataIsFine() {
        let problem = LaunchProblem(RuntimeError.databaseDamaged(path: path, isDemo: true), otherCopyIsRunning: false)
        #expect(problem.actions.first == .startNewDatabase(path: path))
        #expect(problem.message.contains("Your own accounts and data are not affected"))
    }

    @Test func theDatabaseIsNeverMovedWhileAnotherCopyRuns() {
        for isDemo in [true, false] {
            let problem = LaunchProblem(RuntimeError.databaseDamaged(path: path, isDemo: isDemo), otherCopyIsRunning: true)
            #expect(!problem.actions.contains(.startNewDatabase(path: path)))
        }
    }

    @Test func dataFromANewerVersionAsksForAnUpdateAndNothingElse() {
        let problem = LaunchProblem(RuntimeError.databaseTooNew, otherCopyIsRunning: false)
        #expect(problem.actions == [.quit])
        #expect(problem.message.contains("Install the latest version"))
    }

    @Test func otherErrorsKeepTheirText() {
        let problem = LaunchProblem(RuntimeError.ipcFailed("no socket"), otherCopyIsRunning: false)
        #expect(problem.title == "MergeCue couldn't start")
        #expect(problem.message.contains("no socket"))
        #expect(problem.actions == [.quit])
    }
}
