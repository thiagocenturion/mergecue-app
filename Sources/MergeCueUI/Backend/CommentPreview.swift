import Foundation
import MergeCueCore

/// What an Inbox card about a conversation shows of its newest comment (D65): who said it and a short excerpt.
public nonisolated struct CommentPreview: Sendable, Hashable {
    /// Remote id of the comment, the one opening the card scrolls to.
    public var commentID: String
    public var author: Person
    /// Plain, single-paragraph, redacted text (see `CommentExcerpt.flatten`).
    public var excerpt: String
}

/// Turns an untrusted comment body into a short plain-text excerpt for a card (D65). The body is only ever read as
/// data: control characters stripped, secrets redacted, Markdown and HTML flattened to their visible words,
/// whitespace collapsed to single spaces, then shortened to `limit` characters at a word boundary.
public nonisolated enum CommentExcerpt {
    /// Characters kept: about two lines of a wide card. The view still clamps to two lines.
    public static let defaultLimit = 180
    /// Bodies longer than this are cut before flattening (after redaction), so a pasted log stays cheap.
    static let inputCap = 4_000

    public static func flatten(_ body: String, limit: Int = defaultLimit) -> String {
        var text = UIFormat.untrustedDisplay(body)
        if text.count > inputCap { text = String(text.prefix(inputCap)) }
        text = replacing(htmlComment, in: text, with: " ")

        var prose: [String] = []
        var quotes: [String] = []
        var code: [String] = []
        var fence: String?
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if line.hasPrefix(open) { fence = nil } else { code.append(line) }
                continue
            }
            if let marker = MarkdownParser.fenceMarker(line) {
                fence = marker
                continue
            }
            if line.isEmpty || MarkdownParser.isRule(line) { continue }
            if line.hasPrefix(">") {
                quotes.append(String(line.drop { $0 == ">" || $0 == " " }))
                continue
            }
            prose.append(stripBlockMarkers(line))
        }
        // A reply that only quotes, or a bare code suggestion, still says something.
        let source = !prose.isEmpty ? prose : !quotes.isEmpty ? quotes.map(stripBlockMarkers) : code
        return truncate(collapse(inline(source.joined(separator: " "))), limit: limit)
    }

    // MARK: Steps

    /// Drops heading, list and task markers at the start of a line.
    static func stripBlockMarkers(_ line: String) -> String {
        var rest = Substring(line)
        if rest.hasPrefix("#") {
            let hashes = rest.prefix { $0 == "#" }
            if hashes.count <= 6, rest.dropFirst(hashes.count).first == " " { rest = rest.dropFirst(hashes.count + 1) }
        }
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " {
            rest = rest.dropFirst(2)
        } else {
            let digits = rest.prefix(while: \.isNumber)
            if !digits.isEmpty, digits.count <= 3, let dot = rest.dropFirst(digits.count).first, dot == "." || dot == ")",
               rest.dropFirst(digits.count + 1).first == " " {
                rest = rest.dropFirst(digits.count + 2)
            }
        }
        for box in ["[ ] ", "[x] ", "[X] "] where rest.hasPrefix(box) { rest = rest.dropFirst(box.count) }
        return String(rest)
    }

    /// Inline Markdown and HTML to the words a reader sees.
    static func inline(_ text: String) -> String {
        var text = replacing(image, in: text, with: "$1")
        text = replacing(link, in: text, with: "$1")
        text = replacing(htmlTag, in: text, with: " ")
        for marker in ["**", "__", "~~", "`"] { text = text.replacingOccurrences(of: marker, with: "") }
        text = replacing(emphasis, in: text, with: "$1")
        for (entity, character) in entities { text = text.replacingOccurrences(of: entity, with: character) }
        return text
    }

    static func collapse(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Shortens to `limit` characters, at the last space when one is close, and adds an ellipsis.
    static func truncate(_ text: String, limit: Int) -> String {
        guard text.count > limit, limit > 1 else { return text }
        var cut = text.prefix(limit - 1)
        if let space = cut.lastIndex(of: " "), cut.distance(from: space, to: cut.endIndex) <= 24 {
            cut = cut[..<space]
        }
        let trimmed = cut.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters.subtracting(["?", "!", ")"])))
        return trimmed + "…"
    }

    // MARK: Patterns

    private static let htmlComment = regex(#"<!--[\s\S]*?(-->|$)"#)
    private static let image = regex(#"!\[([^\]]*)\]\([^)\s]*(?:\s+"[^"]*")?\)"#)
    private static let link = regex(#"\[([^\]]+)\]\([^)\s]*(?:\s+"[^"]*")?\)"#)
    /// Only real HTML tags, so generics such as `Array<Int>` survive.
    private static let htmlTag = regex(
        #"</?(?:a|abbr|b|blockquote|br|code|del|details|div|em|h[1-6]|hr|i|img|ins|kbd|li|ol|p|picture|pre|s|source|span|strike|strong|sub|summary|sup|table|tbody|td|th|thead|tr|u|ul)\b[^<>]*>"#,
        options: [.caseInsensitive]
    )
    /// `*word*` / `_word_` emphasis, but not `snake_case` or `2 * 3 * 4`.
    private static let emphasis = regex(#"(?<![\w*_])[*_](?=\S)([^*_\n]*?\S)[*_](?![\w*_])"#)

    private static let entities: [(String, String)] = [
        ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&amp;", "&"),
    ]

    private static func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: options)
    }

    private static func replacing(_ regex: NSRegularExpression?, in text: String, with template: String) -> String {
        guard let regex else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}

/// Excerpts by comment id, so a list of hundreds of cards flattens each body once (D65). An entry is reused only
/// while the body is unchanged (edited comments and colliding ids across providers recompute).
@MainActor
final class CommentExcerptCache {
    static let shared = CommentExcerptCache()
    static let capacity = 4_096

    private var entries: [String: (body: String, excerpt: String)] = [:]

    func excerpt(for comment: ReviewComment) -> String {
        if let entry = entries[comment.id], entry.body == comment.body { return entry.excerpt }
        let excerpt = CommentExcerpt.flatten(comment.body)
        if entries.count >= Self.capacity { entries.removeAll(keepingCapacity: true) }
        entries[comment.id] = (comment.body, excerpt)
        return excerpt
    }
}

extension AppModel {
    /// The newest comment of the card's conversation, its author and excerpt; nil for items without a thread or
    /// whose newest comment has no visible text. Reads the conversation from the list index (D63) unless given.
    public func commentPreview(for item: AttentionItem, thread: ReviewThread? = nil) -> CommentPreview? {
        guard item.thread != nil, let comment = (thread ?? conversationIndex.thread(for: item))?.latestComment else { return nil }
        let excerpt = CommentExcerptCache.shared.excerpt(for: comment)
        guard !excerpt.isEmpty else { return nil }
        return CommentPreview(commentID: comment.id, author: comment.author, excerpt: excerpt)
    }
}

extension Presentation {
    /// The line under a comment card's headline when the card shows an excerpt (D65): where the conversation is
    /// (file and line), else the PR/MR title outside a group (a group header already shows it), else nothing.
    static func commentContext(_ item: AttentionItem, snapshot: ChangeRequestSnapshot?, inGroup: Bool) -> String? {
        if let anchor = item.thread.flatMap({ snapshot?.thread($0) })?.anchor { return location(anchor) }
        return inGroup ? nil : snapshot?.summary.title ?? item.title
    }
}
