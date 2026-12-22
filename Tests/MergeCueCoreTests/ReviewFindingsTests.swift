import Foundation
@testable import MergeCueCore
import Testing

/// Review findings (D101): the diff index, the validator, the pasted findings block and the owner's pasted answer.
@Suite("Review findings")
struct ReviewFindingsTests {
    static let diff = """
        diff --git a/Sources/Retry.swift b/Sources/Retry.swift
        index 1111111..2222222 100644
        --- a/Sources/Retry.swift
        +++ b/Sources/Retry.swift
        @@ -10,6 +10,7 @@ struct Retry {
             let attempts: Int
             let delay: Double
        --- removed comment that looks like a header
        +    let jitter: Double
        +    let cap: Double
             func next() -> Double {
                 delay * 2
             }
        @@ -40,3 +42,3 @@ extension Retry {
             static let none = Retry()
        -    static let once = Retry(1)
        +    static let once = Retry(attempts: 1)
             static let twice = Retry(2)
        \\ No newline at end of file
        diff --git a/Old/Name.swift b/New/Name.swift
        similarity index 90%
        rename from Old/Name.swift
        rename to New/Name.swift
        --- a/Old/Name.swift
        +++ b/New/Name.swift
        @@ -1,2 +1,2 @@
         import Foundation
        -let name = "old"
        +let name = "new"
        diff --git a/Gone.swift b/Gone.swift
        deleted file mode 100644
        --- a/Gone.swift
        +++ /dev/null
        @@ -1,1 +0,0 @@
        -let gone = true

        """

    // MARK: Diff index

    @Test func indexesNewSideLinesPerFile() throws {
        let index = UnifiedDiffIndex(Self.diff)
        #expect(index.paths == ["Sources/Retry.swift", "New/Name.swift", "Gone.swift"])
        let retry = try #require(index.file("Sources/Retry.swift"))
        #expect(retry.hunks.count == 2)
        // Context 10, 11, added 12, 13, context 14, 15, 16; second hunk 42, 43 (added), 44.
        #expect(retry.newLines == [10, 11, 12, 13, 14, 15, 16, 42, 43, 44])
        #expect(retry.hunkRanges == [10...16, 42...44])
        // The removed row that starts with "--" stayed a row, not a file header.
        #expect(retry.hunks[0].rows.contains { $0.kind == .removed && $0.text.hasPrefix("-- removed") })
        let renamed = try #require(index.file("New/Name.swift"))
        #expect(renamed.oldPath == "Old/Name.swift")
        #expect(renamed.newLines == [1, 2])
        let gone = try #require(index.file("Gone.swift"))
        #expect(gone.isDeleted && gone.newLines.isEmpty)
        #expect(index.contains(path: "b/Sources/Retry.swift", line: 12), "a leading b/ is tolerated")
        #expect(!index.contains(path: "Sources/Retry.swift", line: 41))
    }

    @Test func rowsKnowTheirOldLine() throws {
        let index = UnifiedDiffIndex(Self.diff)
        #expect(index.row(path: "Sources/Retry.swift", line: 10)?.oldLine == 10)
        #expect(index.row(path: "Sources/Retry.swift", line: 14)?.oldLine == 13)
        #expect(index.row(path: "Sources/Retry.swift", line: 12)?.kind == .added)
        #expect(index.row(path: "Sources/Retry.swift", line: 99) == nil)
    }

    @Test func hunkExcerptEndsAtTheLineAndNumbersFromItsFirstRow() throws {
        let index = UnifiedDiffIndex(Self.diff)
        let excerpt = try #require(index.hunkExcerpt(path: "Sources/Retry.swift", line: 13, before: 2))
        let lines = excerpt.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Counts match the rows (S2-H1), so a reader that follows hunk counts reads every row.
        #expect(lines.first == "@@ -12,1 +12,2 @@")
        #expect(lines.last == "+    let cap: Double")
        // Re-reading the excerpt as it is puts line 13 on the last row.
        #expect(UnifiedDiffIndex("--- a/x\n+++ b/x\n" + excerpt).contains(path: "x", line: 13))
        #expect(index.hunkExcerpt(path: "Gone.swift", line: 1) == nil)
    }

