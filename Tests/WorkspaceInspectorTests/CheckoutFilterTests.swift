import Foundation
import MergeCueCore
import Testing
@testable import WorkspaceInspector

/// L2: preparing a task's worktree runs no filter driver the pull request's attributes select, and git-lfs does
/// not download (pointer files are left instead).
@Suite("Worktree checkout runs no filters (L2)")
struct CheckoutFilterTests {
    @Test func worktreeCheckoutNeutralizesFilterDrivers() async throws {
        let sandbox = try GitSandbox()
        let scenario = try RemoteScenario(sandbox: sandbox)
        let checkout = try scenario.userCheckout()
        let marker = sandbox.url("PWNED-smudge")
        _ = try sandbox.git(["config", "filter.evil.smudge", GitDirPinningTests.evilFilter(marker)], in: checkout)
        try sandbox.write("* filter=evil\n", to: checkout.appending(path: ".git/info/attributes"))

        let inspector = sandbox.inspector()
        let prepared = try await inspector.prepareWorktree(WorktreeRequest(
            taskID: .sample("lfs123"), checkoutPath: checkout.path,
            fetch: FetchHeadSpec(remoteURLs: [RemoteScenario.originHTTPS], refspec: "refs/pull/42/head"),
            destinationRoot: sandbox.worktreeRoot.path
        ))
        #expect(try sandbox.read(URL(fileURLWithPath: prepared.path).appending(path: "src/app.txt")) == RemoteScenario.appPull)
        #expect(!FileManager.default.fileExists(atPath: marker.path), "a filter driver ran during checkout")
        #expect(GitWorkspaceInspector.checkoutEnvironment["GIT_LFS_SKIP_SMUDGE"] == "1")

        // (Only a smudge driver: the owner's own `git status` in their checkout would run a clean driver anyway.)
        // Sanity check: a plain worktree checkout does run the driver, so the test would catch a regression.
        _ = try sandbox.git(["worktree", "add", "--detach", "-q", sandbox.url("plain").path, scenario.pullSHA], in: checkout, allowFailure: true)
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }
}
