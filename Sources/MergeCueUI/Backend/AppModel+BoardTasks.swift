import Foundation
import MergeCueCore

/// Tasks and failing checks on the board's cards and rows (D78).
extension AppModel {
    /// The change request's tasks that are still open (waiting, working, ready, blocked…), newest activity first.
    public func openTasks(for key: ChangeRequestKey) -> [TaskRecord] {
        tasks(for: key).filter { !$0.task.isTerminal }.sorted { ($0.task.updatedAt, $0.id.rawValue) > ($1.task.updatedAt, $1.id.rawValue) }
    }

    /// What the failing-checks button on your own open change request does, or nil when it has none.
    public func failingChecksAction(_ key: ChangeRequestKey) -> FailingChecksAction? {
        guard let snapshot = snapshot(key), snapshot.summary.state == .open, snapshot.aggregateCheckState == .failing,
              isOwnChangeRequest(key) else { return nil }
        guard aiEnabled else { return .showChecks }
        if let task = openTasks(for: key).first(where: { $0.task.type == .investigateCI }) { return .openTask(task.id) }
        if let item = ciFailedItem(key) { return .createTask(attentionID: item.id) }
        return .showChecks
    }

    /// Runs the failing-checks button (D78): opens the CI task already on it, else creates one from the CI-failed
    /// item exactly as the Inbox's "Investigate with AI" does (the task's handoff screen opens), else shows the checks.
    public func fixFailingChecks(_ key: ChangeRequestKey) async {
        switch failingChecksAction(key) {
        case .openTask(let id)?: showTask(id)
        case .createTask(let attentionID)?: await createTaskAndShow(attentionID: attentionID, type: .investigateCI)
        case .showChecks?:
            showChangeRequest(key)
            changeRequestTab = .checks
        case nil: break
        }
    }

    /// The newest CI-failed item of the change request that still needs you.
    private func ciFailedItem(_ key: ChangeRequestKey) -> AttentionItem? {
        attention(for: key)
            .filter { $0.reason == .ciFailed && $0.isActionable(now: now) }
            .max { $0.updatedAt < $1.updatedAt }
    }
}

/// The failing-checks button's target (D78).
public nonisolated enum FailingChecksAction: Sendable, Hashable {
    /// A CI task is already on it.
    case openTask(TaskID)
    /// Create the CI task from this attention item (the Inbox's "Investigate with AI").
    case createTask(attentionID: String)
    /// No CI item to start from (already handled, or the provider sent none): show the Checks tab.
    case showChecks

    public var title: String {
        switch self {
        case .openTask: "View task"
        case .createTask: "Investigate with AI"
        case .showChecks: "See checks"
        }
    }

    public var symbol: String {
        switch self {
        case .openTask: "arrow.right.circle"
        case .createTask: "sparkles"
        case .showChecks: "list.bullet.rectangle"
        }
    }
}
