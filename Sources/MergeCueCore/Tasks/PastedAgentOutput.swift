import Foundation

/// The findings block a Without MCP review prompt asks the agent to end with, and its parser for "Paste findings"
/// (D101): lenient about the text around the block, strict about the block's schema.
///
/// ```json
/// {"summary": "…", "findings": [{"file": "Sources/App.swift", "line": 42, "severity": "blocking", "body": "…"}]}
/// ```
public enum ReviewFindingsBlock {
    /// What a parsed block holds.
    public struct Parsed: Sendable, Hashable {
        public var summary: String?
        public var findings: [ReviewFindingInput]
    }

    public enum ParseError: Error, Sendable, Hashable, LocalizedError {
        /// No JSON object with a `findings` key was found in the text.
        case noBlock
        /// The block is not valid JSON.
        case invalidJSON
        /// The block's JSON does not follow the schema; the message says where.
        case schema(String)

        public var errorDescription: String? {
            switch self {
            case .noBlock:
                "No findings block was found. Paste the agent's whole answer: it ends with a JSON block that has a \"findings\" list."
            case .invalidJSON:
                "The findings block is not valid JSON. Ask the agent to print it again exactly as the prompt shows."
            case .schema(let message):
                "The findings block doesn't match the expected format: \(message)"
            }
        }
    }

    /// Largest pasted text read (the block itself is bounded by `ReviewFindingLimits`).
    public static let maxInputBytes = 512 * 1024

    /// The example shown to agents in Without MCP review prompts (fenced or not, both are read).
    public static let example = """
        {"summary": "One or two sentences on the overall state of the change.",
         "findings": [{"file": "path/in/the/diff.swift", "line": 42, "severity": "blocking", "body": "What is wrong and how to fix it."}]}
        """

    /// Finds the findings block in `text`: the last fenced block (``` or ~~~, any info string) holding a JSON object
    /// with a `findings` key, else the last bare `{…}` object with one. Then checks the schema strictly: only
    /// `summary` (optional string) and `findings` (array) at the top; each finding exactly `file` (string), `line`
    /// (integer), `severity` (blocking, suggestion, nit or question) and `body` (string).
    public static func parse(_ text: String) throws(ParseError) -> Parsed {
        let input = text.utf8.count > maxInputBytes ? BoundedText.truncate(text, maxBytes: maxInputBytes).text : text
        let candidates = Array(fencedBlocks(in: input).reversed()) + Array(bareObjects(in: input).reversed())
        var sawJSONLike = false
        for candidate in candidates where candidate.contains("\"findings\"") {
            sawJSONLike = true
            guard let data = candidate.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            else { continue }
            return try decode(object)
        }
        throw sawJSONLike ? .invalidJSON : .noBlock
    }

    // MARK: Schema

    private static func decode(_ object: Any) throws(ParseError) -> Parsed {
        guard let root = object as? [String: Any] else {
            throw .schema("the block must be a JSON object with \"findings\" (and optionally \"summary\").")
        }
        let unknown = Set(root.keys).subtracting(["summary", "findings"])
        if let key = unknown.sorted().first {
            throw .schema("unexpected key \"\(key)\" at the top level; only \"summary\" and \"findings\" are allowed.")
        }
        var summary: String?
        if let value = root["summary"], !(value is NSNull) {
            guard let string = value as? String else { throw .schema("\"summary\" must be a string.") }
            summary = string
        }
        guard let list = root["findings"] as? [Any] else { throw .schema("\"findings\" must be a list.") }
        var findings: [ReviewFindingInput] = []
        for (index, item) in list.enumerated() {
            let field = "findings[\(index)]"
            guard let entry = item as? [String: Any] else { throw .schema("\(field) must be an object.") }
            let keys = Set(entry.keys)
            let expected: Set<String> = ["file", "line", "severity", "body"]
            if let extra = keys.subtracting(expected).sorted().first {
                throw .schema("\(field) has an unexpected key \"\(extra)\" (allowed: file, line, severity, body).")
            }
            if let missing = expected.subtracting(keys).sorted().first {
                throw .schema("\(field) is missing \"\(missing)\".")
            }
            guard let file = entry["file"] as? String else { throw .schema("\(field).file must be a string.") }
            guard let line = integer(entry["line"]) else { throw .schema("\(field).line must be a whole number.") }
            guard let rawSeverity = entry["severity"] as? String, let severity = FindingSeverity(rawValue: rawSeverity) else {
                throw .schema("\(field).severity must be one of blocking, suggestion, nit or question.")
            }
            guard let body = entry["body"] as? String else { throw .schema("\(field).body must be a string.") }
            findings.append(ReviewFindingInput(file: file, line: line, severity: severity, body: body))
        }
        return Parsed(summary: summary, findings: findings)
    }

