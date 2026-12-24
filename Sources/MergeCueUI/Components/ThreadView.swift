import AppKit
import MergeCueCore
import SwiftUI

/// A review thread (D76): the code it points at first, then the first comment as the thread's parent, then every
/// reply in time order (the newest last), indented on a thread line under the parent.
struct ThreadView: View {
    var thread: ReviewThread
    var providerKind: ProviderKind
    /// Comments at or after this date (not by the current user) are marked "New".
    var unreadSince: Date?
    var currentUserID: String?
    var now: Date
    /// Reviewer / author roles for the chips.
    var reviewers: Set<String> = []
    var authorID: String?
    var checkoutPath: String?
    var onOpen: ((URL) -> Void)?
    var showsHeader = true
    /// Code rows above the first comment; nil = only what the anchor's own hunk carries (`CodeContext`).
    var codeLines: [DiffLine]?
    /// The change request diff that provides `codeLines` is being read.
    var isLoadingCode = false
    /// The anchor briefly highlighted after a focus request (D51/D65): one comment (`commentAnchor(_:)`) or the
    /// whole conversation (`ChangeRequestPanel.anchor(thread.key)`), whose comments are then all outlined.
    var highlightedAnchor: String?
    /// Actions under the thread (your own pull request's "Address with AI" / "Write tests with AI", D76).
    var footer: AnyView?

    /// Scroll anchor of one comment, so opening an Inbox card lands on the comment it shows (D65).
    static func commentAnchor(_ commentID: String) -> String { "comment|\(commentID)" }

    /// Oldest first, so the newest reply is the last one; ties keep the provider's order.
    static func ordered(_ comments: [ReviewComment]) -> [ReviewComment] {
        comments.enumerated()
            .sorted { ($0.element.createdAt, $0.offset) < ($1.element.createdAt, $1.offset) }
            .map(\.element)
    }

