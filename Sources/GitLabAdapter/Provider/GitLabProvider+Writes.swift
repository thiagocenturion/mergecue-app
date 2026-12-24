import Foundation
import MergeCueCore
import MergeCueNetworking

/// Remote writes. Callers (Engine) gate them behind `Account.writesEnabled` + explicit approval and fetch fresh
/// state (`headInfo`, `thread`) first. GitLab needs a token with the `api` scope for all of them. Writes are never
/// retried automatically.
extension GitLabProvider {
    /// `POST /projects/:id/merge_requests/:iid/discussions/:discussion_id/notes` (`{"body": …}`). Also turns an
    /// individual comment into a thread.
    public func createReply(to thread: ThreadKey, body: String) async throws -> ReviewComment {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderError.invalidRequest("The reply is empty.")
        }
        let note = try await api.send(GLNote.self, "POST", GitLabAPI.discussion(thread) + "/notes", json: GLNoteBody(body: body))
        let rootID = GitLabLinkCache.rootNoteID(thread)
        return GitLabThreadMapping.comment(
            note,
            rootID: rootID == String(note.id) ? nil : rootID,
            webURL: mergeRequestWebURL(thread.changeRequest)
        )
    }

    /// `PUT /projects/:id/merge_requests/:iid/discussions/:discussion_id` with `{"resolved": true|false}`.
    public func resolveThread(_ thread: ThreadKey, resolved: Bool) async throws {
        _ = try await api.send("PUT", GitLabAPI.discussion(thread), json: GLResolveBody(resolved: resolved))
    }

    /// GitLab has no "submit review" object in REST; the documented path is
    /// `POST …/draft_notes/bulk_publish` with `note` + `reviewer_state: requested_changes`, which publishes a
    /// summary comment and sets the caller's reviewer state. Because bulk publish would also post every pending
    /// draft comment of the user, it is refused while drafts exist. The reviewer state is verified afterwards
    /// (the endpoint answers 204 even when the state could not be set).
    public func requestChanges(on changeRequest: ChangeRequestKey, body: String) async throws {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderError.invalidRequest("The review summary is empty.")
        }
        let mrPath = GitLabAPI.mergeRequest(changeRequest)
        let me = try await cachedUser()
        let reviewers = try await api.get([GLReviewerEntry].self, mrPath + "/reviewers")
        guard reviewers.contains(where: { $0.user.id == me.id }) else {
            throw ProviderError.invalidRequest(
                "GitLab records “changes requested” only for reviewers of the merge request. Add yourself as a reviewer in GitLab first."
            )
        }
        let drafts = try await api.getAll(GLDraftNote.self, mrPath + "/draft_notes", maxPages: 1)
        guard drafts.items.isEmpty else {
            throw ProviderError.conflict(
                "You have \(drafts.items.count) unpublished draft comment(s) on this merge request; publishing a review would post them too. Publish or discard them in GitLab first."
            )
        }
        do {
            _ = try await api.send(
                "POST", mrPath + "/draft_notes/bulk_publish",
                json: GLBulkPublishBody(note: body, reviewerState: "requested_changes")
            )
        } catch ProviderError.notFound {
            throw ProviderError.unsupported(
                .requestChanges,
                reason: "This GitLab instance has no draft_notes/bulk_publish endpoint. Request changes in GitLab."
            )
        }
        let after = try await api.get([GLReviewerEntry].self, mrPath + "/reviewers")
        guard after.first(where: { $0.user.id == me.id })?.state == "requested_changes" else {
            throw ProviderError.unsupported(
                .requestChanges,
                reason: "The summary comment was posted, but GitLab did not record the “changes requested” state (not available on this instance or tier). Request changes in GitLab."
            )
        }
    }

    /// `PUT /projects/:id/merge_requests/:iid/merge` with `{"sha": expectedHeadSHA}`. GitLab answers `409` when
    /// the head moved (→ `.conflict`), `405`/`422` when the MR cannot be merged (→ `.conflict`), and `401` when
    /// the user may not merge (→ `.forbidden`, not a credential failure).
    public func merge(_ changeRequest: ChangeRequestKey, expectedHeadSHA: String) async throws {
        let sha = expectedHeadSHA.trimmingCharacters(in: .whitespaces)
        guard !sha.isEmpty else {
            throw ProviderError.invalidRequest("A head SHA is required to merge.")
        }
        do {
            _ = try await api.send("PUT", GitLabAPI.mergeRequest(changeRequest) + "/merge", json: GLMergeBody(sha: sha))
        } catch let error as ProviderError {
            switch error {
            case .unauthorized:
                throw ProviderError.forbidden(missingScope: nil, message: "GitLab refused the merge: you are not allowed to merge this merge request.")
            case .invalidRequest(let message):
                throw ProviderError.conflict("GitLab could not merge the merge request. \(message)")
            default:
                throw error
            }
        }
    }

    /// `POST /projects/:id/merge_requests/:iid/approve` with `{"sha": expectedHeadSHA}` (D59). GitLab answers `409`
    /// when the head moved (→ `.conflict`, nothing approved) and `401` when the user may not approve, e.g. they are
    /// the author or not an eligible approver (→ `.forbidden`, not a credential failure).
    public func approve(_ changeRequest: ChangeRequestKey, expectedHeadSHA: String) async throws {
        let sha = expectedHeadSHA.trimmingCharacters(in: .whitespaces)
        guard !sha.isEmpty else {
            throw ProviderError.invalidRequest("Approving needs the head commit you reviewed.")
        }
        do {
            _ = try await api.send("POST", GitLabAPI.mergeRequest(changeRequest) + "/approve", json: GLMergeBody(sha: sha))
        } catch let error as ProviderError {
            switch error {
            case .unauthorized:
                throw ProviderError.forbidden(missingScope: nil, message: "GitLab refused the approval: you may not approve this merge request.")
            case .conflict:
                throw ProviderError.conflict("The merge request changed since you looked at it. Refresh and review the new commits.")
            default:
                throw error
            }
        }
    }
}

