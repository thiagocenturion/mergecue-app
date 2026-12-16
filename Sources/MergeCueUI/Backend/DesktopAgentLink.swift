import AgentHandoff
import Foundation

/// Where "Open in <agent>" starts the agent (D71): the CLI in a new Terminal window (D61), or the agent's desktop
/// app through its documented link, with the prompt filled in (the owner presses Return there).
public nonisolated enum AgentOpenTarget: String, Sendable, Hashable, Codable, CaseIterable {
    case terminal
    case desktopApp = "desktop_app"
}

/// The links that open an agent's desktop app with a prompt and a folder (D71). Pure, so tests pin them.
///
/// - Claude desktop (Code tab): `claude://code/new?q=<prompt>&folder=<absolute path>`. Claude asks the owner to
///   confirm the folder each time; it cuts the prompt off at about 14,000 characters; only the first `folder` counts.
///   https://support.claude.com/en/articles/14729294-open-claude-desktop-with-a-link
/// - Codex desktop: `codex://new?prompt=<prompt>&path=<absolute dir>` (no documented length limit).
///   https://learn.chatgpt.com/docs/reference/commands
public nonisolated enum DesktopAgentLink {
    public enum Failure: Error, Equatable, Sendable {
        /// The prompt is longer than the app takes through a link: copy it instead.
        case promptTooLong(length: Int, limit: Int)
        case invalidURL
    }

    /// The URL scheme the agent's desktop app registers.
    public static func scheme(for kind: AgentKind) -> String {
        switch kind {
        case .claudeCode: "claude"
        case .codex: "codex"
        }
    }

    /// The longest prompt the app accepts through a link, or nil when none is documented.
    public static func maxPromptCharacters(for kind: AgentKind) -> Int? {
        switch kind {
        case .claudeCode: 14_000
        case .codex: nil
        }
    }

    /// True when `prompt` fits the app's link limit.
    public static func fits(_ prompt: String, for kind: AgentKind) -> Bool {
        maxPromptCharacters(for: kind).map { prompt.count <= $0 } ?? true
    }

    /// The link that opens `kind`'s desktop app on `folder` with `prompt` filled in. Every value is percent-encoded
    /// (only RFC 3986 unreserved characters stay as they are).
    public static func url(for kind: AgentKind, prompt: String, folder: String) throws(Failure) -> URL {
        if let limit = maxPromptCharacters(for: kind), prompt.count > limit {
            throw .promptTooLong(length: prompt.count, limit: limit)
        }
        let link = switch kind {
        case .claudeCode: "claude://code/new?q=\(encoded(prompt))&folder=\(encoded(folder))"
        case .codex: "codex://new?prompt=\(encoded(prompt))&path=\(encoded(folder))"
        }
        guard let url = URL(string: link) else { throw .invalidURL }
        return url
    }

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func encoded(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }
}

/// An agent's desktop app found on this Mac: the app that handles its link scheme.
public nonisolated struct DesktopAgentApp: Sendable, Hashable {
    public var kind: AgentKind
    public var appURL: URL

    /// "Claude", "ChatGPT": the app bundle's name.
    public var name: String { appURL.deletingPathExtension().lastPathComponent }
}
