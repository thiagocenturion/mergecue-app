import AgentHandoff
import Foundation
import MergeCueCore

extension AppModel {
    // MARK: Primary actions

    /// Runs a popover row's primary action (button, ⌘↩, VoiceOver).
    public func perform(_ action: PrimaryAction) async {
        switch action {
        case .createTask(let attentionID, let type):
            await send(.createTask(attentionID: attentionID, type: type))
        case .openAttention(let attentionID, _):
            showAttention(attentionID)
        case .copyCommand(let taskID):
            await copyHandoff(taskID)
        case .openTask(let taskID, _):
            showTask(taskID)
        case .retryTask(let taskID):
            await send(.retryTask(taskID))
        case .approve(let key):
            approve(key, fromPopover: true)
        case .reviewWithAI(let key):
            startReview(key)
        }
    }

    /// Opens the row's detail in the main window (the second click of "reach any item within two clicks").
    public func open(_ item: PopoverItem) {
        switch item.source {
        case .attention(let id): showAttention(id)
        case .task(let id): showTask(id)
        }
    }

    /// "Fix now" in the window: creates the task (it starts as Waiting for agent) and opens its handoff screen.
    public func createTaskAndShow(attentionID: String, type: TaskType) async {
        guard aiEnabled else { return showAttention(attentionID) }
        guard let result = await send(.createTask(attentionID: attentionID, type: type)), let taskID = result.createdTaskID else { return }
        if handoffOffer?.taskID == taskID { handoffOffer = nil }
        showTask(taskID)
    }

    // MARK: Navigation

    /// Selects an attention item in the Inbox (relaxing filters that would hide it) and shows the window.
    public func showAttention(_ id: String) {
        jump(to: .inbox)
        selectedAttentionID = id
        var result = InboxQuery.run(state: state, filter: inboxFilter, now: now, showRead: showReadInInbox)
        if !result.visibleItems.contains(where: { $0.id == id }) && result.containingCard(of: id) == nil {
            inboxFilter = InboxFilter(collapseRead: inboxFilter.collapseRead)
            showReadInInbox = true
            result = InboxQuery.run(state: state, filter: inboxFilter, now: now, showRead: showReadInInbox)
        }
        // An item folded into a conversation is shown through the card that represents it.
        if let card = result.containingCard(of: id) { selectedAttentionID = card }
        // Land on the comment the item is about (D65): its own thread's newest when folded into a card. Asked again
        // here so opening the item that is already selected scrolls too.
        if let item = attentionItem(id) { focusInboxItem(item, ownThread: selectedAttentionID != id) }
        // Its change request group opens so the selection is visible.
        if let item = attentionItem(id) { collapsedInboxGroups.remove(item.changeRequest.id) }
        if let item = attentionItem(id), conversationIsUnread(item) {
            Task { await markConversation(item, read: true) }
        }
        openMainWindow()
    }

    /// ⌘K and ⌘F from anywhere: the Inbox with its search field focused.
    public func searchInbox() {
        showScreen(.inbox, offersGuide: false)
        wantsInboxSearch = true
    }

    public func showTask(_ id: TaskID) {
        if screen != .tasks || selectedTaskID != id { rememberScreen() }
        screen = .tasks
        selectedTaskID = id
        openMainWindow()
    }

    public func showChangeRequest(_ key: ChangeRequestKey) {
        jump(to: isOwnChangeRequest(key) ? .changeRequests : .reviews)
        reviewHandoff = nil
        selectedChangeRequestID = key.id
        if let snapshot = snapshot(key), isPullRequestArchived(snapshot) { changeRequestFilter.includeArchived = true }
        openMainWindow()
    }

    /// Opens what a notification points at: its attention item when it still exists, else the change request.
    /// An agent's result opens its task (the patch and replies).
    public func openNotification(changeRequestID: String?, attentionIDs: [String], topics: [String] = []) {
        screenGuide = nil
        if let topic = topics.first(where: { $0.hasPrefix("task:") }), let id = TaskID(rawValue: String(topic.dropFirst(5))), task(id) != nil {
            return showTask(id)
        }
        if let id = attentionIDs.first(where: { attentionItem($0) != nil }) {
            showAttention(id)
        } else if let snapshot = snapshot(id: changeRequestID) {
            // A notification without items is about approvals or state: show the approvals when there are new ones.
            if approvalHighlights.contains(where: { $0.changeRequest == snapshot.key }) {
                showApprovals(snapshot.key)
            } else {
                showChangeRequest(snapshot.key)
            }
        } else {
            showScreen(.inbox, offersGuide: false)
        }
    }

    /// `mergecue://change-request/<id>` (the deep link notifications carry).
    public func openDeepLink(_ url: URL) {
        guard url.scheme == "mergecue", url.host() == "change-request" else { return }
        let id = String(url.path(percentEncoded: false).drop(while: { $0 == "/" }))
        openNotification(changeRequestID: id.isEmpty ? nil : id, attentionIDs: [])
    }

