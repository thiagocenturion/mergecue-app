import AgentHandoff
import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

extension AppModel {
    // MARK: Lookups

    /// The count on a Settings tab: accounts with problems, unconfirmed mappings, agents whose MCP registration
    /// isn't verified (only while the agent integration is MCP: prompts only and No AI need no registration).
    func settingsBadge(_ tab: SettingsTab) -> Int {
        switch tab {
        case .accounts: accountsWithProblems.count
        case .repositories: state.mappings.filter { !$0.isConfirmed }.count
        case .agents: mcpEnabled ? state.agents.filter { !$0.mcpRegistration.isVerified }.count : 0
        default: 0
        }
    }

    public func attentionItem(_ id: String?) -> AttentionItem? {
        id.flatMap { indexes.attention[$0] }
    }

    public func task(_ id: TaskID?) -> TaskRecord? {
        id.flatMap { indexes.tasks[$0] }
    }

    public func snapshot(_ key: ChangeRequestKey?) -> ChangeRequestSnapshot? {
        key.flatMap { indexes.snapshots[$0.id] }
    }

    public func snapshot(id: String?) -> ChangeRequestSnapshot? {
        id.flatMap { indexes.snapshots[$0] }
    }

    public func account(_ key: AccountKey?) -> AccountState? {
        key.flatMap { indexes.accounts[$0] }
    }

    /// Non-terminal task linked to an attention item, if any.
    public func activeTask(for item: AttentionItem) -> TaskRecord? {
        conversationIndex.activeTask(for: item)
    }

    /// Tasks created from a change request (newest first).
    public func tasks(for changeRequest: ChangeRequestKey) -> [TaskRecord] {
        (indexes.tasksByChangeRequest[changeRequest.id] ?? []).filter { $0.task.origin.changeRequest == changeRequest }
    }

    /// Attention items of a change request.
    func attention(for changeRequest: ChangeRequestKey) -> [AttentionItem] {
        (indexes.attentionByChangeRequest[changeRequest.id] ?? []).filter { $0.changeRequest == changeRequest }
    }

    public func mapping(for repo: RepoKey) -> RepoMapping? {
        state.mappings.first { $0.repo == repo }
    }

    /// The agent used for "Open in …" and handoff commands: the one picked by the user, else a verified one first.
    public var preferredAgent: AgentStatus? {
        if let kind = selectedAgentKind, let agent = state.agents.first(where: { $0.kind == kind }) { return agent }
        return state.agents.first { $0.mcpRegistration.isVerified } ?? state.agents.first
    }

    /// The agent kind shown as selected in pickers (even when that agent is not installed).
    public var effectiveAgentKind: AgentKind {
        selectedAgentKind ?? preferredAgent?.kind ?? .claudeCode
    }

    /// The Mac user's full name, only with live data: demo and preview data greet their sample account instead, so
    /// screenshots and recordings of synthetic data never show the owner's identity.
    var ownerFullName: String? { mode.isLive ? environment.userFullName : nil }

    /// First name for the greeting: the Mac user's name (live data only), else the first account's display name.
    public var userFirstName: String? {
        Presentation.firstName(ownerFullName)
            ?? state.accounts.lazy.compactMap { Presentation.firstName($0.account.displayName) }.first
    }

    // MARK: Menu bar

    /// The one "needs you" number (B5) for the sidebar badge, the Inbox headline and tile, and the menu bar.
    public var needsYou: NeedsYouCount { NeedsYouCount(sections) }

    public var needsYouCount: Int { needsYou.total }

    /// "MergeCue, 3 need you, 1 ready" (+ preview/demo marker).
    public var menuBarAccessibilityLabel: String {
        var parts = ["MergeCue"]
        if let badge = mode.badgeText { parts[0] += " (\(badge.lowercased()))" }
        let needs = needsYouCount
        let ready = sections.count(.ready)
        let working = sections.count(.inProgress)
        if needs > 0 { parts.append("\(needs) need\(needs == 1 ? "s" : "") you") }
        if working > 0 { parts.append("\(working) in progress") }
        if ready > 0 { parts.append("\(ready) ready") }
        if needs == 0 && ready == 0 && working == 0 { parts.append("all caught up") }
        return parts.joined(separator: ", ")
    }

