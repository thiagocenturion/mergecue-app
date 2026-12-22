import MergeCueCore
import SwiftUI

/// One rendered line of a unified diff.
nonisolated struct DiffLine: Hashable, Identifiable, Sendable {
    enum Kind: Sendable { case meta, hunk, context, added, removed }
    var id: Int
    var kind: Kind
    var text: String
    var oldNumber: Int?
    var newNumber: Int?
}

/// One file of a unified diff.
nonisolated struct DiffFile: Hashable, Identifiable, Sendable {
    var id: Int
    var path: String
    var lines: [DiffLine]
    var additions: Int { lines.filter { $0.kind == .added }.count }
    var deletions: Int { lines.filter { $0.kind == .removed }.count }
}

/// Unified-diff parser (file headers, hunks, line numbers) that shows every line `git apply` would write (S2-H1).
///
/// - Hunk line counts decide where a hunk ends, as in `UnifiedDiffIndex` and `git apply`: inside a hunk every line
///   is a row whatever it starts with (an added `++ x` arrives as `+++ x`, a removed `-- y` as `--- y`); file
///   headers (`diff --git`, `index`, `---`, `+++`) are only recognised between hunks.
/// - Lines are split on the `\n` byte, so CRLF files split per line; a line's `\r` is shown as `⟦CR⟧`.
/// - Mode, type, rename and binary lines are shown as notes ("New symbolic link (mode 120000)"), never dropped.
/// - Invisible and text-direction characters in paths and lines are written out as visible escapes (`⟦U+202E⟧`,
///   M1), so the code reads as the compiler sees it.
/// - `followsCounts: false` keeps the lenient reading for code-context excerpts whose headers may omit counts
///   (never for anything the owner approves).
nonisolated enum DiffParser {
    static let carriageReturnMark = "⟦CR⟧"

    static func parse(_ diff: String, defaultPath: String = "", followsCounts: Bool = true) -> [DiffFile] {
        var files: [DiffFile] = []
        var current = DiffFile(id: 0, path: defaultPath, lines: [])
        var pathFromGitHeader = false
        var oldLine = 0, newLine = 0, lineID = 0
        var oldLeft = 0, newLeft = 0
        var inLooseHunk = false
        func flush() {
            if !current.lines.isEmpty { files.append(current) }
        }
        func append(_ kind: DiffLine.Kind, _ text: String, old: Int? = nil, new: Int? = nil) {
            current.lines.append(DiffLine(id: lineID, kind: kind, text: text, oldNumber: old, newNumber: new))
        }
        func row(_ raw: String) {
            let text = shown(raw.isEmpty ? "" : String(raw.dropFirst()))
            switch raw.first {
            case "+":
                append(.added, text, new: newLine)
                newLine += 1
                newLeft -= 1
            case "-":
                append(.removed, text, old: oldLine)
                oldLine += 1
                oldLeft -= 1
            default:
                append(.context, text, old: oldLine, new: newLine)
                oldLine += 1
                newLine += 1
                oldLeft -= 1
                newLeft -= 1
            }
        }

        for raw in UnifiedDiffIndex.lines(diff) {
            lineID += 1
            // Inside a hunk until its counts are used up.
            if oldLeft > 0 || newLeft > 0 {
                if raw.hasPrefix("\\") {
                    append(.meta, shown(raw))
                } else {
                    row(raw)
                }
                continue
            }
            let line = InvisibleText.revealed(raw.hasSuffix("\r") ? String(raw.dropLast()) : raw)
            if line.hasPrefix("diff --git ") {
                flush()
                inLooseHunk = false
                let path = line.components(separatedBy: " b/").last ?? line
                current = DiffFile(id: files.count + 1, path: path, lines: [])
                pathFromGitHeader = true
                continue
            }
            if line.hasPrefix("@@") {
                if let header = UnifiedDiffIndex.hunkHeader(line) {
                    oldLine = header.oldStart
                    newLine = header.newStart
                    if followsCounts {
                        oldLeft = header.oldCount
                        newLeft = header.newCount
                    }
                } else {
                    let numbers = Self.hunkStarts(line)
                    oldLine = numbers.old
                    newLine = numbers.new
                }
                inLooseHunk = !followsCounts
                append(.hunk, line)
                continue
            }
            if inLooseHunk, let first = raw.first, first == "+" || first == "-" || first == " " || raw.isEmpty {
                if raw.isEmpty, current.lines.isEmpty { continue }
                row(raw)
                continue
            }
            // Between hunks: headers and metadata.
            if line.hasPrefix("index ") { continue }
            if line.hasPrefix("--- ") {
                // A plain `--- / +++` diff (no `diff --git`) starts its next file here.
                if !pathFromGitHeader, current.lines.contains(where: { $0.kind == .hunk }) {
                    flush()
                    current = DiffFile(id: files.count + 1, path: defaultPath, lines: [])
                }
                continue
            }
            if line.hasPrefix("+++ ") {
                if !pathFromGitHeader, let path = Self.headerPath(String(line.dropFirst(4))) { current.path = path }
                continue
            }
            if line.isEmpty { continue }
            append(.meta, Self.metadataNote(line) ?? line)
        }
        flush()
        // Drop trailing empty context lines produced by a final newline (lenient reading only).
        return files.map { file in
            var file = file
            while let last = file.lines.last, last.kind == .context, last.text.isEmpty, !followsCounts { file.lines.removeLast() }
            return file
        }
    }

    /// A row's text as shown: invisible characters escaped, a trailing `\r` written out.
    static func shown(_ text: String) -> String {
        guard text.hasSuffix("\r") else { return InvisibleText.revealed(text) }
        return InvisibleText.revealed(String(text.dropLast())) + carriageReturnMark
    }

    /// Readable notes for git's metadata lines; nil for lines shown as they are.
    static func metadataNote(_ line: String) -> String? {
        func mode(_ value: Substring) -> String {
            switch value.trimmingCharacters(in: .whitespaces) {
            case "120000": "symbolic link"
            case "100755": "executable file"
            case "160000": "submodule"
            default: "file"
            }
        }
        if line.hasPrefix("new file mode ") {
            let value = line.dropFirst("new file mode ".count)
            return "New \(mode(value)) (mode \(value))"
        }
        if line.hasPrefix("deleted file mode ") {
            let value = line.dropFirst("deleted file mode ".count)
            return "Deleted \(mode(value)) (mode \(value))"
        }
        if line.hasPrefix("old mode ") { return "Mode was \(line.dropFirst("old mode ".count))" }
        if line.hasPrefix("new mode ") {
            let value = line.dropFirst("new mode ".count)
            return "Mode becomes \(value) (\(mode(value)))"
        }
        if line.hasPrefix("rename from ") { return "Renamed from \(line.dropFirst("rename from ".count))" }
        if line.hasPrefix("rename to ") { return "Renamed to \(line.dropFirst("rename to ".count))" }
        if line.hasPrefix("Binary files ") || line.hasPrefix("GIT binary patch") { return "Binary change (not shown line by line)" }
        return nil
    }

    /// `b/path\t2024-…` → `path`; `/dev/null` → nil.
    static func headerPath(_ raw: String) -> String? {
        var value = raw
        if let tab = value.firstIndex(of: "\t") { value = String(value[..<tab]) }
        value = value.trimmingCharacters(in: .whitespaces)
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") { value = String(value.dropFirst().dropLast()) }
        if value == "/dev/null" { return nil }
        if value.hasPrefix("b/") { value.removeFirst(2) }
        return value.isEmpty ? nil : value
    }

    /// `@@ -80,10 +80,14 @@` → (80, 80).
    static func hunkStarts(_ header: String) -> (old: Int, new: Int) {
        let parts = header.split(separator: " ")
        func start(_ prefix: Character) -> Int {
            guard let part = parts.first(where: { $0.first == prefix }) else { return 1 }
            return Int(part.dropFirst().split(separator: ",").first ?? "1") ?? 1
        }
        return (start("-"), start("+"))
    }
}

