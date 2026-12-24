import Foundation
import MergeCueCore
import Testing
@testable import MergeCueEngine

/// S2-H1 guard: approval is blocked when git counts lines the preview doesn't show.
@Suite("Patch preview count check (S2-H1)")
struct PatchCountCheckTests {
    static let patch = "diff --git a/app.py b/app.py\n--- a/app.py\n+++ b/app.py\n@@ -1,2 +1,3 @@\n import os\n+++ 0; payload\n print(1)\n"

    @Test func matchingCountsPass() {
        #expect(PatchPreviewCheck.countMismatch(patch: Self.patch, numstat: [PatchFileCount(path: "app.py", added: 1, removed: 0)]) == nil)
        #expect(PatchPreviewCheck.countMismatch(patch: Self.patch, numstat: nil) == nil)
    }

    @Test func differentCountsBlock() {
        #expect(PatchPreviewCheck.countMismatch(patch: Self.patch, numstat: [PatchFileCount(path: "app.py", added: 2, removed: 0)])
            == PatchPreviewCheck.countMismatchReason)
        #expect(PatchPreviewCheck.countMismatch(patch: Self.patch, numstat: [
            PatchFileCount(path: "app.py", added: 1, removed: 0), PatchFileCount(path: "other.py", added: 1, removed: 1),
        ]) == PatchPreviewCheck.countMismatchReason)
    }

    @Test func binaryChangesBlock() {
        #expect(PatchPreviewCheck.countMismatch(patch: Self.patch, numstat: [PatchFileCount(path: "x.png", added: nil, removed: nil)])
            == PatchPreviewCheck.binaryReason)
    }

    @Test func numstatParsing() {
        let parsed = PatchFileCount.parse(numstat: "3\t1\tsrc/a.swift\n-\t-\timg.png\n0\t0\tempty.txt\n")
        #expect(parsed == [
            PatchFileCount(path: "src/a.swift", added: 3, removed: 1), PatchFileCount(path: "img.png", added: nil, removed: nil),
            PatchFileCount(path: "empty.txt", added: 0, removed: 0),
        ])
    }

    @Test func reasonsHaveNoEmDash() {
        #expect(!PatchPreviewCheck.countMismatchReason.contains("\u{2014}"))
        #expect(!PatchPreviewCheck.binaryReason.contains("\u{2014}"))
    }
}
