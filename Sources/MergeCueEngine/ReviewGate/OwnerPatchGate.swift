import Foundation
import MergeCueCore
import MergeCueStore

// Applying a patch the owner pasted (D102). It has no worktree: the stored artifact is the patch. It is checked
// against the mapped checkout like a worktree patch (safety, clean apply), previewed in full and applied only after
// approval. A patch whose text had to be masked (secret-looking values) is shown but not applied.

extension MergeCueEngine {
    func previewOwnerPatch(_ task: MCTask, artifact: Artifact) async throws -> ReviewPreview {
        let patch = artifact.content
        var canApprove = true
        var reason: String?
        var warnings: [String] = []
        let mapped = try await checkoutForOwnerPatch(task)
        if artifact.metadata["redacted"] == "true" {
            (canApprove, reason) = (false, "MergeCue masked values that look like secrets in the pasted patch, so it can't apply it as pasted. Apply it by hand.")
        }
        if let invisible = PatchPreviewCheck.invisibleCharactersWarning(patch) {
            warnings.append(invisible)
        }
        var checkoutHead: String?
        if canApprove {
            if let mapped {
                let check = try await env.workspace.checkPatch(patch, into: mapped, expectedHeadSHA: nil)
                checkoutHead = check.targetHeadSHA
                if check.targetSafety != .safe {
                    (canApprove, reason) = (false, "\(Self.blockedCheckoutPrefix) (\(mapped): \(check.targetSafety.displayName.lowercased())).")
                } else if !check.canApply {
                    (canApprove, reason) = (false, "The patch does not apply cleanly: \(check.problems.joined(separator: "; "))")
                } else if let mismatch = PatchPreviewCheck.countMismatch(patch: patch, numstat: check.numstat) {
                    (canApprove, reason) = (false, mismatch)
                }
            } else {
                (canApprove, reason) = (false, "Map \(task.origin.changeRequestRef.repoFullPath) to its folder on this Mac (Settings › Repositories) to apply the patch.")
            }
        }
        warnings.append("This patch was pasted by you from the agent's answer; MergeCue did not see it being made.")
        return try makePreview(
            task: task, action: .applyPatch,
            title: "Apply patch to \(mapped ?? task.origin.changeRequestRef.repoFullPath)",
            target: mapped ?? task.origin.changeRequestRef.repoFullPath,
            body: patch, rawContent: patch,
            headSHA: nil, threadVersion: nil, checkoutHeadSHA: checkoutHead,
            warnings: warnings, canApprove: canApprove, blockedReason: reason,
            files: UnifiedDiffIndex(patch).paths.map { InvisibleText.revealed($0) }
        )
    }

    func applyOwnerPatch(_ preview: ReviewPreview, task: MCTask, artifact: Artifact) async throws -> GateWriteResult {
        guard let mapped = try await checkoutForOwnerPatch(task) else {
            return .stale("The repository has no mapped checkout to apply the patch to.")
        }
        guard ContentDigest.sha256Hex(artifact.content) == preview.contentDigest else {
            return .stale("The pasted patch changed since the preview.")
        }
        let info = try await env.workspace.inspect(path: mapped)
        if info.gitButler.isManaged || info.safety != .safe {
            return .stale("\(Self.blockedCheckoutPrefix) (\(mapped): \(info.safety.displayName.lowercased())).")
        }
        if let expected = preview.checkoutHeadSHA, info.headSHA != expected {
            return .stale("Your checkout moved since the preview.")
        }
        let applied = try await env.workspace.applyPatch(artifact.content, into: mapped, expectedHeadSHA: preview.checkoutHeadSHA)
        guard applied.canApply else {
            return .stale("The patch no longer applies cleanly: \(applied.problems.joined(separator: "; "))")
        }
        let count = UnifiedDiffIndex(artifact.content).files.count
        return .written("Patch applied to \(mapped) (\(count) file(s)). Nothing was committed or pushed.")
    }

    /// The task's mapped checkout, else the repository's confirmed mapping.
    private func checkoutForOwnerPatch(_ task: MCTask) async throws -> String? {
        if let path = task.checkout?.mappedCheckoutPath { return path }
        let mappings = try await database.mappings(repo: task.origin.changeRequest.repo)
        return mappings.first { $0.isConfirmed && $0.confidence != .mismatch }?.checkoutPath
    }
}