/// Renders a unified diff with line numbers, per-file headers and horizontal scrolling for long lines.
struct DiffView: View {
    var files: [DiffFile]
    var showFileHeaders = true
    @State private var viewportWidth: CGFloat = 0

    init(diff: String, defaultPath: String = "", showFileHeaders: Bool = true) {
        self.files = DiffParser.parse(diff, defaultPath: defaultPath)
        self.showFileHeaders = showFileHeaders
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(files) { file in
                VStack(alignment: .leading, spacing: 0) {
                    if showFileHeaders {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .foregroundStyle(Theme.textSecondary)
                                .accessibilityHidden(true)
                            Text(file.path)
                                .scaledFont(.callout.monospaced().weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.head)
                            Spacer()
                            Text("+\(file.additions)").foregroundStyle(Theme.mintText)
                            Text("−\(file.deletions)").foregroundStyle(Theme.criticalText)
                        }
                        .scaledFont(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.textSecondary.opacity(0.08))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(file.path), \(file.additions) additions, \(file.deletions) deletions")
                    }
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(file.lines) { line in
                                DiffLineRow(line: line)
                            }
                        }
                        .padding(.vertical, 4)
                        .frame(minWidth: viewportWidth, alignment: .leading)
                    }
                    .scrollIndicators(.automatic)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
                }
                .cardClip()
                .cardBackground(Theme.surfaceSunken)
            }
        }
    }
}

