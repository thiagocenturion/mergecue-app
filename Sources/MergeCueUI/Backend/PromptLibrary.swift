import Foundation

/// What a prompt is for (D77). Each scenario has MergeCue's own prompt and any number of the owner's.
public nonisolated enum PromptScenario: String, Sendable, Hashable, Codable, CaseIterable, Identifiable {
    /// Review with AI on someone else's pull request.
    case review
    /// Your own pull request's feedback: tasks (Fix now) and a thread's "Address with AI".
    case address
    /// A thread's "Write tests with AI" on your own pull request.
    case tests

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .review: "Review others' pull requests"
        case .address: "Address feedback on yours"
        case .tests: "Write tests for yours"
        }
    }

    public var symbol: String {
        switch self {
        case .review: "eye"
        case .address: "sparkles"
        case .tests: "checkmark.shield"
        }
    }
}

/// One of the owner's own prompts (D77). Its text replaces MergeCue's instructions; MergeCue still says which pull
/// request, task or thread it is about, before the text or where it says `{{context}}`.
public nonisolated struct SavedPrompt: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var scenario: PromptScenario
    public var name: String
    public var body: String
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, scenario: PromptScenario, name: String, body: String, updatedAt: Date) {
        self.id = id
        self.scenario = scenario
        self.name = name
        self.body = body
        self.updatedAt = updatedAt
    }
}

/// The owner's prompts and which one each scenario starts with (D77): the pinned one when set, else the last one
/// used, created or edited, else MergeCue's own.
public nonisolated struct PromptLibrary: Sendable, Hashable, Codable {
    public var prompts: [SavedPrompt]
    /// Scenario → the prompt id last used there (absent or `defaultID`: MergeCue's own).
    public var lastUsed: [String: String]
    /// Scenario → the prompt id always used there ("Always use this prompt").
    public var pinned: [String: String]

    /// Stands for MergeCue's own prompt in `lastUsed` and `pinned`.
    public static let defaultID = "mergecue-default"
    static let maxNameLength = 60
    static let maxBodyLength = 8_000

    public init(prompts: [SavedPrompt] = [], lastUsed: [String: String] = [:], pinned: [String: String] = [:]) {
        self.prompts = prompts
        self.lastUsed = lastUsed
        self.pinned = pinned
    }

    public func prompts(for scenario: PromptScenario) -> [SavedPrompt] {
        prompts.filter { $0.scenario == scenario }.sorted { ($0.name.localizedLowercase, $0.id) < ($1.name.localizedLowercase, $1.id) }
    }

    public func prompt(_ id: String?) -> SavedPrompt? {
        guard let id else { return nil }
        return prompts.first { $0.id == id }
    }

    /// The prompt a scenario starts with; nil is MergeCue's own.
    public func selected(for scenario: PromptScenario) -> SavedPrompt? {
        for id in [pinned[scenario.rawValue], lastUsed[scenario.rawValue]].compactMap({ $0 }) {
            if id == Self.defaultID { return nil }
            if let prompt = prompt(id), prompt.scenario == scenario { return prompt }
        }
        return nil
    }

    /// The scenario's pinned prompt id (`defaultID` for MergeCue's own), if any.
    public func pinnedID(for scenario: PromptScenario) -> String? { pinned[scenario.rawValue] }

    /// Picks a prompt (nil: MergeCue's own) as the scenario's latest.
    public mutating func use(_ id: String?, for scenario: PromptScenario) {
        lastUsed[scenario.rawValue] = id ?? Self.defaultID
    }

    /// Always start the scenario with this prompt (nil id: MergeCue's own), or stop pinning (`pin: false`).
    public mutating func pin(_ id: String?, for scenario: PromptScenario, _ pin: Bool) {
        pinned[scenario.rawValue] = pin ? (id ?? Self.defaultID) : nil
    }

    /// Adds or replaces a prompt (name and text trimmed and capped) and makes it the scenario's latest.
    @discardableResult
    public mutating func save(_ prompt: SavedPrompt) -> SavedPrompt {
        var clean = prompt
        let name = prompt.name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        clean.name = name.isEmpty ? "My prompt" : String(name.prefix(Self.maxNameLength))
        clean.body = String(prompt.body.replacingOccurrences(of: "\u{0}", with: "").prefix(Self.maxBodyLength))
        if let index = prompts.firstIndex(where: { $0.id == clean.id }) {
            // Moving it to another scenario leaves the old scenario's latest and pin behind.
            let old = prompts[index].scenario
            if old != clean.scenario { forget(clean.id, in: old) }
            prompts[index] = clean
        } else {
            prompts.append(clean)
        }
        use(clean.id, for: clean.scenario)
        return clean
    }

    public mutating func delete(_ id: String) {
        guard let prompt = prompt(id) else { return }
        prompts.removeAll { $0.id == id }
        forget(id, in: prompt.scenario)
    }

    private mutating func forget(_ id: String, in scenario: PromptScenario) {
        if lastUsed[scenario.rawValue] == id { lastUsed[scenario.rawValue] = nil }
        if pinned[scenario.rawValue] == id { pinned[scenario.rawValue] = nil }
    }
}

/// Fills an owner's prompt (D77). The text is the owner's, so it is instructions; the values put into it come from
/// the provider and are made safe for display (`UIFormat.untrustedDisplay`) and bounded.
public nonisolated enum PromptTemplate {
    /// The placeholders a prompt may use, with what they become (shown in the editor).
    public static let placeholders: [(token: String, meaning: String)] = [
        ("{{context}}", "which pull request, task or thread it is, as MergeCue writes it"),
        ("{{title}}", "the pull request's title"),
        ("{{url}}", "its link"),
        ("{{branch}}", "its source branch"),
        ("{{number}}", "its number, like #42"),
    ]

    public struct Values: Sendable, Hashable {
        public var title: String
        public var url: String
        public var branch: String
        public var number: String

        public init(title: String, url: String, branch: String, number: String) {
            self.title = title
            self.url = url
            self.branch = branch
            self.number = number
        }
    }

    /// The owner's text with the placeholders filled. Without `{{context}}`, the context comes first.
    public static func fill(_ body: String, context: String, values: Values) -> String {
        var text = body
        let safe: (String, Int) -> String = { value, limit in
            let clean = UIFormat.untrustedDisplay(value).replacingOccurrences(of: "\n", with: " ")
            return clean.count > limit ? String(clean.prefix(limit - 1)) + "…" : clean
        }
        text = text.replacingOccurrences(of: "{{title}}", with: safe(values.title, 200))
        text = text.replacingOccurrences(of: "{{url}}", with: safe(values.url, 500))
        text = text.replacingOccurrences(of: "{{branch}}", with: safe(values.branch, 200))
        text = text.replacingOccurrences(of: "{{number}}", with: safe(values.number, 20))
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("{{context}}") {
            return trimmed.replacingOccurrences(of: "{{context}}", with: context)
        }
        return context.isEmpty ? trimmed : context + "\n\n" + trimmed
    }
}