    /// Shows the setup assistant in the main window.
    public func showOnboarding() {
        openMainWindow()
        showsOnboarding = true
    }

    /// Closes the setup assistant and remembers that it ran. `openInbox` (its last step) shows the Inbox with the
    /// "what next" card when an account is connected (B1).
    public func finishOnboarding(openInbox: Bool = false) {
        showsOnboarding = false
        onboardingCompletedHandler?()
        if openInbox {
            showsFirstRunCoach = !state.accounts.isEmpty
            showScreen(.inbox)
        }
        Task { await askForNotificationsIfNeeded() }
    }

    public func showSettings(_ tab: SettingsTab = .accounts) {
        jump(to: .settings)
        settingsTab = tab
        openMainWindow()
    }

    /// "Fix Registration" (B3): Settings › Agents, starting the agent's fix there (each change still needs consent).
    public func fixAgentRegistration(_ kind: AgentKind) {
        pendingRegistrationFix = kind
        showSettings(.agents)
    }

    /// "View all" of a popover section.
    public func showAll(_ section: PopoverSection) {
        screenHistory = []
        switch section {
        case .needsYou:
            screen = .inbox
            inboxFilter.status = .needsAction
            selectedAttentionID = sections.needsYou.first.flatMap { item -> String? in
                if case .attention(let id) = item.source { return id }
                return nil
            }
        case .ready where sections.ready.contains(where: { if case .attention = $0.source { true } else { false } }):
            // Ready to merge (D56): your PRs/MRs, first ready one selected.
            screen = .changeRequests
            if let row = sections.ready.first(where: { if case .attention = $0.source { true } else { false } }) {
                selectedChangeRequestID = row.changeRequest.id
            }
        case .inProgress, .ready:
            screen = .tasks
            selectedTaskID = sections.items(section).first.flatMap { item -> TaskID? in
                if case .task(let id) = item.source { return id }
                return nil
            }
        }
        openMainWindow()
    }

    /// Goes to a screen as such; its guide opens the first time (D132). `offersGuide` is off on the way to something
    /// specific (a search, a notification).
    public func showScreen(_ screen: MainScreen, offersGuide: Bool = true) {
        let target = visibleScreens.contains(screen) ? screen : .inbox
        // Bringing the window forward on the screen it already shows keeps the way back.
        if self.screen != target { screenHistory = [] }
        self.screen = target
        openMainWindow()
        if offersGuide { offerScreenGuide() }
    }

    /// Closes the popover and brings the main window forward.
    public func openMainWindow() {
        closePopoverHandler?()
        openMainWindowHandler?()
    }

    // MARK: Rules

    public func editRule(_ rule: Rule) {
        ruleEditor = RuleEditorContext(rule: rule, isNew: false)
    }

    public func newRule(from template: Rule? = nil) {
        let id = IDGenerator.ruleID()
        var rule = template.map { RuleTemplates.instantiate($0, id: id, now: now) }
            ?? Rule(id: id, name: "New rule", origin: .user, action: .notify, createdAt: now)
        rule.origin = template == nil ? .user : .template
        rule.isActive = false
        ruleEditor = RuleEditorContext(rule: rule, isNew: true)
    }

    // MARK: Helpers for views

    /// "Preview data" / "Demo data" label, nil when live.
    public var modeBadge: String? { mode.badgeText }

    /// Rules that an agent proposed and that wait for the user's activation.
    public var pendingRuleProposals: [Rule] {
        state.rules.filter { $0.origin == .agentProposal && !$0.isActive }
    }

    /// Accounts with a sync problem (offline, auth expired, rate limited, …) or change requests that could not be
    /// loaded.
    public var accountsWithProblems: [AccountState] {
        state.accounts.filter { $0.status.state.isProblem || !$0.status.changeRequestErrors.isEmpty }
    }

    /// The user came back to MergeCue (popover opened, main window became key): the backend refreshes lists
    /// (debounced per account; manual Refresh stays undebounced).
    public func userDidReturn() {
        let backend = backend
        Task { await backend.userDidReturn() }
    }

    /// Short, user-facing account name: "GitHub · mona-dev".
    public func accountTitle(_ key: AccountKey) -> String {
        guard let account = account(key) else { return key.kind.displayName }
        return "\(account.kind.displayName) · \(account.account.displayLabel)"
    }

    /// The repositories known from change requests, one per provider-qualified `RepoKey`.
    public var knownRepositories: [Repository] {
        var seen = Set<RepoKey>()
        return state.changeRequests.map(\.summary.repository)
            .filter { seen.insert($0.key).inserted }
            .sorted { ($0.providerKind.rawValue, $0.fullPath) < ($1.providerKind.rawValue, $1.fullPath) }
    }
}