    var body: some View {
        let comments = Self.ordered(thread.comments)
        VStack(alignment: .leading, spacing: 12) {
            if showsHeader { header }
            if let anchor = thread.anchor {
                CodeContextCard(anchor: anchor, lines: codeLines ?? CodeContext.lines(for: anchor, diffFiles: nil),
                                isLoading: isLoadingCode, checkoutPath: checkoutPath, onOpen: onOpen)
            }
            if let first = comments.first {
                card(first, isReply: false)
            }
            let replies = Array(comments.dropFirst())
            if !replies.isEmpty {
                HStack(alignment: .top, spacing: 14) {
                    // The thread line the replies hang from.
                    Capsule()
                        .fill(Theme.borderStrong)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 6)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(replies.count == 1 ? "1 reply" : "\(replies.count) replies")
                            .scaledFont(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Theme.textTertiary)
                            .padding(.leading, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(replies, id: \.id) { reply in
                            card(reply, isReply: true)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 26)
            }
            if let footer {
                footer
                    .padding(.leading, replies.isEmpty ? 0 : 42)
            }
        }
    }

    private func card(_ comment: ReviewComment, isReply: Bool) -> some View {
        CommentCard(comment: comment, role: role(of: comment), isNew: isNew(comment), now: now,
                    providerKind: providerKind, onOpen: onOpen, isHighlighted: isHighlighted(comment), isReply: isReply)
            .scrollAnchor(Self.commentAnchor(comment.id))
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let anchor = thread.anchor {
                Image(systemName: "doc.text")
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(anchor.path + (anchor.line.map { ":\($0)" } ?? ""))
                    .scaledFont(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .textSelection(.enabled)
                if anchor.isOutdated {
                    Chip(text: "Outdated", symbol: "clock.arrow.circlepath", tone: .attention)
                        .help("The code changed after this comment (force-push or new commits). The hunk shows the original position.")
                }
            } else {
                Label(thread.key.kind == .reviewSummary ? "Review summary" : "Conversation", systemImage: "bubble.left.and.bubble.right")
                    .scaledFont(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            if let resolved = thread.isResolved {
                Chip(text: resolved ? "Resolved" : "Unresolved", symbol: resolved ? "checkmark.circle" : "circle.dashed",
                     tone: resolved ? .success : .neutral)
            }
        }
    }

    private func isHighlighted(_ comment: ReviewComment) -> Bool {
        guard let highlightedAnchor else { return false }
        return highlightedAnchor == Self.commentAnchor(comment.id) || highlightedAnchor == ChangeRequestPanel.anchor(thread.key)
    }

    private func role(of comment: ReviewComment) -> String? {
        if comment.author.remoteID == authorID { return "Author" }
        if reviewers.contains(comment.author.remoteID) { return "Reviewer" }
        return nil
    }

    private func isNew(_ comment: ReviewComment) -> Bool {
        guard let unreadSince else { return false }
        return comment.createdAt >= unreadSince && comment.author.remoteID != currentUserID
    }
}

/// One comment: initial avatar, name, relative time, role chip, ••• menu and the (untrusted) body.
struct CommentCard: View {
    /// Space between the card and its "New" rail, as between Inbox rows and their group rail.
    static let railGap: CGFloat = 8

    var comment: ReviewComment
    var role: String?
    var isNew = false
    var now: Date
    var providerKind: ProviderKind
    var onOpen: ((URL) -> Void)?
    /// Briefly outlined after a focus request lands on it (D65).
    var isHighlighted = false
    /// A reply under the thread's first comment: a smaller avatar and tighter padding (D76).
    var isReply = false

    @ViewBuilder
    private func badges(showsRole: Bool, labelsNew: Bool) -> some View {
        HStack(spacing: 12) {
            if isNew {
                if labelsNew {
                    Chip(text: "New", symbol: "circle.fill", tone: .progress)
                        .fixedSize()
                        .accessibilityLabel("Unread")
                } else {
                    Circle().fill(Theme.textColor(.progress)).frame(width: 7, height: 7)
                        .help("New")
                        .accessibilityLabel("Unread")
                }
            }
            if showsRole, let role {
                Text(role)
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Theme.surfaceRaised))
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PersonAvatar(person: comment.author, size: isReply ? 26 : 34)
                Text(comment.author.displayName.flatMap(Presentation.firstName) ?? comment.author.username)
                    .scaledFont(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .help("@\(comment.author.username)" + (role.map { " · \($0)" } ?? ""))
                Text(UIFormat.relative(from: comment.createdAt, now: now))
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .help(UIFormat.dateTime(comment.createdAt))
                if comment.author.isBot { Chip(text: "Bot").fixedSize() }
                switch comment.kind {
                case .question: Chip(text: "Question", symbol: "questionmark", tone: .progress).fixedSize()
                case .suggestion: Chip(text: "Suggestion", symbol: "chevron.left.forwardslash.chevron.right", tone: .progress).fixedSize()
                case .comment, .system: EmptyView()
                }
                Spacer(minLength: 6)
                // Chips never truncate ("N…"): when the row is tight the role goes first (it stays in the name's
                // tooltip), then "New" shrinks to its dot.
                ViewThatFits(in: .horizontal) {
                    badges(showsRole: true, labelsNew: true)
                    badges(showsRole: false, labelsNew: true)
                    badges(showsRole: false, labelsNew: false)
                }
                // Quick actions next to the menu (D48): open the comment, copy its text.
                if let url = comment.webURL, let onOpen {
                    Button { onOpen(url) } label: { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(IconButtonStyle(size: 24, filled: false))
                        .help("Open in \(providerKind.displayName)")
                        .accessibilityLabel("Open comment in \(providerKind.displayName)")
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(SecretRedactor.redact(comment.body), forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(IconButtonStyle(size: 24, filled: false))
                    .help("Copy text")
                    .accessibilityLabel("Copy comment text")
                Menu {
                    Button("Copy Text") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(SecretRedactor.redact(comment.body), forType: .string)
                    }
                    if let url = comment.webURL, let onOpen {
                        Button { onOpen(url) } label: { Label("Open in \(providerKind.displayName)", systemImage: OutsideLinkGlyph.symbol) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .scaledFont(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 26, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Comment actions")
            }
            CommentBody(text: comment.body, onOpen: onOpen)
                .padding(.leading, isReply ? 38 : 46)
        }
        .padding(isReply ? 16 : Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .overlay {
            // A light accent outline on the card's own border, not a ring around it (D65).
            SmoothRect(radius: Theme.radius)
                .strokeBorder(Theme.accent.opacity(0.55), lineWidth: 1.5)
                .opacity(isHighlighted ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .leading) {
            // New comments carry the Inbox's thin rail, just outside the card's leading edge (D65). The detail's
            // 16 pt content padding leaves it room, so the scroll view never cuts it.
            if isNew {
                Capsule()
                    .fill(Theme.accent.opacity(0.45))
                    .frame(width: 2)
                    .padding(.vertical, 12)
                    .offset(x: -Self.railGap - 2)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The code a comment points at: file name, line (range), "Open in editor", numbered lines with − / + rows and the
/// commented lines highlighted.
struct CodeContextCard: View {
    var anchor: DiffAnchor
    /// Rows to show (`CodeContext`); empty shows why there is no code.
    var lines: [DiffLine]
    var isLoading = false
    var checkoutPath: String?
    var onOpen: ((URL) -> Void)?
    @Environment(\.isInsideCard) private var isInsideCard
    @State private var viewportWidth: CGFloat = 0

    private func titleRow(compact: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc")
                .scaledFont(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            Text(anchor.path.split(separator: "/").last.map(String.init) ?? anchor.path)
                .scaledFont(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(anchor.path)
            if anchor.isOutdated {
                Chip(text: "Outdated", symbol: "clock.arrow.circlepath", tone: .attention)
            }
            Spacer(minLength: 8)
            if let line = anchor.line {
                Text(lineLabel(line))
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            Button {
                if let url = editorURL { onOpen?(url) }
            } label: {
                HStack(spacing: 6) {
                    if !compact { Text("Open in editor") }
                    Image(systemName: "arrow.up.right.square").scaledFont(.system(size: 11))
                }
            }
            .fixedSize()
            .accessibilityLabel("Open in editor")
            .buttonStyle(SecondaryButtonStyle(size: .small))
            .disabled(editorURL == nil)
            .help(editorURL == nil ? "Map a local checkout to open this file" : "Open \(anchor.path) from your mapped checkout")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A narrow detail keeps the file name and shrinks "Open in editor" to its icon.
            ViewThatFits(in: .horizontal) {
                titleRow(compact: false)
                titleRow(compact: true)
            }
            .padding(.horizontal, isInsideCard ? 0 : 14)
            .padding(.vertical, 10)
            ThemeDivider()
            if lines.isEmpty, isLoading {
                // Shimmering code lines while the diff loads.
                VStack(alignment: .leading, spacing: 9) {
                    ForEach([0.72, 0.55, 0.86, 0.4], id: \.self) { fraction in
                        GeometryReader { proxy in
                            Capsule().fill(Theme.surfaceRaised).frame(width: proxy.size.width * fraction, height: 9)
                        }
                        .frame(height: 9)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .shimmering()
                .accessibilityLabel("Loading code")
            } else if lines.isEmpty {
                HStack(spacing: 8) {
                    Text(emptyMessage)
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            } else {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(lines) { line in
                            CodeLineRow(line: line, isAnchor: CodeContext.isAnchored(line, anchor: anchor))
                        }
                    }
                    .padding(.vertical, 8)
                    // Short lines still colour the whole row.
                    .frame(minWidth: viewportWidth, alignment: .leading)
                }
                .scrollIndicators(.never)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
            }
        }
        // Clip the code rows, then add the card: clipping after it would cut its border.
        .cardClip()
        .cardBackground()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Code context, \(anchor.path)\(anchor.line.map { " line \($0)" } ?? "")")
    }

    private var editorURL: URL? {
        guard let checkoutPath else { return nil }
        let expanded = (checkoutPath as NSString).expandingTildeInPath
        return URL(filePath: expanded).appending(path: anchor.path)
    }

    private func lineLabel(_ line: Int) -> String {
        if let start = anchor.startLine, start < line { return "Lines \(start)–\(line)" }
        return "Line \(line)"
    }

    private var emptyMessage: String {
        if isLoading { return "Loading code…" }
        if anchor.line == nil { return "This comment is on the whole file." }
        if anchor.isOutdated { return "The code changed after this comment. Open it in the provider to see the original lines." }
        return "The code for this comment isn't in the loaded diff."
    }
}

/// A numbered code row with − / + markers and red / green backgrounds.
struct CodeLineRow: View {
    var line: DiffLine
    var isAnchor = false
    var numberWidth: CGFloat = 46

    var body: some View {
        HStack(spacing: 0) {
            Text((line.kind == .removed ? line.oldNumber : line.newNumber).map(String.init) ?? "")
                .scaledFont(.system(size: 11.5, weight: isAnchor ? .semibold : .regular, design: .monospaced))
                .foregroundStyle(isAnchor ? Theme.textPrimary : Theme.textTertiary)
                .frame(width: numberWidth, alignment: .trailing)
                .padding(.trailing, 14)
            Text(marker)
                .scaledFont(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(markerColor)
                .frame(width: 18, alignment: .leading)
            Text(line.text.isEmpty ? " " : line.text)
                .scaledFont(.system(size: 12, design: .monospaced))
                .foregroundStyle(textColor)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
            Spacer(minLength: 16)
        }
        .frame(minHeight: 22)
        .background(background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "-"
        default: ""
        }
    }

    private var markerColor: Color {
        switch line.kind {
        case .added: Theme.diffAddedText
        case .removed: Theme.diffRemovedText
        default: Theme.textTertiary
        }
    }

    private var textColor: Color {
        switch line.kind {
        case .added, .removed: Theme.textPrimary
        case .hunk, .meta: Theme.textSecondary
        case .context: Theme.textPrimary.opacity(0.82)
        }
    }

    private var background: Color {
        switch line.kind {
        case .added: Theme.diffAddedBackground
        case .removed: Theme.diffRemovedBackground
        default: .clear
        }
    }

    private var accessibilityText: String {
        switch line.kind {
        case .added: "Added line \(line.newNumber ?? 0): \(line.text)"
        case .removed: "Removed line \(line.oldNumber ?? 0): \(line.text)"
        case .hunk: "Hunk \(line.text)"
        default: "Line \(line.newNumber ?? 0): \(line.text)"
        }
    }
}

/// Quoted untrusted text (exact initial comment, CI excerpt) with its provenance.
struct UntrustedQuote: View {
    var quote: UntrustedText
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "quote.opening")
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(provenance)
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("Untrusted, shown as data")
                    .scaledFont(.system(size: 10.5))
                    .foregroundStyle(Theme.textTertiary)
            }
            if quote.source == UntrustedText.Source.ciLog {
                Text(quote.text)
                    .scaledFont(Theme.monoSmall)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(12)
                    .textSelection(.enabled)
            } else {
                CommentBody(text: quote.text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .well()
    }

    private var provenance: String {
        let source = switch quote.source {
        case UntrustedText.Source.reviewComment: "Review comment"
        case UntrustedText.Source.ciLog: "CI log excerpt"
        case UntrustedText.Source.prDescription: "Description"
        case UntrustedText.Source.reviewSummary: "Review"
        default: quote.source
        }
        var parts = [source]
        if let author = quote.author { parts.append("by @\(author)") }
        if let date = quote.createdAt { parts.append(UIFormat.relative(from: date, now: now)) }
        return parts.joined(separator: " · ")
    }
}
