import Foundation

/// How much a review finding matters (D101).
public enum FindingSeverity: String, Codable, Sendable, CaseIterable, Hashable {
    case blocking, suggestion, nit, question

    public var displayName: String {
        switch self {
        case .blocking: "Blocking"
        case .suggestion: "Suggestion"
        case .nit: "Nit"
        case .question: "Question"
        }
    }
}

/// Where a finding stands: a draft until the owner posts or discards it.
public enum FindingStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case draft, posted, discarded
}

/// One finding as an agent (MCP `submit_review_findings`) or the owner's paste ("Paste findings") hands it over:
/// a comment on a line of the new side of the pull request's diff. Untrusted until `ReviewFindingsValidator`
/// accepted it, and the body stays the agent's text (untrusted data) after that.
public struct ReviewFindingInput: Codable, Sendable, Hashable {
    /// Path of the file in the pull request's diff (its new path).
    public var file: String
    /// Line number on the new side of the diff.
    public var line: Int
    public var severity: FindingSeverity
    public var body: String

    public init(file: String, line: Int, severity: FindingSeverity, body: String) {
        self.file = file
        self.line = line
        self.severity = severity
        self.body = body
    }
}

/// A validated finding stored on a review task: a draft inline comment the owner can edit, discard or post through
/// the review gate (D101). `body` is the agent's text (sanitized and redacted, still untrusted: show it as plain text).
public struct ReviewFinding: Codable, Sendable, Hashable, Identifiable {
    /// `fnd_` + 10 hex characters, unique within its task.
    public var id: String
    public var path: String
    public var line: Int
    public var severity: FindingSeverity
    /// The agent's text, invisible characters removed and secrets redacted. Untrusted.
    public var body: String
    /// The owner's edit; posted instead of `body` when set.
    public var editedBody: String?
    public var status: FindingStatus
    /// Head commit of the diff the finding was checked against (its line numbers belong to it).
    public var headSHA: String?
    /// A few diff rows ending at the finding's line, with their hunk header, for code context.
    public var diffHunk: String?
    /// The row's old-side line when it is unchanged context (nil for an added row); GitLab needs it.
    public var oldLine: Int?
    /// The file's path before a rename (nil when it kept its path).
    public var oldPath: String?
    /// `agent` (MCP) or `user` (pasted by the owner).
    public var reportedBy: TransitionActor
    public var createdAt: Date
    public var postedAt: Date?
    /// The provider's id of the posted comment.
    public var postedCommentID: String?
    public var postedURL: URL?

    public init(
        id: String,
        path: String,
        line: Int,
        severity: FindingSeverity,
        body: String,
        editedBody: String? = nil,
        status: FindingStatus = .draft,
        headSHA: String? = nil,
        diffHunk: String? = nil,
        oldLine: Int? = nil,
        oldPath: String? = nil,
        reportedBy: TransitionActor,
        createdAt: Date,
        postedAt: Date? = nil,
        postedCommentID: String? = nil,
        postedURL: URL? = nil
    ) {
        self.id = id
        self.path = path
        self.line = line
        self.severity = severity
        self.body = body
        self.editedBody = editedBody
        self.status = status
        self.headSHA = headSHA
        self.diffHunk = diffHunk
        self.oldLine = oldLine
        self.oldPath = oldPath
        self.reportedBy = reportedBy
        self.createdAt = createdAt
        self.postedAt = postedAt
        self.postedCommentID = postedCommentID
        self.postedURL = postedURL
    }

    /// The text that is posted: the owner's edit, else the agent's body.
    public var text: String { editedBody ?? body }

    public var isDraft: Bool { status == .draft }

    /// The finding's place in the diff, as a line comment anchor (new side).
    public var anchor: DiffAnchor {
        DiffAnchor(path: path, line: line, side: .new, commitSHA: headSHA, diffHunk: diffHunk)
    }

    /// "Sources/Retry.swift:12".
    public var location: String { "\(path):\(line)" }

    /// A stable id for the finding at `index` of one submission.
    public static func makeID(taskID: TaskID, submission: Int, index: Int, input: ReviewFindingInput) -> String {
        "fnd_" + ContentDigest.sha256Hex("\(taskID.rawValue)|\(submission)|\(index)|\(input.file)|\(input.line)|\(input.body)").prefix(10)
    }
}

/// Bounds of a findings submission (MCP and paste alike).
public enum ReviewFindingLimits {
    public static let maxFindings = 50
    /// Unicode scalars per body.
    public static let maxBodyLength = 4_000
    public static let maxPathLength = 1_024
    public static let lineRange = 1...10_000_000
    public static let maxSummaryLength = 4_000
}