extension GitLabProvider {
    /// `POST /projects/:id/merge_requests/:iid/discussions` with a text `position` on the new side (D101): the
    /// merge request's current `diff_refs` (base, start, head) are read first, and a head other than
    /// `comment.headSHA` throws `conflict` without posting. An unchanged line also carries its `old_line`, as GitLab
    /// requires.
    public func createReviewComment(_ comment: NewLineComment, on changeRequest: ChangeRequestKey) async throws -> ReviewComment {
        guard !comment.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderError.invalidRequest("The comment is empty.")
        }
        let mrPath = GitLabAPI.mergeRequest(changeRequest)
        let mr = try await api.get(GLMergeRequest.self, mrPath)
        guard let refs = mr.diffRefs, let head = refs.headSha, let base = refs.baseSha, let start = refs.startSha else {
            throw ProviderError.conflict("GitLab has no diff for this merge request yet. Refresh and try again.")
        }
        guard head.caseInsensitiveCompare(comment.headSHA) == .orderedSame else {
            throw ProviderError.conflict("The merge request changed since it was reviewed. Refresh and review the new commits.")
        }
        let position = GLNewPosition(
            positionType: "text", baseSha: base, startSha: start, headSha: head,
            newPath: comment.path, oldPath: comment.oldPath ?? comment.path, newLine: comment.line, oldLine: comment.oldLine
        )
        let discussion: GLDiscussion
        do {
            discussion = try await api.send(GLDiscussion.self, "POST", mrPath + "/discussions",
                                            json: GLNewDiscussionBody(body: comment.body, position: position))
        } catch ProviderError.invalidRequest(let message) {
            throw ProviderError.conflict("GitLab refused the comment on \(comment.path):\(comment.line): \(message)")
        }
        guard let note = discussion.notes.first else {
            throw ProviderError.decoding("GitLab returned a discussion without a note.")
        }
        return GitLabThreadMapping.comment(note, rootID: nil, webURL: mergeRequestWebURL(changeRequest))
    }
}

/// `POST …/discussions` body of a new diff thread.
struct GLNewDiscussionBody: Encodable, Sendable {
    var body: String
    var position: GLNewPosition
}

/// A text position on the new side of a merge request diff (`old_line` only for unchanged lines).
struct GLNewPosition: Encodable, Sendable {
    var positionType: String
    var baseSha: String
    var startSha: String
    var headSha: String
    var newPath: String
    var oldPath: String
    var newLine: Int
    var oldLine: Int?

    enum CodingKeys: String, CodingKey {
        case positionType = "position_type"
        case baseSha = "base_sha"
        case startSha = "start_sha"
        case headSha = "head_sha"
        case newPath = "new_path"
        case oldPath = "old_path"
        case newLine = "new_line"
        case oldLine = "old_line"
    }
}
