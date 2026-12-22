import Foundation
import MergeCueCore

/// How an agent hands its review findings back to MergeCue (D101), and how a Without MCP answer marks its reply
/// (D102). These sections sit in MergeCue's context, not in the instruction, so an owner's own prompt (D77, D90)
/// keeps them wherever it places `{{context}}`.
nonisolated extension AgentPrompts {
    /// With MCP: the review task's command (claim it with the handoff code), what to review, and how to hand back the
    /// findings (`submit_review_findings`).
    static func reviewTaskWithMCP(_ record: TaskRecord, snapshot: ChangeRequestSnapshot, focus: ReviewFocus, instruction: String? = nil) -> String {
        let summary = snapshot.summary
        let task = record.task
        return "Review MergeCue task \(task.id.rawValue)\(HandoffCode.promptFragment(task.handoffCode)): the "
            + "\(summary.providerKind.displayName) \(summary.providerKind.changeRequestNoun) \(summary.ref.description) by \(personLabel(summary.author)). "
            + "Use MergeCue MCP to claim the task and read its changes. Work only in the designated checkout. Stop before publishing anything.\n\n"
            + findingsViaMCP + "\n\n" + (instruction ?? reviewInstruction(focus))
    }

    /// With MCP: findings go back through `submit_review_findings`.
    static let findingsViaMCP = "When you're done, call submit_review_findings with your findings, most important first: each one a file "
        + "from the diff, a line on the new side of one of its hunks, a severity (blocking, suggestion, nit or question) and the comment. "
        + "Send an empty list when it looks good, with a one-line summary. MergeCue shows them to me as draft comments; nothing is posted."

    /// Without MCP: findings at the end of the answer as one strict JSON block the owner pastes into MergeCue.
    static let findingsBlockSection = "When you're done, end your answer with your findings in exactly this format, so I can paste "
        + "them into MergeCue: one JSON object, most important first, each finding a file from the diff, a line on the new side of one "
        + "of its hunks, a severity (blocking, suggestion, nit or question) and the comment. Use an empty findings list when it looks good.\n"
        + ReviewFindingsBlock.example

    /// Without MCP fixes and replies: the reply goes last, under a `Reply:` line, so the owner can paste the answer.
    /// For several review comments (D128): one numbered reply per comment, using the prompt's item numbers.
    static func replyNote(_ task: MCTask) -> String {
        let numbers = task.numberedThreads.map(\.number)
        guard numbers.count > 1 else { return replyMarkerNote }
        let list = numbers.dropLast().map(String.init).joined(separator: ", ") + " and \(numbers[numbers.count - 1])"
        return "End your answer with one reply per review comment (items \(list)), so I can paste them into MergeCue. Start each one on "
            + "its own line with the item's number, exactly like this:\n"
            + "Reply \(numbers[0]): what you changed, or your answer\n"
            + "Reply \(numbers[1]) (declined): why you disagree\n"
            + "Write (needs you) instead of (declined) when only I can answer, and say what you need from me."
    }

    static let replyMarkerNote = "If you write a reply to a reviewer, put it last, under a line that says \(PastedAgentAnswer.replyMarker)"
}