    @Test func crlfDiffSplitsPerLine() {
        let index = UnifiedDiffIndex("--- a/w.txt\r\n+++ b/w.txt\r\n@@ -1,2 +1,2 @@\r\n one\r\n-two\r\n+TWO\r\n")
        #expect(index.paths == ["w.txt"])
        #expect(index.files.first?.additions == 1)
        #expect(index.files.first?.deletions == 1)
        #expect(index.row(path: "w.txt", line: 2)?.text == "TWO")
    }

    @Test func plainDiffWithoutGitHeaders() {
        let index = UnifiedDiffIndex("--- a/README.md\n+++ b/README.md\n@@ -1 +1,2 @@\n Title\n+More\n")
        #expect(index.paths == ["README.md"])
        #expect(index.contains(path: "README.md", line: 2))
    }

    // MARK: Validator

    static func input(_ file: String, _ line: Int, _ body: String = "Check this.", _ severity: FindingSeverity = .suggestion) -> ReviewFindingInput {
        ReviewFindingInput(file: file, line: line, severity: severity, body: body)
    }

    @Test func acceptsLinesOnTheNewSideAndKeepsTheirContext() throws {
        let index = UnifiedDiffIndex(Self.diff)
        let accepted = try ReviewFindingsValidator.validate([
            Self.input("./Sources/Retry.swift", 12, "  Jitter should be bounded.  ", .blocking),
            Self.input("New/Name.swift", 1),
            Self.input("Sources/Retry.swift", 12, "Jitter should be bounded.", .nit),  // exact duplicate (after trimming): kept once
        ], against: index)
        #expect(accepted.count == 2)
        #expect(accepted[0].input == Self.input("Sources/Retry.swift", 12, "Jitter should be bounded.", .blocking))
        #expect(accepted[0].diffHunk?.hasSuffix("+    let jitter: Double") == true)
        #expect(accepted[0].oldLine == nil, "an added row has no old line")
        #expect(accepted[1].oldLine == 1, "an unchanged row keeps its old line")
        #expect(accepted[1].oldPath == "Old/Name.swift")
    }

    @Test func rejectsEveryProblemAtOnce() {
        let index = UnifiedDiffIndex(Self.diff)
        do {
            _ = try ReviewFindingsValidator.validate([
                Self.input("Sources/Unknown.swift", 3),
                Self.input("Sources/Retry.swift", 30),
                Self.input("Gone.swift", 1),
                Self.input("Sources/Retry.swift", 0),
                Self.input("", 1),
                Self.input("Sources/Retry.swift", 12, "   "),
                Self.input("Sources/Retry.swift", 12, String(repeating: "x", count: ReviewFindingLimits.maxBodyLength + 1)),
            ], against: index, diffTruncated: true)
            Issue.record("expected a rejection")
        } catch {
            #expect(error.problems.count == 7)
            #expect(error.problems[0].contains("'Sources/Unknown.swift' is not in the pull request's diff"))
            #expect(error.problems[0].contains("cut short"))
            #expect(error.problems[1].contains("line 30") && error.problems[1].contains("10-16, 42-44"))
            #expect(error.problems[2].contains("not on the new side"))
            #expect(error.problems[3].contains("findings[3].line"))
            #expect(error.problems[4].contains("findings[4].file is empty"))
            #expect(error.problems[5].contains("findings[5].body is empty"))
            #expect(error.problems[6].contains("longer than"))
            #expect(error.errorDescription?.contains("(and 0 more)") == false)
        }
    }

    @Test func boundsTheCount() throws {
        let index = UnifiedDiffIndex(Self.diff)
        let many = Array(repeating: Self.input("Sources/Retry.swift", 12), count: ReviewFindingLimits.maxFindings + 1)
        #expect(throws: ReviewFindingsError.self) { try ReviewFindingsValidator.validate(many, against: index) }
        #expect(try ReviewFindingsValidator.validate([], against: index).isEmpty, "no findings is a valid review")
    }