private struct DiffLineRow: View {
    var line: DiffLine

    var body: some View {
        HStack(spacing: 0) {
            number(line.oldNumber)
            number(line.newNumber)
            Text(marker)
                .frame(width: 16)
                .foregroundStyle(markerColor)
            Text(line.text.isEmpty ? " " : line.text)
                .foregroundStyle(line.kind == .hunk || line.kind == .meta ? Theme.textSecondary : Theme.textPrimary)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
            Spacer(minLength: 12)
        }
        .scaledFont(.system(.caption, design: .monospaced))
        .padding(.vertical, 1)
        .background(background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func number(_ value: Int?) -> some View {
        Text(value.map(String.init) ?? "")
            .foregroundStyle(Theme.textTertiary)
            .frame(width: 36, alignment: .trailing)
            .padding(.trailing, 4)
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        default: " "
        }
    }

    private var markerColor: Color {
        switch line.kind {
        case .added: Theme.mintText
        case .removed: Theme.criticalText
        default: Theme.textSecondary
        }
    }

    private var background: Color {
        switch line.kind {
        case .added: Theme.mint.opacity(0.13)
        case .removed: Theme.critical.opacity(0.11)
        case .hunk: Theme.accent.opacity(0.08)
        default: .clear
        }
    }

    private var accessibilityText: String {
        switch line.kind {
        case .added: "Added line \(line.newNumber ?? 0): \(line.text)"
        case .removed: "Removed line \(line.oldNumber ?? 0): \(line.text)"
        case .hunk: "Hunk \(line.text)"
        default: line.text
        }
    }
}

/// A bounded, redacted log excerpt (CI output, or test output an agent reported) with failure lines highlighted.
struct LogExcerptView: View {
    /// How far a failure line's band reaches past the text on a card.
    private static let lineInset: CGFloat = 8
    @Environment(\.isInsideCard) private var isInsideCard
    @State private var viewportWidth: CGFloat = 0
    var excerpt: LogExcerpt
    var maxHeight: CGFloat = 260
    /// Who produced the output; it names the label (B9).
    var source: LogSource = .ci

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(source.title, systemImage: "exclamationmark.shield")
                    .scaledFont(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                if excerpt.truncated {
                    Chip(text: "Excerpt", symbol: "scissors")
                }
                Spacer()
                if let bytes = excerpt.totalBytes {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) + " total")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(excerpt.text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()), id: \.offset) { _, raw in
                        let line = String(raw)
                        Text(line.isEmpty ? " " : line)
                            .scaledFont(.system(.caption, design: .monospaced))
                            .foregroundStyle(Self.isFailure(line) ? Theme.criticalText : Theme.textPrimary)
                            .fixedSize(horizontal: true, vertical: false)
                            // Clear of the box's rounded corners, first and last line included.
                            .padding(.horizontal, isInsideCard ? Self.lineInset : 20)
                            .padding(.vertical, 0.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Self.isFailure(line) ? Theme.critical.opacity(0.08) : Color.clear)
                    }
                }
                .padding(.vertical, isInsideCard ? 6 : 16)
                .textSelection(.enabled)
                // A log narrower than its box starts at the left, not in the middle.
                .frame(minWidth: viewportWidth, alignment: .leading)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
            .frame(maxHeight: maxHeight)
            .cardClip()
            .cardBackground(Theme.surfaceSunken)
            // On a card there is no box: the lines start where the card's other text does.
            .padding(.horizontal, isInsideCard ? -Self.lineInset : 0)
            .accessibilityLabel(source.accessibilityLabel)
        }
    }

    /// Failure lines only: "with 0 failures" is a success line (B9, `LogLineClassifier`).
    static func isFailure(_ line: String) -> Bool { LogLineClassifier.isFailure(line) }
}
