import Foundation

/// Which lines of which files a unified diff shows, so a line comment can be checked before it is stored or posted
/// (D101). Reads git-style diffs as GitHub, GitLab (`raw_diffs`) and Bitbucket return them; hunk line counts decide
/// where a hunk ends, so removed lines that start with `--` are never taken for file headers.
public struct UnifiedDiffIndex: Sendable, Hashable {
    /// One row of a hunk.
    public struct Row: Sendable, Hashable {
        public enum Kind: Sendable, Hashable { case context, added, removed }
        public var kind: Kind
        public var text: String
        /// Line numbers before the row (old side) and of the row on the new side (nil for removed rows).
        public var oldLine: Int
        public var newLine: Int
    }

    /// One hunk: its rows in order.
    public struct Hunk: Sendable, Hashable {
        public var oldStart: Int
        public var newStart: Int
        public var rows: [Row]
    }

    /// One file of the diff.
    public struct File: Sendable, Hashable {
        /// New path (`+++ b/…`), or the old one for a deleted file.
        public var path: String
        public var oldPath: String?
        public var isDeleted: Bool
        public var hunks: [Hunk]

        /// Every line number on the new side that the diff shows (context and added rows).
        public var newLines: Set<Int> {
            guard !isDeleted else { return [] }
            var lines = Set<Int>()
            for hunk in hunks {
                for row in hunk.rows where row.kind != .removed { lines.insert(row.newLine) }
            }
            return lines
        }

        /// Added and removed rows across the file's hunks (compared with `git apply --numstat`, S2-H1).
        public var additions: Int { hunks.reduce(0) { $0 + $1.rows.count { $0.kind == .added } } }
        public var deletions: Int { hunks.reduce(0) { $0 + $1.rows.count { $0.kind == .removed } } }

        /// New-side line ranges of the hunks (for error messages).
        public var hunkRanges: [ClosedRange<Int>] {
            hunks.compactMap { hunk in
                let lines = hunk.rows.filter { $0.kind != .removed }.map(\.newLine)
                guard let first = lines.first, let last = lines.last else { return nil }
                return first...last
            }
        }
    }

    public private(set) var files: [File] = []

    public init(_ diff: String) {
        files = Self.parse(diff)
    }

    public var paths: [String] { files.map(\.path) }

    /// The file whose new path is `path` (a leading `a/` or `b/` is tolerated when nothing matches exactly).
    public func file(_ path: String) -> File? {
        if let exact = files.first(where: { $0.path == path }) { return exact }
        for prefix in ["b/", "a/"] where path.hasPrefix(prefix) {
            let stripped = String(path.dropFirst(prefix.count))
            if let match = files.first(where: { $0.path == stripped }) { return match }
        }
        return nil
    }

    /// The row showing new-side `line` of `path` (context or added), if the diff shows it.
    public func row(path: String, line: Int) -> Row? {
        guard let file = file(path), !file.isDeleted else { return nil }
        for hunk in file.hunks {
            if let row = hunk.rows.first(where: { $0.kind != .removed && $0.newLine == line }) { return row }
        }
        return nil
    }

    /// Whether `line` of `path` is on the new side of one of its hunks.
    public func contains(path: String, line: Int) -> Bool {
        file(path)?.newLines.contains(line) ?? false
    }

    /// Up to `before` rows above the new-side `line` of `path` and the line itself, as a hunk with a header whose
    /// starts match the first row (so any unified-diff reader numbers it right). nil when the line isn't shown.
    public func hunkExcerpt(path: String, line: Int, before: Int = 8) -> String? {
        guard let file = file(path), !file.isDeleted else { return nil }
        for hunk in file.hunks {
            guard let index = hunk.rows.firstIndex(where: { $0.kind != .removed && $0.newLine == line }) else { continue }
            let lower = max(0, index - before)
            let rows = hunk.rows[lower...index]
            guard let first = rows.first else { return nil }
            let oldStart = first.oldLine
            let newStart = first.newLine
            // Counts match the rows, so readers that follow hunk counts (DiffParser, git) read every row (S2-H1).
            let oldCount = rows.count { $0.kind != .added }
            let newCount = rows.count { $0.kind != .removed }
            var text = "@@ -\(oldStart),\(oldCount) +\(newStart),\(newCount) @@"
            for row in rows {
                let prefix = switch row.kind {
                case .context: " "
                case .added: "+"
                case .removed: "-"
                }
                text += "\n" + prefix + row.text
            }
            return text
        }
        return nil
    }

    // MARK: Parsing

