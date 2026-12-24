import MergeCueCore
import SwiftUI

/// A task's progress on an inbox card (D64): a four-step track (Created, In progress, Review, Done), then
/// "Done · mc_q8w2e5 · 2 h ago". The tooltip lists when each step was reached.
struct TaskProgressChip: View {
    let record: TaskRecord
    let now: Date

    enum Step: Int, CaseIterable {
        case created, working, review, done

        var title: String {
            switch self {
            case .created: "Created"
            case .working: "In progress"
            case .review: "Ready for review"
            case .done: "Done"
            }
        }
    }

    /// The step a state belongs to (problems stay on the step where they happened).
    static func step(_ state: TaskState) -> Step {
        switch state {
        case .waitingForAgent, .cancelled, .dismissed: .created
        case .working, .blocked, .failed, .stale: .working
        case .readyForReview, .approvedAction: .review
        case .done: .done
        }
    }

    /// When the task reached its current state.
    private var since: Date {
        record.activities.last { $0.toState == record.state }?.at ?? record.task.updatedAt
    }

    var body: some View {
        let color = TaskStateStyle.color(record)
        let current = Self.step(record.state)
        HStack(spacing: 7) {
            HStack(spacing: 2) {
                ForEach(Step.allCases, id: \.self) { step in
                    if step != .created {
                        Capsule()
                            .fill(step.rawValue <= current.rawValue ? color : color.opacity(0.25))
                            .frame(width: 6, height: 1.5)
                    }
                    Circle()
                        .fill(step.rawValue <= current.rawValue ? color : color.opacity(0.25))
                        .frame(width: 6, height: 6)
                }
            }
            if record.state == .done {
                Image(systemName: "checkmark")
                    .scaledFont(.system(size: 9.5, weight: .bold))
            }
            Text("\(TaskStateStyle.label(record)) · \(record.id.rawValue) · \(UIFormat.relative(from: since, now: now))")
                .lineLimit(1)
        }
        .scaledFont(.system(size: 11.5, weight: .medium))
        .foregroundStyle(TaskStateStyle.textColor(record))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.12)))
        .help(timeline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Task \(record.id.rawValue): \(TaskStateStyle.label(record)), \(UIFormat.spokenAge(from: since, now: now))")
    }

    /// "Created 7 Dec, 09:12" and one line per later step reached.
    private var timeline: String {
        var lines = ["\(Step.created.title) \(UIFormat.dateTime(record.task.createdAt))"]
        for step in [Step.working, .review, .done] where step.rawValue <= Self.step(record.state).rawValue {
            let reached = record.activities.first { $0.toState.map { Self.step($0) == step } ?? false }?.at
            if let reached { lines.append("\(step.title) \(UIFormat.dateTime(reached))") }
        }
        if record.state != .done, Self.step(record.state) != .review || record.state == .approvedAction {
            lines.append("Now: \(TaskStateStyle.label(record))")
        }
        return lines.joined(separator: "\n")
    }
}
