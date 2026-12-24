import AgentHandoff
import Foundation

/// Skills in the owner's prompts (D106): written `{{skill:name}}`, shown as a chip in the editor and sent as the
/// agent's own instruction to use the skill (`SkillInvocation`).
nonisolated extension PromptTemplate {
    /// A `{{skill:name}}` in a prompt, with its UTF-16 range.
    public struct SkillToken: Sendable, Hashable {
        public var name: String
        public var range: NSRange
    }

    static let skillPrefix = "{{skill:"

    /// `{{skill:name}}`, as written in a prompt.
    public static func skillToken(_ name: String) -> String { skillPrefix + name + "}}" }

    /// Every `{{skill:name}}` in `text`, in order (names are what `SkillDiscovery.isValidName` accepts).
    public static func skillTokens(in text: String) -> [SkillToken] {
        let units = Array(text.utf16)
        let prefix = Array(skillPrefix.utf16)
        let close = UInt16(UInt8(ascii: "}"))
        var tokens: [SkillToken] = []
        var index = 0
        while index + prefix.count < units.count {
            guard units[index..<(index + prefix.count)].elementsEqual(prefix) else { index += 1; continue }
            var end = index + prefix.count
            while end < units.count, end - index - prefix.count < 64, isSkillNameUnit(units[end]) { end += 1 }
            if end > index + prefix.count, end + 1 < units.count, units[end] == close, units[end + 1] == close {
                let nameRange = NSRange(location: index + prefix.count, length: end - index - prefix.count)
                tokens.append(SkillToken(name: (text as NSString).substring(with: nameRange), range: NSRange(location: index, length: end + 2 - index)))
                index = end + 2
            } else {
                index += 1
            }
        }
        return tokens
    }

    /// Letters, digits, `.`, `_` and `-`.
    static func isSkillNameUnit(_ unit: UInt16) -> Bool {
        isNameUnit(unit) || unit == UInt16(UInt8(ascii: "-")) || unit == UInt16(UInt8(ascii: "."))
    }

    /// What inserting `skill` writes: its chip, then the inputs it expects, each pre-filled with the MergeCue
    /// variable that fits in `scenario` (`issue: {{url}}`) or left as an editable `<placeholder>`.
    public static func skillInsertion(_ skill: AgentSkill, scenario: PromptScenario) -> String {
        let token = skillToken(skill.name)
        guard !skill.arguments.isEmpty else { return token }
        let inputs = skill.arguments.map { argument in
            "\(argument): " + (variable(forArgument: argument, scenario: scenario)?.token ?? "<\(argument)>")
        }
        return token + " (" + inputs.joined(separator: ", ") + ")"
    }

    /// The MergeCue variable a skill input most likely wants, if MergeCue fills it in `scenario`.
    static func variable(forArgument argument: String, scenario: PromptScenario) -> PromptVariable? {
        let words = Set(argument.lowercased().split(whereSeparator: { $0 == "_" || $0 == "-" }).map(String.init))
        let name: String? = if words.contains("comments") {
            "comment_urls"
        } else if words.contains("comment") {
            "comment_url"
        } else if !words.isDisjoint(with: ["branch", "ref"]) {
            "branch"
        } else if !words.isDisjoint(with: ["number", "num", "id"]) {
            "number"
        } else if !words.isDisjoint(with: ["url", "link", "pr", "mr", "pull", "merge", "issue"]) {
            "url"
        } else if words.contains("title") {
            "title"
        } else if words.contains("context") {
            "context"
        } else {
            nil
        }
        return name.flatMap(variable(named:)).flatMap { $0.isAvailable(in: scenario) ? $0 : nil }
    }
}

/// Suggesting skills while the owner writes a prompt (D106): typing `/` at the start of a word opens the owner's
/// skills, the letters after it filter them, and picking one writes its chip.
public nonisolated enum SkillCompletion {
    /// `/` and the name letters before the caret, when the `/` starts a word (so `https://` never opens it).
    public static func query(in text: String, caret: Int) -> PromptCompletion.Query? {
        let units = Array(text.utf16)
        guard caret >= 1, caret <= units.count else { return nil }
        var start = caret
        while start > 0, PromptTemplate.isSkillNameUnit(units[start - 1]) { start -= 1 }
        guard start > 0, units[start - 1] == UInt16(UInt8(ascii: "/")), caret - start <= 64 else { return nil }
        let slash = start - 1
        if slash > 0 {
            let before = units[slash - 1]
            let opensWord = before == 0x20 || before == 0x0A || before == 0x09 || before == UInt16(UInt8(ascii: "("))
            guard opensWord else { return nil }
        }
        return PromptCompletion.Query(range: NSRange(location: slash, length: caret - slash),
                                      text: (text as NSString).substring(with: NSRange(location: start, length: caret - start)))
    }

    /// Skills matching what was typed: names starting with it, then names or descriptions containing it.
    public static func suggestions(for typed: String, in skills: [AgentSkill], limit: Int = 8) -> [AgentSkill] {
        let needle = typed.lowercased()
        guard !needle.isEmpty else { return Array(skills.prefix(limit)) }
        let ranked: [(Int, Int, AgentSkill)] = skills.enumerated().compactMap { order, skill in
            let name = skill.name.lowercased()
            if name.hasPrefix(needle) { return (0, order, skill) }
            if name.contains(needle) { return (1, order, skill) }
            if skill.description.lowercased().contains(needle) { return (2, order, skill) }
            return nil
        }
        return ranked.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.prefix(limit).map(\.2)
    }

    /// `text` with the query replaced by the skill's insertion; letters right after the caret are replaced too.
    public static func apply(_ insertion: String, to text: String, replacing query: PromptCompletion.Query) -> (range: NSRange, insertion: String, caret: Int) {
        let units = Array(text.utf16)
        var end = query.range.location + query.range.length
        while end < units.count, PromptTemplate.isSkillNameUnit(units[end]) { end += 1 }
        let range = NSRange(location: query.range.location, length: end - query.range.location)
        return (range, insertion, range.location + (insertion as NSString).length)
    }
}