    @Test func findingIDsAreStableAndDistinct() {
        let id = TaskID(rawValue: "mc_abc123")!
        let first = ReviewFinding.makeID(taskID: id, submission: 3, index: 0, input: Self.input("a", 1))
        #expect(first == ReviewFinding.makeID(taskID: id, submission: 3, index: 0, input: Self.input("a", 1)))
        #expect(first != ReviewFinding.makeID(taskID: id, submission: 3, index: 1, input: Self.input("a", 1)))
        #expect(first.hasPrefix("fnd_") && first.count == 14)
    }

    @Test func tasksStoredBeforeFindingsDecodeWithNone() throws {
        let task = MCTask(
            id: TaskID(rawValue: "mc_abc123")!, type: .review, createdAt: Date(timeIntervalSince1970: 0),
            origin: TaskOrigin(changeRequest: ChangeRequestKey(repo: RepoKey(account: AccountKey(kind: .github, host: "github.com", remoteUserID: "1"), remoteRepoID: "r"), remoteID: "c", number: 1),
                               changeRequestRef: ChangeRequestRef(kind: .github, host: "github.com", repoFullPath: "a/b", number: 1),
                               title: "T", webURL: URL(string: "https://github.com/a/b/pull/1")!),
            trigger: TaskTriggerSnapshot(capturedAt: Date(timeIntervalSince1970: 0), sourceBranch: "f", targetBranch: "main"),
            findings: [ReviewFinding(id: "fnd_0123456789", path: "a.swift", line: 3, severity: .nit, body: "x", reportedBy: .agent,
                                     createdAt: Date(timeIntervalSince1970: 0))]
        )
        let data = try JSONEncoder().encode(task)
        #expect(try JSONDecoder().decode(MCTask.self, from: data).findings == task.findings)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["findings"] = nil
        let legacy = try JSONDecoder().decode(MCTask.self, from: try JSONSerialization.data(withJSONObject: object))
        #expect(legacy.findings.isEmpty)
        #expect(!TaskType.review.isCodeTask && !TaskType.itemTaskTypes.contains(.review))
        #expect(RemoteActionKind.postReviewComment.requiredCapability == .createReviewComment)
        #expect(Capability.createReviewComment.isWrite)
    }

    // MARK: Pasted findings block

