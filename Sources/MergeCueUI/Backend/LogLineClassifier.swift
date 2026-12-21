import Foundation

/// Where a log excerpt came from, so its label says who produced it (B9).
public nonisolated enum LogSource: Sendable, Hashable {
    /// A provider CI run (GitHub Actions, GitLab CI, Bitbucket Pipelines).
    case ci
    /// Tests the agent ran in its worktree and reported through `report_tests`.
    case agentTests
    /// Tests MergeCue ran itself.
    case localTests

    /// The label above the excerpt.
    public var title: String {
        switch self {
        case .ci: "CI output (untrusted)"
        case .agentTests: "Test output, reported by the agent (untrusted)"
        case .localTests: "Test output, run by MergeCue"
        }
    }

    /// What VoiceOver calls the excerpt.
    public var accessibilityLabel: String {
        switch self {
        case .ci: "CI log excerpt"
        case .agentTests: "Test output reported by the agent"
        case .localTests: "Test output run by MergeCue"
        }
    }
}

/// Decides which log lines are painted as failures (B9). A count of zero ("with 0 failures", "failed: 0",
/// "0 errors") is a success line; only a non-zero count or a known failure marker is a failure.
public nonisolated enum LogLineClassifier {
    /// "0 failures", "2 failed", "1 error", "3 failing".
    private static let countFirst = try? NSRegularExpression(
        pattern: #"\b(\d+)\s+(?:unexpected\s+)?(failures?|failed|failing|errors?|issues?)\b"#, options: [.caseInsensitive])
    /// "failures: 0", "Failed=2", "errors: 1".
    private static let countLast = try? NSRegularExpression(
        pattern: #"\b(failures?|failed|failing|errors?)\s*[:=]\s*(\d+)\b"#, options: [.caseInsensitive])
    private static let markers = ["error", "fail", "panic", "fatal", "exception", "traceback", "✘", "✗", "❌"]

    public static func isFailure(_ line: String) -> Bool {
        let source = line as NSString
        let range = NSRange(location: 0, length: source.length)
        var counted: [(count: Int, range: NSRange)] = []
        for match in countFirst?.matches(in: line, range: range) ?? [] {
            if let count = Int(source.substring(with: match.range(at: 1))) { counted.append((count, match.range)) }
        }
        for match in countLast?.matches(in: line, range: range) ?? [] {
            if let count = Int(source.substring(with: match.range(at: 2))) { counted.append((count, match.range)) }
        }
        if counted.contains(where: { $0.count > 0 }) { return true }
        // Blank out every zero count (same length, so ranges stay valid), then look for a failure marker in the rest.
        let remainder = NSMutableString(string: source)
        for item in counted {
            remainder.replaceCharacters(in: item.range, with: String(repeating: " ", count: item.range.length))
        }
        let lower = (remainder as String).lowercased()
        return markers.contains { lower.contains($0) }
    }
}
