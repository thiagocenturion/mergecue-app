import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The approval sheet's button reads as the action it approves, never "Approve Post comment".
@Suite("Approval button copy")
@MainActor
struct ApprovalCopyTests {
    @Test func everyActionReadsNaturally() {
        #expect(ApprovalCopy.approveTitle(.applyPatch) == "Apply Patch")
        #expect(ApprovalCopy.approveTitle(.postReply) == "Post Reply")
        #expect(ApprovalCopy.approveTitle(.postReviewComment) == "Post Comment")
        #expect(ApprovalCopy.approveTitle(.postReviewComment, count: 4) == "Post 4 Comments")
        #expect(ApprovalCopy.approveTitle(.resolveThread) == "Resolve Thread")
        #expect(ApprovalCopy.approveTitle(.requestChanges) == "Request Changes")
        #expect(ApprovalCopy.approveTitle(.commitAndPush) == "Commit and Push")
        #expect(ApprovalCopy.approveTitle(.merge) == "Merge")
        for action in RemoteActionKind.allCases {
            let title = ApprovalCopy.approveTitle(action, count: 3)
            #expect(!title.hasPrefix("Approve "))
            #expect(!title.contains("\u{2014}"))
        }
        #expect(ApprovalCopy.postReplies(1) == "Post 1 Reply")
        #expect(ApprovalCopy.postReplies(4) == "Post 4 Replies")
    }

    @Test func previewCountsTheFindings() {
        let preview = ActionPreview(id: "pv_1", taskID: TaskID.generate(), action: .postReviewComment, title: "", target: "", body: "",
                                    fingerprint: "f", createdAt: testNow, isSimulated: true, findingIDs: ["a", "b", "c", "d"])
        #expect(ApprovalCopy.approveTitle(preview) == "Post 4 Comments")
        #expect(ApprovalCopy.approveHelp(preview).hasPrefix("Approves"))
    }
}