/// Why a submission of findings was refused: every problem found, one line each, numbered as the input.
public struct ReviewFindingsError: Error, Sendable, Hashable, LocalizedError {
    public var problems: [String]

    public init(problems: [String]) {
        self.problems = problems
    }

    public var errorDescription: String? {
        let shown = problems.prefix(8)
        let more = problems.count > shown.count ? " (and \(problems.count - shown.count) more)" : ""
        return "The findings were not accepted: " + shown.joined(separator: " ") + more
    }
}

/// Checks findings against the pull request's diff: every file must be in the diff and every line on the new side
/// of one of its hunks. Bounded in count and size. Pure; the engine stores the result.
public enum ReviewFindingsValidator {
    /// One accepted finding: the input with the normalized path, plus the hunk rows ending at its line.
    public struct Accepted: Sendable, Hashable {
        public var input: ReviewFindingInput
        public var diffHunk: String?
        /// The row's old-side line when it is unchanged context (nil for an added row).
        public var oldLine: Int?
        /// The file's path before a rename.
        public var oldPath: String?

        public init(input: ReviewFindingInput, diffHunk: String?, oldLine: Int? = nil, oldPath: String? = nil) {
            self.input = input
            self.diffHunk = diffHunk
            self.oldLine = oldLine
            self.oldPath = oldPath
        }
    }

    /// Validates `inputs` against `diff`. Exact duplicates (same file, line and body) are kept once. Throws with
    /// every problem when any finding is invalid (nothing is partially accepted).
    public static func validate(_ inputs: [ReviewFindingInput], against diff: UnifiedDiffIndex, diffTruncated: Bool = false) throws(ReviewFindingsError) -> [Accepted] {
        var problems: [String] = []
        if inputs.count > ReviewFindingLimits.maxFindings {
            throw ReviewFindingsError(problems: ["Send at most \(ReviewFindingLimits.maxFindings) findings (got \(inputs.count)); keep the most important ones."])
        }
        var accepted: [Accepted] = []
        var seen = Set<String>()
        for (index, input) in inputs.enumerated() {
            let field = "findings[\(index)]"
            let path = normalizedPath(input.file)
            let body = input.body.trimmingCharacters(in: .whitespacesAndNewlines)
            var ok = true
            if path.isEmpty {
                problems.append("\(field).file is empty.")
                ok = false
            } else if path.unicodeScalars.count > ReviewFindingLimits.maxPathLength {
                problems.append("\(field).file is longer than \(ReviewFindingLimits.maxPathLength) characters.")
                ok = false
            }
            if !ReviewFindingLimits.lineRange.contains(input.line) {
                problems.append("\(field).line must be a line number of at least 1 (got \(input.line)).")
                ok = false
            }
            if body.isEmpty {
                problems.append("\(field).body is empty.")
                ok = false
            } else if body.unicodeScalars.count > ReviewFindingLimits.maxBodyLength {
                problems.append("\(field).body is longer than \(ReviewFindingLimits.maxBodyLength) characters.")
                ok = false
            }
            guard ok else { continue }
            guard let file = diff.file(path) else {
                let known = diff.paths.prefix(5).joined(separator: ", ")
                let hint = diffTruncated ? " The diff MergeCue read was cut short, so files near its end can't be checked." : ""
                problems.append("\(field).file '\(String(path.prefix(200)))' is not in the pull request's diff (files include: \(known.isEmpty ? "none" : known)).\(hint)")
                continue
            }
            guard file.newLines.contains(input.line) else {
                let ranges = file.hunkRanges.prefix(6).map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
                problems.append("\(field).line \(input.line) of '\(String(path.prefix(200)))' is not on the new side of a changed hunk (lines shown in the diff: \(ranges.isEmpty ? "none" : ranges.joined(separator: ", "))).")
                continue
            }
            let key = "\(file.path)|\(input.line)|\(body)"
            guard seen.insert(key).inserted else { continue }
            let row = diff.row(path: file.path, line: input.line)
            accepted.append(Accepted(
                input: ReviewFindingInput(file: file.path, line: input.line, severity: input.severity, body: body),
                diffHunk: diff.hunkExcerpt(path: file.path, line: input.line),
                oldLine: row?.kind == .context ? row?.oldLine : nil,
                oldPath: file.oldPath.flatMap { $0 == file.path ? nil : $0 }
            ))
        }
        if !problems.isEmpty { throw ReviewFindingsError(problems: problems) }
        return accepted
    }

    /// Trims whitespace and leading `./` (a leading `a/` or `b/` diff prefix is resolved by `UnifiedDiffIndex.file`).
    public static func normalizedPath(_ path: String) -> String {
        var value = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("./") { value.removeFirst(2) }
        return value
    }
}