    /// Hover tooltip: counts only.
    public var menuBarToolTip: String {
        PopoverSection.allCases.map { "\($0.title): \(sections.count($0))" }.joined(separator: " · ")
    }

    public var notificationsPaused: Bool { state.notificationsPaused(at: now) }

    // MARK: Popover keyboard navigation

    /// Rows visible in the popover (top 3 per section), in keyboard order.
    /// The popover's Inbox rows after the shared All / Mine / Reviews filter (`inboxFilter.scope`, D54). Counts,
    /// badges and the menu bar keep using the unfiltered `sections`.
    public var popoverSections: PopoverSections {
        let scope = inboxFilter.scope
        guard scope != .all else { return sections }
        let involvement = Dictionary(state.changeRequests.map { ($0.key, $0.summary.involvement) }, uniquingKeysWith: { first, _ in first })
        let keep = { (item: PopoverItem) in scope.includes(involvement[item.changeRequest]) }
        return PopoverSections(needsYou: sections.needsYou.filter(keep), inProgress: sections.inProgress.filter(keep),
                               ready: sections.ready.filter(keep))
    }

    /// Whether the popover shows the review lanes: the Reviews tab, or the Inbox under the Reviews filter (D56).
    public var popoverShowsReviewLanes: Bool {
        popoverTab == .reviews || (popoverTab == .inbox && inboxFilter.scope == .reviewing)
    }

    public var popoverRows: [PopoverItem] {
        guard popoverTab == .inbox, inboxFilter.scope != .reviewing else { return [] }
        return PopoverSection.allCases.filter { !collapsedPopoverSections.contains($0) }.flatMap { section in
            popoverGroups(section).filter { !collapsedPopoverGroups.contains($0.id) }.flatMap(\.items)
        }
    }

    public static let popoverRowLimit = 3

    public func movePopoverSelection(by delta: Int) {
        popoverHover = nil
        let rows = popoverRows
        guard !rows.isEmpty else { popoverSelection = nil; return }
        guard let current = popoverSelection, let index = rows.firstIndex(where: { $0.id == current }) else {
            popoverSelection = (delta >= 0 ? rows.first : rows.last)?.id
            return
        }
        popoverSelection = rows[min(max(index + delta, 0), rows.count - 1)].id
    }

    /// ⌘↩: runs the selected row's primary action (Return and Space open its details, see `openPopoverSelection`).
    public func activatePopoverSelection() async {
        guard let id = popoverSelection, let row = popoverRows.first(where: { $0.id == id }) else { return }
        await perform(row.primaryAction)
    }
}

/// Lookup tables rebuilt with every state change.
nonisolated struct Indexes: Sendable {
    var attention: [String: AttentionItem] = [:]
    var tasks: [TaskID: TaskRecord] = [:]
    var snapshots: [String: ChangeRequestSnapshot] = [:]
    var accounts: [AccountKey: AccountState] = [:]
    /// Tasks per change request id, newest first (board cards ask per card, D85).
    var tasksByChangeRequest: [String: [TaskRecord]] = [:]
    /// Attention items per change request id.
    var attentionByChangeRequest: [String: [AttentionItem]] = [:]

    nonisolated init(_ state: AppState) {
        attention = Dictionary(state.attention.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        tasks = Dictionary(state.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        tasksByChangeRequest = Dictionary(grouping: state.tasks, by: { $0.task.origin.changeRequest.id })
            .mapValues { $0.sorted { $0.task.createdAt > $1.task.createdAt } }
        attentionByChangeRequest = Dictionary(grouping: state.attention, by: { $0.changeRequest.id })
        snapshots = Dictionary(state.changeRequests.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        accounts = Dictionary(state.accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// What decides whether a reload animates (D85): which pull requests, attention items and tasks exist and their state.
/// Content refreshed by sync (comments, checks, fetch times) leaves it unchanged.
nonisolated struct LayoutSignature: Equatable {
    var changeRequests: [String]
    var attention: [String]
    var tasks: [String]

    nonisolated init(_ state: AppState) {
        changeRequests = state.changeRequests.map { "\($0.id)|\($0.summary.state.rawValue)|\($0.summary.isDraft)" }
        attention = state.attention.map { "\($0.id)|\($0.disposition.hashValue)" }
        tasks = state.tasks.map { "\($0.id.rawValue)|\($0.task.state.rawValue)" }
    }
}