    /// A JSON integer (not a boolean, not a fraction, not a string).
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        guard !CFNumberIsFloatType(number as CFNumber) else {
            let double = number.doubleValue
            return double.rounded() == double ? Int(exactly: double) : nil
        }
        return number.intValue
    }

    // MARK: Finding the block

    /// Contents of fenced code blocks (``` or ~~~ fences of 3+ characters, any info string).
    static func fencedBlocks(in text: String) -> [String] {
        var blocks: [String] = []
        var fence: String?
        var lines: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if trimmed.hasPrefix(open), trimmed.allSatisfy({ $0 == open.first }) {
                    blocks.append(lines.joined(separator: "\n"))
                    fence = nil
                    lines = []
                } else {
                    lines.append(line)
                }
            } else if let marker = trimmed.first, marker == "`" || marker == "~" {
                let run = trimmed.prefix { $0 == marker }
                if run.count >= 3 {
                    fence = String(run)
                    lines = []
                }
            }
        }
        return blocks
    }

    /// Balanced `{…}` spans outside strings, scanning the whole text (bounded by `maxInputBytes`).
    static func bareObjects(in text: String) -> [String] {
        var objects: [String] = []
        var depth = 0
        var start: String.Index?
        var inString = false
        var escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if inString {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
            } else if character == "\"" {
                if depth > 0 { inString = true }
            } else if character == "{" {
                if depth == 0 { start = index }
                depth += 1
            } else if character == "}", depth > 0 {
                depth -= 1
                if depth == 0, let open = start {
                    objects.append(String(text[open...index]))
                    start = nil
                }
            }
            index = text.index(after: index)
        }
        return objects
    }
}

/// The agent's answer the owner pastes for a task handed over Without MCP (D102): the reply to the reviewer and,
/// optionally, a patch. Lenient: a `Reply:` line marks where the reply starts; a fenced `diff`/`patch` block (or a
/// bare unified diff) is taken as the patch.
public struct PastedAgentAnswer: Sendable, Hashable {
    public var reply: String
    public var patch: String?
    /// For a task covering several review comments (D128): one `Reply N:` section per numbered item.
    public var replies: [NumberedReply]

    /// "Reply 3 (needs you): …": the prompt's item number, what the agent says it did, and the text.
    public struct NumberedReply: Sendable, Hashable {
        public var number: Int
        public var outcome: ThreadReplyOutcome
        public var text: String

        public init(number: Int, outcome: ThreadReplyOutcome = .addressed, text: String) {
            self.number = number
            self.outcome = outcome
            self.text = text
        }
    }

    public init(reply: String, patch: String?, replies: [NumberedReply] = []) {
        self.reply = reply
        self.patch = patch
        self.replies = replies
    }

    /// The line Without MCP prompts ask the agent to start its reply with.
    public static let replyMarker = "Reply:"

