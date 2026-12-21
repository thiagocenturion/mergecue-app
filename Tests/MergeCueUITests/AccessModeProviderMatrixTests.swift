import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Access-modes report §7 (AM7): every provider under every setup. The preview accounts hold a GitHub token that can
/// write, a GitLab `read_api` token and a read-only Bitbucket API token, so only GitHub can write from the app, and
/// only with writes on.
@MainActor
@Suite("Access modes matrix: provider x setup")
struct AccessModeProviderMatrixTests {
    nonisolated static let cases: [(ProviderKind, AccessSetup)] = ProviderKind.allCases.flatMap { kind in
        AccessSetup.allCases.map { (kind, $0) }
    }

    /// Whether the preview token of `kind` can write (the matrix's "write-capable token").
    static func tokenCanWrite(_ kind: ProviderKind) -> Bool { kind == .github }

    @Test("Approve: in the app only with writes on and a token that can write; else the provider page", arguments: cases)
    func approvalRoute(_ kind: ProviderKind, _ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let snapshot = try #require(model.state.changeRequests.first { $0.key.kind == kind && $0.summary.state == .open })
        let route = try #require(model.approvalRoute(snapshot.key))
        let inApp = setup.writesOn && Self.tokenCanWrite(kind)
        #expect(route.opensBrowser == !inApp, "\(kind) \(setup)")
        if case .browser(let url, let reason) = route {
            #expect(url.host() == snapshot.summary.webURL.host(), "the provider's own page")
            #expect(reason.contains(kind.displayName))
            #expect(!reason.contains("\u{2014}"))
            if kind == .github { #expect(url.path().hasSuffix("/files"), "GitHub approves from the Files tab") }
        }
    }

    @Test("Post reply and resolve fall back to the provider page exactly when the app can't write", arguments: cases)
    func replyAndResolveFallback(_ kind: ProviderKind, _ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let records = model.state.tasks.filter { $0.task.origin.providerKind == kind }
        let canWrite = setup.writesOn && Self.tokenCanWrite(kind)
        for record in records {
            for action in [RemoteActionKind.postReply, .resolveThread] {
                let preview = Self.preview(record, action)
                let fallback = model.browserFallback(for: preview)
                #expect((fallback == nil) == canWrite, "\(kind) \(setup) \(action)")
                guard let fallback else { continue }
                #expect(fallback.title == "\(action.displayName) in \(kind.displayName)")
                #expect(fallback.url.host() == record.task.origin.webURL.host())
                // The reply is copied to paste on the page; a resolution has nothing to paste.
                #expect(fallback.textToCopy == (action == .postReply ? preview.body : nil))
            }
        }
    }

    @Test("The Agents badge in Settings counts unverified registrations only under MCP", arguments: AccessSetup.allCases)
    func agentsBadge(_ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let unverified = model.state.agents.filter { !$0.mcpRegistration.isVerified }.count
        #expect(model.settingsBadge(.agents) == (setup == .full ? unverified : 0))
    }

    @Test("Without the AI, no provider's change request offers an AI action", arguments: ProviderKind.allCases)
    func noAIPerProvider(_ kind: ProviderKind) async throws {
        let model = await makeModel(.noAI)
        let open = model.state.changeRequests.filter { $0.key.kind == kind && $0.summary.state == .open }
        #expect(!open.isEmpty, "the preview data has an open \(kind) change request")
        for snapshot in open {
            #expect(!model.showsReviewWithAI(snapshot.key))
            #expect(!model.showsThreadAI(snapshot.key))
            #expect(model.fixAllFeedbackSummary(snapshot.key) == nil)
        }
        for item in model.state.attention where item.providerKind == kind {
            #expect(!PopoverDerivation.primaryAction(for: item, aiEnabled: false).isAI)
        }
    }

    static func preview(_ record: TaskRecord, _ action: RemoteActionKind) -> ActionPreview {
        ActionPreview(
            id: "pv_matrix", taskID: record.id, action: action, title: action.displayName, target: "matrix",
            body: action == .postReply ? "Thanks, fixed in the latest push." : "", headSHA: nil,
            fingerprint: "matrix", warnings: [], canApprove: false, blockedReason: nil,
            createdAt: Date(timeIntervalSince1970: 0), isSimulated: true
        )
    }
}
