import Foundation

/// The YAML frontmatter of a `SKILL.md` (D106): the block between a first line `---` and the next `---`. Only the
/// small subset skills use is read: top-level `key: value` scalars (plain, quoted, folded `>` or literal `|`
/// blocks) and lists (`[a, b]` or `- item` lines). Anything else is ignored, never an error: a malformed file still
/// lists, named after its folder.
public enum SkillFrontmatter {
    public enum Value: Sendable, Hashable {
        case string(String)
        case list([String])

        /// The scalar, or the list joined by spaces.
        public var text: String {
            switch self {
            case .string(let value): value
            case .list(let values): values.joined(separator: " ")
            }
        }

        /// The list, or a scalar split on spaces and commas.
        public var items: [String] {
            switch self {
            case .list(let values): values
            case .string(let value): value.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
            }
        }
    }

    public struct Parsed: Sendable, Hashable {
        public var fields: [String: Value]
        /// The text after the frontmatter (the whole text when there is none).
        public var body: String
        /// A `---` first line without a closing `---`.
        public var isMalformed: Bool
    }

    public static func parse(_ text: String) -> Parsed {
        var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasPrefix("\u{FEFF}") { normalized.removeFirst() }
        let lines = normalized.components(separatedBy: "\n")
        guard lines.first.map({ $0.trimmingCharacters(in: .whitespaces) }) == "---" else {
            return Parsed(fields: [:], body: normalized, isMalformed: false)
        }
        guard let close = lines.indices.dropFirst().first(where: {
            let line = lines[$0].trimmingCharacters(in: .whitespaces)
            return line == "---" || line == "..."
        }) else {
            return Parsed(fields: [:], body: normalized, isMalformed: true)
        }
        let body = lines[(close + 1)...].joined(separator: "\n")
        return Parsed(fields: fields(Array(lines[1..<close])), body: body, isMalformed: false)
    }

    // MARK: Fields

    private static func fields(_ lines: [String]) -> [String: Value] {
        var fields: [String: Value] = [:]
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard let (key, rest) = keyValue(line) else { continue }
            // Indented lines that follow belong to this key.
            var nested: [String] = []
            while index < lines.count, lines[index].isEmpty || lines[index].first == " " || lines[index].first == "\t" {
                nested.append(lines[index])
                index += 1
            }
            fields[key] = value(rest, nested: nested)
        }
        return fields
    }

    /// `key: rest` at the start of a line.
    private static func keyValue(_ line: String) -> (String, String)? {
        guard let first = line.first, first.isLetter || first.isNumber || first == "_",
              let colon = line.firstIndex(of: ":") else { return nil }
        let key = String(line[..<colon])
        guard key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else { return nil }
        let rest = line[line.index(after: colon)...]
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        return (key, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func value(_ rest: String, nested: [String]) -> Value {
        let content = nested.map { $0.trimmingCharacters(in: .whitespaces) }
        if rest.hasPrefix(">") || rest.hasPrefix("|") {
            let literal = rest.hasPrefix("|")
            var trimmedTrailing = content
            while trimmedTrailing.last?.isEmpty == true { trimmedTrailing.removeLast() }
            if literal { return .string(trimmedTrailing.joined(separator: "\n")) }
            return .string(folded(trimmedTrailing))
        }
        if rest.isEmpty {
            let items = content.filter { !$0.isEmpty }
            if !items.isEmpty, items.allSatisfy({ $0.hasPrefix("- ") || $0 == "-" }) {
                return .list(items.map { unquoted(String($0.dropFirst()).trimmingCharacters(in: .whitespaces)) })
            }
            return .string(folded(content))
        }
        if rest.hasPrefix("["), let end = rest.lastIndex(of: "]") {
            let inner = rest[rest.index(after: rest.startIndex)..<end]
            return .list(inner.split(separator: ",").map { unquoted($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty })
        }
        if rest.hasPrefix("\"") || rest.hasPrefix("'") {
            return .string(quotedScalar(([rest] + content.filter { !$0.isEmpty }).joined(separator: " ")))
        }
        // A plain scalar: a ` #` starts a comment; continuation lines fold into it.
        let plain = rest.range(of: " #").map { String(rest[..<$0.lowerBound]) } ?? rest
        return .string(folded([plain] + content))
    }

    /// Lines joined by spaces; a blank line becomes a line break.
    private static func folded(_ lines: [String]) -> String {
        var paragraphs: [[String]] = [[]]
        for line in lines {
            if line.isEmpty { paragraphs.append([]) } else { paragraphs[paragraphs.count - 1].append(line) }
        }
        return paragraphs.map { $0.joined(separator: " ") }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// A quoted scalar up to its closing quote (`''` and `\"` escape a quote); a comment after it is ignored.
    private static func quotedScalar(_ value: String) -> String {
        guard let quote = value.first else { return value }
        var result = ""
        var index = value.index(after: value.startIndex)
        while index < value.endIndex {
            let character = value[index]
            let next = value.index(after: index)
            if quote == "'", character == "'" {
                if next < value.endIndex, value[next] == "'" { result.append("'"); index = value.index(after: next); continue }
                return result
            }
            if quote == "\"", character == "\\", next < value.endIndex {
                let escaped = value[next]
                result.append(escaped == "n" ? "\n" : escaped == "t" ? "\t" : escaped)
                index = value.index(after: next)
                continue
            }
            if quote == "\"", character == "\"" { return result }
            result.append(character)
            index = next
        }
        return result
    }

    private static func unquoted(_ value: String) -> String {
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            return String(value.dropFirst().dropLast())
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            return String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return value
    }

    // MARK: Skill fields

    /// The first paragraph of `body` that is not a heading (what Claude Code uses without a description).
    public static func firstParagraph(_ body: String) -> String {
        var paragraph: [String] = []
        for raw in body.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !paragraph.isEmpty { break }
                continue
            }
            if line.hasPrefix("#") || line.hasPrefix("```") || line == "---" {
                if !paragraph.isEmpty { break }
                continue
            }
            paragraph.append(line)
        }
        return paragraph.joined(separator: " ")
    }

    /// Argument names from `arguments`, else the `[name]` / `<name>` parts of `argument-hint`. Names keep only
    /// letters, digits, `_` and `-`; at most 8.
    public static func arguments(_ fields: [String: Value]) -> [String] {
        let raw: [String]
        if let declared = fields["arguments"] {
            raw = declared.items
        } else if let hint = fields["argument-hint"]?.text {
            raw = hint.split(whereSeparator: { "[]<> ".contains($0) }).map(String.init)
        } else {
            raw = []
        }
        var names: [String] = []
        for item in raw {
            let clean = String(item.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }.prefix(40))
            if !clean.isEmpty, !names.contains(clean) { names.append(clean) }
        }
        return Array(names.prefix(8))
    }
}
