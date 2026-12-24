import Foundation
import Testing

/// The owner's copy rule: no em dash (U+2014) in anything a user or an agent reads. It reads as AI-generated.
/// Scans every Swift file under `Sources/` and fails on any em dash outside `//` comments, so strings stay clean.
@Suite("No em dash in sources")
struct NoEmDashInSourcesTests {
    /// Files allowed to keep an em dash in code. Empty: developer-only log lines were rewritten too.
    static let allowlist: [String] = []

    static let emDash: Character = "\u{2014}"

    static var sourcesDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // MergeCueUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repository root
            .appendingPathComponent("Sources", isDirectory: true)
    }

    /// The part of `line` that is code or string literal, with a trailing `//` comment removed.
    /// `inMultiline` tracks `"""` string blocks across lines, where `//` is literal text.
    static func codePart(of line: String, inMultiline: inout Bool) -> Substring {
        if line.contains("\"\"\"") {
            if line.components(separatedBy: "\"\"\"").count % 2 == 0 { inMultiline.toggle() }
            return Substring(line)
        }
        if inMultiline { return Substring(line) }
        var inString = false
        var previous: Character?
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "\"" && previous != "\\" {
                inString.toggle()
            } else if !inString && character == "/" && previous == "/" {
                return line[line.startIndex..<line.index(before: index)]
            }
            previous = (previous == "\\" && character == "\\") ? nil : character
            index = line.index(after: index)
        }
        return Substring(line)
    }

    @Test func sourceStringsHaveNoEmDash() throws {
        let root = Self.sourcesDirectory
        #expect(FileManager.default.fileExists(atPath: root.path), "Sources not found at \(root.path)")
        let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" { files.append(url) }
        files.sort { $0.path < $1.path }
        #expect(!files.isEmpty)

        var offenders: [String] = []
        for file in files {
            let relative = String(file.path.dropFirst(root.deletingLastPathComponent().path.count + 1))
            if Self.allowlist.contains(relative) { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            var inMultiline = false
            for (number, line) in text.components(separatedBy: "\n").enumerated() {
                let code = Self.codePart(of: line, inMultiline: &inMultiline)
                if code.contains(Self.emDash) { offenders.append("\(relative):\(number + 1)") }
            }
        }
        #expect(offenders.isEmpty, "Em dash (U+2014) in source strings; rewrite with a period, comma, colon or parentheses: \(offenders.joined(separator: ", "))")
    }

    @Test func commentStrippingKeepsStringsAndDropsComments() {
        var multiline = false
        #expect(Self.codePart(of: "let a = \"x\" // note", inMultiline: &multiline) == "let a = \"x\" ")
        #expect(Self.codePart(of: "let u = \"https://a.b\"", inMultiline: &multiline) == "let u = \"https://a.b\"")
        #expect(Self.codePart(of: "/// doc", inMultiline: &multiline).isEmpty)
    }
}
