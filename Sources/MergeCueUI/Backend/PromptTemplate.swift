import Foundation

/// A value MergeCue fills into the owner's prompt (D77, D88), written `{{name}}` in the prompt's text.
public nonisolated struct PromptVariable: Sendable, Hashable, Identifiable {
    /// What goes between the braces: `comment_url`.
    public var name: String
    /// A short label: "Comment link".
    public var title: String
    /// What it becomes, in a sentence or two (shown in the editor's suggestions and details).
    public var detail: String
    /// What a filled value looks like, if it is short enough to show.
    public var example: String?
    /// The scenarios where MergeCue has a value for it; elsewhere it is filled with nothing.
    public var scenarios: Set<PromptScenario>

    public var id: String { name }
    /// `{{name}}`, as written in a prompt.
    public var token: String { "{{\(name)}}" }

    public func isAvailable(in scenario: PromptScenario) -> Bool { scenarios.contains(scenario) }
}

/// Fills an owner's prompt (D77). The text is the owner's, so it is instructions; the values put into it come from
/// the provider and are made safe for display (`UIFormat.untrustedDisplay`) and bounded.
public nonisolated enum PromptTemplate {
    /// Every variable a prompt may use, in the order the editor lists them.
    public static let variables: [PromptVariable] = [
        PromptVariable(name: "context", title: "Context",
                       detail: "MergeCue's own description of the pull request, task or thread: Without MCP its details and comments, "
                           + "With MCP the command the agent uses to find it (for a task, its handoff code). Leave it out and the "
                           + "prompt is only your text.",
                       example: nil, scenarios: Set(PromptScenario.allCases)),
        PromptVariable(name: "title", title: "Title", detail: "The pull request's title, in quotes.",
                       example: "“Fix refund rounding”", scenarios: Set(PromptScenario.allCases)),
        PromptVariable(name: "url", title: "Pull request link", detail: "The link to the pull request.",
                       example: "https://github.com/acme/api/pull/42", scenarios: Set(PromptScenario.allCases)),
        PromptVariable(name: "branch", title: "Branch", detail: "The pull request's source branch, in quotes.",
                       example: "“feature/refunds”", scenarios: Set(PromptScenario.allCases)),
        PromptVariable(name: "number", title: "Number", detail: "The pull request's number.",
                       example: "#42", scenarios: Set(PromptScenario.allCases)),
        PromptVariable(name: "comment_url", title: "Comment link",
                       detail: "The link to the comment you are handing off: the latest comment from someone else in the thread "
                           + "when the task was created. With several threads, the first one's.",
                       example: "https://github.com/acme/api/pull/42#discussion_r1234", scenarios: [.address, .tests]),
        PromptVariable(name: "comment_urls", title: "Comment links",
                       detail: "The links to the comments of every thread the task covers, one per line. With one thread, "
                           + "the same link as {{comment_url}}.",
                       example: "- https://github.com/acme/api/pull/42#discussion_r1234", scenarios: [.address, .tests]),
    ]

    /// The variable named `name`, if MergeCue knows it.
    public static func variable(named name: String) -> PromptVariable? {
        variables.first { $0.name == name }
    }

    /// Links listed by `{{comment_urls}}`, at most.
    static let maxCommentURLs = 30

    public struct Values: Sendable, Hashable {
        public var title: String
        public var url: String
        public var branch: String
        public var number: String
        /// Links to the comments the handoff is about, the main one first (D88). Empty for a review.
        public var commentURLs: [String]

        public init(title: String, url: String, branch: String, number: String, commentURLs: [String] = []) {
            self.title = title
            self.url = url
            self.branch = branch
            self.number = number
            self.commentURLs = commentURLs
        }

        public static let empty = Values(title: "", url: "", branch: "", number: "")
    }

    /// The owner's text with the variables filled in one pass, so a value can never bring in another variable.
    /// Unknown `{{names}}` stay as written. The context appears only where the text says `{{context}}` (D90).
    /// Free text someone else wrote (the title, the branch name) is filled in quotes, so it reads as a quoted value
    /// inside the owner's sentence, never as part of the instruction (M3).
    /// `{{skill:name}}` becomes `skill(name)`, the agent's own instruction to use that skill (D106); without a
    /// renderer it says to use the skill by name.
    public static func fill(_ body: String, context: String, values: Values, skill: ((String) -> String)? = nil) -> String {
        let safe: (String, Int) -> String = { value, limit in
            let clean = UIFormat.untrustedDisplay(value).replacingOccurrences(of: "\n", with: " ")
            return clean.count > limit ? String(clean.prefix(limit - 1)) + "…" : clean
        }
        let quoted: (String) -> String = { value in
            value.isEmpty ? "" : "“" + value.replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"") + "”"
        }
        let links = values.commentURLs.prefix(maxCommentURLs).map { safe($0, 500) }.filter { !$0.isEmpty }
        let filled: [String: String] = [
            "context": context,
            "title": quoted(safe(values.title, 200)),
            "url": safe(values.url, 500),
            "branch": quoted(safe(values.branch, 200)),
            "number": safe(values.number, 20),
            "comment_url": links.first ?? "",
            "comment_urls": links.map { "- " + $0 }.joined(separator: "\n"),
        ]
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let renderSkill = skill ?? { "Use the “\($0)” skill." }
        // Variables and skills in one pass, in order: a filled value is never read again.
        let replacements: [(range: NSRange, value: String?)] = (tokens(in: trimmed).map { ($0.range, filled[$0.name]) }
            + skillTokens(in: trimmed).map { ($0.range, renderSkill($0.name)) }).sorted { $0.range.location < $1.range.location }
        var output = ""
        var cursor = trimmed.startIndex
        for replacement in replacements {
            guard let range = Range(replacement.range, in: trimmed), let value = replacement.value, range.lowerBound >= cursor else { continue }
            output += trimmed[cursor..<range.lowerBound]
            output += value
            cursor = range.upperBound
        }
        output += trimmed[cursor...]
        return output
    }

    /// Whether `body` writes `{{context}}`.
    public static func placesContext(_ body: String) -> Bool {
        tokens(in: body).contains { $0.name == "context" }
    }

    /// Whether `body` says which pull request it is about: the context, or a link or number of its own.
    public static func locatesChangeRequest(_ body: String) -> Bool {
        tokens(in: body).contains { ["context", "url", "number", "comment_url", "comment_urls"].contains($0.name) }
    }

    /// A `{{name}}` written in a prompt, with its UTF-16 range (for `NSString` / `NSTextView`).
    public struct Token: Sendable, Hashable {
        public var name: String
        public var range: NSRange
        /// nil when MergeCue does not know the name (it is sent as written).
        public var variable: PromptVariable? { PromptTemplate.variable(named: name) }
    }

    /// Every `{{name}}` in `text`, in order (names are letters, digits and `_`).
    public static func tokens(in text: String) -> [Token] {
        let units = Array(text.utf16)
        let open = UInt16(UInt8(ascii: "{")), close = UInt16(UInt8(ascii: "}"))
        var tokens: [Token] = []
        var index = 0
        while index + 1 < units.count {
            guard units[index] == open, units[index + 1] == open else { index += 1; continue }
            var end = index + 2
            while end < units.count, isNameUnit(units[end]) { end += 1 }
            if end > index + 2, end + 1 < units.count, units[end] == close, units[end + 1] == close {
                let nameRange = NSRange(location: index + 2, length: end - index - 2)
                tokens.append(Token(name: (text as NSString).substring(with: nameRange), range: NSRange(location: index, length: end + 2 - index)))
                index = end + 2
            } else {
                index += 1
            }
        }
        return tokens
    }

    /// Letters, digits and `_`: what a variable's name is made of.
    static func isNameUnit(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F: true
        default: false
        }
    }
}