    @Test func readsTheLastFencedBlockAmidOtherText() throws {
        let answer = """
            I reviewed the change. Earlier I drafted this:
            ```json
            {"findings": [{"file": "a.swift", "line": 1, "severity": "nit", "body": "old"}]}
            ```
            Final findings:
            ```json
            {"summary": "Mostly fine.",
             "findings": [{"file": "Sources/Retry.swift", "line": 12, "severity": "blocking", "body": "Unbounded jitter."},
                          {"file": "New/Name.swift", "line": 2, "severity": "question", "body": "Why rename?"}]}
            ```
            Let me know if you want more.
            """
        let parsed = try ReviewFindingsBlock.parse(answer)
        #expect(parsed.summary == "Mostly fine.")
        #expect(parsed.findings == [
            ReviewFindingInput(file: "Sources/Retry.swift", line: 12, severity: .blocking, body: "Unbounded jitter."),
            ReviewFindingInput(file: "New/Name.swift", line: 2, severity: .question, body: "Why rename?"),
        ])
    }

    @Test func readsABareObjectAndAnEmptyList() throws {
        let parsed = try ReviewFindingsBlock.parse("Looks good to me. {\"summary\": \"No issues {really}.\", \"findings\": []} Done.")
        #expect(parsed.findings.isEmpty)
        #expect(parsed.summary == "No issues {really}.")
    }

    @Test func isStrictAboutTheSchema() {
        func schemaError(_ json: String) -> ReviewFindingsBlock.ParseError? {
            do { _ = try ReviewFindingsBlock.parse("```json\n\(json)\n```"); return nil } catch { return error }
        }
        let item = #""file": "a.swift", "line": 1, "severity": "nit", "body": "x""#
        #expect(schemaError(#"{"findings": [{\#(item), "extra": 1}]}"#) == .schema("findings[0] has an unexpected key \"extra\" (allowed: file, line, severity, body)."))
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": 1, "severity": "nit"}]}"#) == .schema("findings[0] is missing \"body\"."))
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": 1.5, "severity": "nit", "body": "x"}]}"#) == .schema("findings[0].line must be a whole number."))
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": "1", "severity": "nit", "body": "x"}]}"#) == .schema("findings[0].line must be a whole number."))
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": true, "severity": "nit", "body": "x"}]}"#) == .schema("findings[0].line must be a whole number."))
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": 1, "severity": "major", "body": "x"}]}"#) == .schema("findings[0].severity must be one of blocking, suggestion, nit or question."))
        #expect(schemaError(#"{"findings": {"file": "a.swift"}}"#) == .schema("\"findings\" must be a list."))
        #expect(schemaError(#"{"findings": [], "verdict": "ok"}"#) == .schema("unexpected key \"verdict\" at the top level; only \"summary\" and \"findings\" are allowed."))
        #expect(schemaError(#"{"findings": [], "summary": 3}"#) == .schema("\"summary\" must be a string."))
        #expect(schemaError(#"{"findings": [1]}"#) == .schema("findings[0] must be an object."))
        #expect(schemaError(#"{"findings": [{\#(item)}]}"#) == nil)
        #expect(schemaError(#"{"findings": [{"file": "a.swift", "line": 2.0, "severity": "nit", "body": "x"}]}"#) == nil, "2.0 is a whole number")
    }

    @Test func explainsAMissingOrBrokenBlock() {
        #expect(throws: ReviewFindingsBlock.ParseError.noBlock) { try ReviewFindingsBlock.parse("The change looks good.") }
        #expect(throws: ReviewFindingsBlock.ParseError.invalidJSON) {
            try ReviewFindingsBlock.parse("```json\n{\"findings\": [{\"file\": \"a\",}]\n```")
        }
        #expect(ReviewFindingsBlock.ParseError.noBlock.errorDescription?.contains("\u{2014}") == false)
    }

    // MARK: Pasted answer

    @Test func splitsTheReplyFromAFencedPatch() {
        let answer = PastedAgentAnswer.split("""
            I changed the retry policy.

            ```diff
            diff --git a/Sources/Retry.swift b/Sources/Retry.swift
            --- a/Sources/Retry.swift
            +++ b/Sources/Retry.swift
            @@ -1 +1 @@
            -let a = 1
            +let a = 2
            ```

            Reply:
            Thanks, fixed in the retry policy.
            """)
        #expect(answer.reply == "Thanks, fixed in the retry policy.")
        #expect(answer.patch?.hasPrefix("diff --git a/Sources/Retry.swift") == true)
        #expect(answer.patch?.hasSuffix("+let a = 2\n") == true)
    }

    @Test func splitsABareDiffAndKeepsOtherCodeInTheReply() {
        let answer = PastedAgentAnswer.split("""
            **Reply:** Done, see `retry()`.
            ```swift
            let x = 1
            ```
            diff --git a/a.swift b/a.swift
            --- a/a.swift
            +++ b/a.swift
            @@ -1 +1 @@
            -1
            +2
            """)
        #expect(answer.reply.hasPrefix("Done, see `retry()`."))
        #expect(answer.reply.contains("let x = 1"), "a non-diff code block stays in the reply")
        #expect(answer.patch?.hasPrefix("diff --git a/a.swift b/a.swift") == true)
        let plain = PastedAgentAnswer.split("  Just a reply.  ")
        #expect(plain == PastedAgentAnswer(reply: "Just a reply.", patch: nil))
    }
}
