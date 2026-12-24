import MergeCueCore

/// Where the window was before a jump to another screen (D135): enough to put it back exactly there.
public struct ScreenLocation: Sendable, Hashable {
    var screen: MainScreen
    var attentionID: String?
    var changeRequestID: String?
    var taskID: TaskID?
    var showsFinishedTasks: Bool
    var settingsTab: SettingsTab
}

/// What the split view beside a task shows (D135).
public struct TaskSidePanel: Sendable, Hashable {
    public enum Kind: Sendable, Hashable { case changeRequest, activity }
    public var task: TaskID
    public var kind: Kind
}

extension AppModel {
    // MARK: Back

    /// Remembers the current place. Called right before something on one screen opens another one; choosing a screen
    /// (sidebar, menu, ⌘1…) starts over instead.
    func rememberScreen() {
        let here = ScreenLocation(screen: screen, attentionID: selectedAttentionID, changeRequestID: selectedChangeRequestID,
                                  taskID: selectedTaskID, showsFinishedTasks: showsFinishedTasks, settingsTab: settingsTab)
        guard screenHistory.last != here else { return }
        screenHistory.append(here)
        if screenHistory.count > 30 { screenHistory.removeFirst() }
    }

    /// A jump to `screen`: remembers the current place when it is another screen.
    func jump(to screen: MainScreen) {
        if self.screen != screen { rememberScreen() }
        self.screen = screen
    }

    /// Whether the top-left chevron has somewhere to go.
    public var canGoBack: Bool { backDestination != nil }

    /// "Back to Inbox"; nil without a previous screen.
    public var backTitle: String? {
        backDestination.map { place in
            place.screen == .tasks && place.taskID != nil ? "Back to the task" : "Back to \(place.screen.title)"
        }
    }

    /// The last remembered place that still exists and isn't the current one (a task can be gone meanwhile).
    private var backDestination: ScreenLocation? { screenHistory.last(where: isReachable) }

    private func isReachable(_ place: ScreenLocation) -> Bool {
        guard visibleScreens.contains(place.screen) else { return false }
        guard place.screen == .tasks, let id = place.taskID else { return true }
        return task(id) != nil && !(screen == .tasks && selectedTaskID == id)
    }

    /// The top-left chevron and ⌘[: the previous screen as it was. From a task without one, the task list.
    public func goBack() {
        while let place = screenHistory.popLast() {
            guard isReachable(place) else { continue }
            screen = place.screen
            selectedTaskID = place.taskID
            showsFinishedTasks = place.showsFinishedTasks
            switch place.screen {
            case .inbox: selectedAttentionID = place.attentionID
            case .reviews, .changeRequests: selectedChangeRequestID = place.changeRequestID
            case .settings: settingsTab = place.settingsTab
            case .tasks, .rules: break
            }
            return
        }
        if screen == .tasks { selectedTaskID = nil }
    }

    // MARK: Beside a task

    /// The split view beside the open task, if any.
    public var openTaskPanel: TaskSidePanel.Kind? {
        guard screen == .tasks, let panel = taskSidePanel, panel.task == selectedTaskID else { return nil }
        return panel.kind
    }

    /// Opens the split view beside a task, or closes it when it already shows that.
    public func toggleTaskPanel(_ kind: TaskSidePanel.Kind, for record: TaskRecord) {
        if openTaskPanel == kind { return closeTaskPanel() }
        showTaskPanel(kind, for: record)
    }

    public func showTaskPanel(_ kind: TaskSidePanel.Kind, for record: TaskRecord) {
        let origin = record.task.origin
        if kind == .changeRequest {
            // Lands on the comment the task is about, like opening the pull request does.
            detailFocusRequest = origin.thread.map { DetailFocusRequest(changeRequestID: origin.changeRequest.id, target: .thread($0)) }
        }
        taskSidePanel = TaskSidePanel(task: record.id, kind: kind)
    }

    public func closeTaskPanel() { taskSidePanel = nil }
}