    private static func parse(_ diff: String) -> [File] {
        var files: [File] = []
        var current: File?
        var hunk: Hunk?
        var oldLine = 0, newLine = 0
        var oldLeft = 0, newLeft = 0

        func closeHunk() {
            if let open = hunk { current?.hunks.append(open) }
            hunk = nil
        }
        func closeFile() {
            closeHunk()
            if let file = current, !file.path.isEmpty { files.append(file) }
            current = nil
        }

        for raw in Self.lines(diff) {
            var line = raw
            if line.hasSuffix("\r") { line.removeLast() }
            // Inside a hunk until its counts are used up.
            if hunk != nil, oldLeft > 0 || newLeft > 0 {
                if line.hasPrefix("\\") { continue }
                let marker = line.first
                let text = line.isEmpty ? "" : String(line.dropFirst())
                switch marker {
                case "+":
                    hunk?.rows.append(Row(kind: .added, text: text, oldLine: oldLine, newLine: newLine))
                    newLine += 1
                    newLeft -= 1
                case "-":
                    hunk?.rows.append(Row(kind: .removed, text: text, oldLine: oldLine, newLine: newLine))
                    oldLine += 1
                    oldLeft -= 1
                default:
                    // A context row (" …"), or an empty line some tools leave for an empty context row.
                    hunk?.rows.append(Row(kind: .context, text: text, oldLine: oldLine, newLine: newLine))
                    oldLine += 1
                    newLine += 1
                    oldLeft -= 1
                    newLeft -= 1
                }
                continue
            }
            if line.hasPrefix("\\") { continue }
            if line.hasPrefix("diff --git ") {
                closeFile()
                current = File(path: Self.gitHeaderPath(line) ?? "", oldPath: nil, isDeleted: false, hunks: [])
                continue
            }
            if line.hasPrefix("--- ") {
                closeHunk()
                // A plain `--- / +++` diff without a `diff --git` line starts a file here.
                if current == nil || !(current?.hunks.isEmpty ?? true) {
                    closeFile()
                    current = File(path: "", oldPath: nil, isDeleted: false, hunks: [])
                }
                current?.oldPath = Self.headerPath(line.dropFirst(4), prefix: "a/")
                continue
            }
            if line.hasPrefix("+++ ") {
                closeHunk()
                if current == nil { current = File(path: "", oldPath: nil, isDeleted: false, hunks: []) }
                if let path = Self.headerPath(line.dropFirst(4), prefix: "b/") {
                    current?.path = path
                } else {
                    current?.isDeleted = true
                    if let old = current?.oldPath { current?.path = old }
                }
                continue
            }
            if line.hasPrefix("@@"), let header = Self.hunkHeader(line) {
                closeHunk()
                if current == nil { current = File(path: "", oldPath: nil, isDeleted: false, hunks: []) }
                hunk = Hunk(oldStart: header.oldStart, newStart: header.newStart, rows: [])
                oldLine = header.oldStart
                newLine = header.newStart
                oldLeft = header.oldCount
                newLeft = header.newCount
                continue
            }
            // Anything else between files (index, mode, rename, binary lines) is metadata.
            if line.hasPrefix("rename to ") {
                current?.path = String(line.dropFirst("rename to ".count))
            } else if line.hasPrefix("rename from ") {
                current?.oldPath = String(line.dropFirst("rename from ".count))
            } else if line.hasPrefix("deleted file mode") {
                current?.isDeleted = true
            }
        }
        closeFile()
        return files
    }

    /// The diff's lines, split on the `\n` byte (S2-H1: a `\r\n` pair is one `Character`, so splitting the `String`
    /// on `"\n"` would leave CRLF lines joined). Each line keeps a trailing `\r` if it had one.
    public static func lines(_ diff: String) -> [String] {
        diff.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    /// `diff --git a/x b/y` → `y` (paths without spaces; quoted or spaced paths come from `+++`).
    private static func gitHeaderPath(_ line: String) -> String? {
        let rest = line.dropFirst("diff --git ".count)
        guard let range = rest.range(of: " b/", options: .backwards) else { return nil }
        return String(rest[range.upperBound...])
    }

    /// `b/path\t2024-…` → `path`; `/dev/null` → nil.
    private static func headerPath(_ raw: Substring, prefix: String) -> String? {
        var value = String(raw)
        if let tab = value.firstIndex(of: "\t") { value = String(value[..<tab]) }
        value = value.trimmingCharacters(in: .whitespaces)
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            value = String(value.dropFirst().dropLast())
        }
        if value == "/dev/null" { return nil }
        if value.hasPrefix(prefix) { value.removeFirst(prefix.count) }
        return value
    }

    /// `@@ -80,10 +82,14 @@ …` → starts and counts (a missing count is 1).
    public static func hunkHeader(_ line: String) -> (oldStart: Int, oldCount: Int, newStart: Int, newCount: Int)? {
        let parts = line.split(separator: " ")
        guard parts.count >= 3, parts[0] == "@@" else { return nil }
        func parse(_ part: Substring, _ sign: Character) -> (Int, Int)? {
            guard part.first == sign else { return nil }
            let numbers = part.dropFirst().split(separator: ",", omittingEmptySubsequences: false)
            guard let start = numbers.first.flatMap({ Int($0) }) else { return nil }
            let count = numbers.count > 1 ? Int(numbers[1]) : 1
            guard let count else { return nil }
            return (start, count)
        }
        guard let old = parse(parts[1], "-"), let new = parse(parts[2], "+") else { return nil }
        return (old.0, old.1, new.0, new.1)
    }
}
