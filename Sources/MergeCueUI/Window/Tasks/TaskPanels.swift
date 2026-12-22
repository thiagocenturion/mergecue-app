import MergeCueCore
import SwiftUI

/// Every file a patch writes, read from the raw patch rather than the masked preview below it (H1), so a file
/// the patch applies can never be missing from what the owner approves.
private struct PatchFileList: View {
    let files: [String]

    var body: some View {
        if !files.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(files.count == 1 ? "Writes 1 file" : "Writes \(files.count) files")
                    .scaledFont(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(files.enumerated()), id: \.offset) { _, path in
                            Text(path)
                                .scaledFont(Theme.monoSmall)
                                .foregroundStyle(Theme.textPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: min(CGFloat(files.count) * 18 + 2, 110))
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Shows exactly what an approval will do, with warnings and the reason it cannot be approved (if any).
struct ApprovalSheet: View {
    let model: AppModel
    let preview: ActionPreview
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol)
                    .scaledFont(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(SmoothRect().fill(Theme.brandGradientDiagonal))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(preview.title)
                        .scaledFont(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(preview.target)
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .textSelection(.enabled)
                    if let claimant = preview.claimant {
                        Text("Produced by \(claimant)")
                            .scaledFont(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .help("The agent that claimed this task, as it identified itself. Check it is the agent you handed the task to.")
                    }
                }
            }
            if preview.action == .applyPatch {
                PatchFileList(files: preview.files)
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(DiffParser.parse(preview.body)) { DiffFileCard(file: $0) }
                    }
                }
                // The diff cards touch the scroll view's edges: room for their shadows (the sheet's padding takes
                // the sides), and a fade where more of the diff is out of sight.
                .contentMargins(.bottom, 12, for: .scrollContent)
                .scrollEdgeFade()
                .shadowRoom()
                .frame(maxHeight: 340)
            } else {
                Text(preview.body)
                    .scaledFont(Theme.body)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(Theme.cardPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardBackground(Theme.surfaceSunken, radius: 10)
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(preview.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "info.circle")
                        .scaledFont(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            if let reason = preview.blockedReason {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Theme.critical)
                    Text(reason)
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if reason.contains("Settings") {
                        Button("Open Settings") {
                            dismiss()
                            model.pendingPreview = nil
                            model.showSettings(.accounts)
                        }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                    }
                }
                .padding(Theme.cardPadding)
                .glassCard(tint: Theme.critical)
            }
            if preview.canApprove {
                Text(preview.action == .applyPatch
                    ? "MergeCue re-checks the head and your checkout right before applying."
                    : "MergeCue re-checks the thread and head right before posting.")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 10) {
                Text("Fingerprint \(String(preview.fingerprint.prefix(12)))…")
                    .scaledFont(Theme.monoSmall)
                    .foregroundStyle(Theme.textTertiary)
                    .help("Your approval applies to exactly this content.")
                Spacer()
                Button("Decline") {
                    Task { await model.send(.declinePreview(preview)) }
                }
                .buttonStyle(SecondaryButtonStyle())
                Button("Cancel", role: .cancel) {
                    model.pendingPreview = nil
                    dismiss()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                if !preview.canApprove, let fallback = model.browserFallback(for: preview) {
                    // The app may not write here (D59): same place, done on the provider page instead.
                    Button {
                        model.performInBrowser(fallback)
                        model.pendingPreview = nil
                        dismiss()
                    } label: {
                        OutsideLinkLabel(title: fallback.title)
                    }
                    .buttonStyle(GradientButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .help(fallback.textToCopy == nil ? "Opens the page in your browser" : "Copies the text, then opens the page in your browser to paste it")
                } else {
                    Button(ApprovalCopy.approveTitle(preview)) {
                        Task { await model.send(.approvePreview(preview)) }
                    }
                    .buttonStyle(GradientButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!preview.canApprove)
                    .help(ApprovalCopy.approveHelp(preview))
                    .accessibilityLabel("Approve: \(ApprovalCopy.approveTitle(preview))")
                }
            }
        }
        .padding(24)
        .frame(width: 680)
        .background(Theme.panel)
    }

    private var symbol: String {
        switch preview.action {
        case .applyPatch: "square.and.arrow.down"
        case .postReply: "arrowshape.turn.up.left"
        case .postReviewComment: "text.bubble"
        case .resolveThread: "checkmark.bubble"
        case .requestChanges: "exclamationmark.bubble"
        case .commitAndPush: "arrow.up.circle"
        case .merge: "arrow.triangle.merge"
        }
    }
}

/// The approving button reads as the action it approves ("Post Comment", "Post 4 Comments"), not
/// "Approve Post comment". The sheet, the fingerprint line and the help tag make clear that clicking it is the
/// approval. Pure, so tests read it.
enum ApprovalCopy {
    static func approveTitle(_ preview: ActionPreview) -> String {
        approveTitle(preview.action, count: preview.findingIDs.count)
    }

    /// `count`: how many review comments a `postReviewComment` posts (0 or 1 reads as one).
    static func approveTitle(_ action: RemoteActionKind, count: Int = 1) -> String {
        switch action {
        case .applyPatch: "Apply Patch"
        case .postReply: "Post Reply"
        case .postReviewComment: count > 1 ? "Post \(count) Comments" : "Post Comment"
        case .resolveThread: "Resolve Thread"
        case .requestChanges: "Request Changes"
        case .commitAndPush: "Commit and Push"
        case .merge: "Merge"
        }
    }

    static func approveHelp(_ preview: ActionPreview) -> String {
        switch preview.action {
        case .applyPatch: "Approves and applies exactly this patch to your local checkout"
        default: "Approves and does exactly this, after MergeCue re-checks the remote state"
        }
    }

    /// The reply batch sheet (D99): "Post 1 Reply", "Post 4 Replies".
    static func postReplies(_ count: Int) -> String {
        count == 1 ? "Post 1 Reply" : "Post \(count) Replies"
    }
}