    public static func split(_ text: String) -> PastedAgentAnswer {
        var patch: String?
        var remaining: [Substring] = []
        var fence: String?
        var fenced: [Substring] = []
        var fenceIsDiff = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if trimmed.hasPrefix(open), trimmed.allSatisfy({ $0 == open.first }) {
                    let body = fenced.joined(separator: "\n")
                    if patch == nil, fenceIsDiff || looksLikeDiff(body) {
                        patch = body
                    } else {
                        remaining.append(contentsOf: [Substring(open)] + fenced + [Substring(open)])
                    }
                    fence = nil
                    fenced = []
                } else {
                    fenced.append(line)
                }
                continue
            }
            if let marker = trimmed.first, marker == "`" || marker == "~" {
                let run = trimmed.prefix { $0 == marker }
                if run.count >= 3 {
                    fence = String(run)
                    let info = trimmed.dropFirst(run.count).trimmingCharacters(in: .whitespaces).lowercased()
                    fenceIsDiff = info.hasPrefix("diff") || info.hasPrefix("patch")
                    continue
                }
            }
            remaining.append(line)
        }
        if let open = fence { remaining.append(contentsOf: [Substring(open)] + fenced) }
        var replyText = remaining.joined(separator: "\n")
        // A bare unified diff after the reply (no fence): from its first `diff --git` / `--- a/` header on.
        if patch == nil, let range = bareDiffStart(in: replyText) {
            patch = String(replyText[range.lowerBound...])
            replyText = String(replyText[..<range.lowerBound])
        }
        let numbered = numberedReplies(in: replyText)
        if let marker = replyText.range(of: "(?m)^\\s*\\**Reply:\\**", options: [.regularExpression, .caseInsensitive]) {
            replyText = String(replyText[marker.upperBound...])
        }
        let trimmedPatch = patch?.trimmingCharacters(in: .newlines)
        return PastedAgentAnswer(
            reply: replyText.trimmingCharacters(in: .whitespacesAndNewlines),
            patch: (trimmedPatch?.isEmpty ?? true) ? nil : trimmedPatch.map { $0 + "\n" },
            replies: numbered
        )
    }

    /// Every `Reply N:` section, in number order. Lenient about markdown around the marker (`**Reply 2:**`,
    /// `### Reply 2 (declined):`, `- Reply 2:`); a repeated number keeps its last non-empty text.
    static func numberedReplies(in text: String) -> [NumberedReply] {
        guard let marker = try? NSRegularExpression(
            pattern: #"^[ \t>#*_\-]*Reply[ \t]+#?(\d{1,3})[ \t*_]*(?:\(([^)\n]{0,40})\))?[ \t*_]*:[*_]*"#,
            options: [.anchorsMatchLines, .caseInsensitive]
        ) else { return [] }
        let source = text as NSString
        let matches = marker.matches(in: text, range: NSRange(location: 0, length: source.length))
        var byNumber: [Int: NumberedReply] = [:]
        for (index, match) in matches.enumerated() {
            guard let number = Int(source.substring(with: match.range(at: 1))), number > 0 else { continue }
            let start = match.range.location + match.range.length
            let end = index + 1 < matches.count ? matches[index + 1].range.location : source.length
            let body = source.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
            let note = match.range(at: 2).location == NSNotFound ? "" : source.substring(with: match.range(at: 2)).lowercased()
            let outcome: ThreadReplyOutcome = note.contains("need") ? .needsHuman : note.contains("declin") ? .declined : .addressed
            guard !body.isEmpty || byNumber[number] == nil else { continue }
            byNumber[number] = NumberedReply(number: number, outcome: outcome, text: body)
        }
        return byNumber.values.sorted { $0.number < $1.number }
    }

    /// Whether `text` reads as a unified diff (a file header and a hunk).
    public static func looksLikeDiff(_ text: String) -> Bool {
        let hasHeader = text.contains("diff --git ") || (text.contains("--- ") && text.contains("+++ "))
        return hasHeader && text.contains("@@ ")
    }

    private static func bareDiffStart(in text: String) -> Range<String.Index>? {
        guard looksLikeDiff(text) else { return nil }
        return text.range(of: "(?m)^diff --git ", options: .regularExpression)
            ?? text.range(of: "(?m)^--- (a/|/dev/null)", options: .regularExpression)
    }
}
