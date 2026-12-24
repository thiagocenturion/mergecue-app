import Foundation

/// Suggesting variables while the owner writes a prompt (D88): typing `{` opens the list of variables, the letters
/// typed after it filter the list, and picking one writes the whole `{{name}}`. Ranges are UTF-16 (`NSString`).
public nonisolated enum PromptCompletion {
    /// What is being typed: the braces and letters before the caret, and the letters already typed.
    public struct Query: Sendable, Hashable {
        /// From the first `{` to the caret.
        public var range: NSRange
        public var text: String
    }

    /// The variable being typed at `caret`: one or two `{` followed by name letters up to the caret. nil when the
    /// caret is not right after such a start, or when the braces already close it (`{{title}}`).
    public static func query(in text: String, caret: Int) -> Query? {
        let units = Array(text.utf16)
        guard caret >= 1, caret <= units.count else { return nil }
        var start = caret
        while start > 0, PromptTemplate.isNameUnit(units[start - 1]) { start -= 1 }
        let open = UInt16(UInt8(ascii: "{"))
        var braces = 0
        while braces < 2, start - braces > 0, units[start - braces - 1] == open { braces += 1 }
        guard braces > 0, caret - start <= 40 else { return nil }
        // Right after a complete `{{name}}`, or inside one, the owner is not typing a new variable.
        if caret < units.count, units[caret] == UInt16(UInt8(ascii: "}")) { return nil }
        let nameRange = NSRange(location: start, length: caret - start)
        return Query(range: NSRange(location: start - braces, length: caret - start + braces),
                     text: (text as NSString).substring(with: nameRange))
    }

    /// The variables for `scenario` matching what was typed, best first: names starting with it, then a word of
    /// the name starting with it, then names or titles containing it. Nothing typed lists them all, in order.
    public static func suggestions(for typed: String, scenario: PromptScenario) -> [PromptVariable] {
        let available = PromptTemplate.variables.filter { $0.isAvailable(in: scenario) }
        let needle = typed.lowercased()
        guard !needle.isEmpty else { return available }
        let ranked: [(rank: Int, order: Int, variable: PromptVariable)] = available.enumerated().compactMap { order, variable in
            let name = variable.name.lowercased()
            let rank: Int
            if name.hasPrefix(needle) {
                rank = 0
            } else if name.split(separator: "_").contains(where: { $0.hasPrefix(needle) }) {
                rank = 1
            } else if name.contains(needle) || variable.title.lowercased().contains(needle) {
                rank = 2
            } else {
                return nil
            }
            return (rank, order, variable)
        }
        return ranked.sorted { ($0.rank, $0.order) < ($1.rank, $1.order) }.map(\.variable)
    }

    /// `text` with the query replaced by `{{name}}`, and where the caret goes (right after it). Letters and closing
    /// braces right after the caret are part of what is replaced, so picking inside `{{ti|}}` leaves no leftovers.
    public static func apply(_ variable: PromptVariable, to text: String, replacing query: Query) -> (range: NSRange, insertion: String, caret: Int) {
        let units = Array(text.utf16)
        var end = query.range.location + query.range.length
        while end < units.count, PromptTemplate.isNameUnit(units[end]) { end += 1 }
        var closing = 0
        while closing < 2, end < units.count, units[end] == UInt16(UInt8(ascii: "}")) { end += 1; closing += 1 }
        let range = NSRange(location: query.range.location, length: end - query.range.location)
        let insertion = variable.token
        return (range, insertion, range.location + (insertion as NSString).length)
    }
}
