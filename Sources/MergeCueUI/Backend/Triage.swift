import AppKit
import Foundation
import MergeCueCore
import SwiftUI

/// Single-key triage (N2), like GitHub notifications and Linear's inbox: one key per action on the selected row of the
/// Inbox, the menu bar popover and the boards. Keys only reach a focused list, never a text field.
public nonisolated enum TriageCommand: String, CaseIterable, Sendable, Identifiable {
    case done, snooze, toggleRead, fixWithAI, openOnProvider, next, previous, open, cheatSheet

    public var id: String { rawValue }

    /// The command of a typed character: E, S, U, F, O, J, K and `?` (case-insensitive letters). Return is handled
    /// by the list itself. Nil for every other key.
    public init?(character: String) {
        switch character.lowercased() {
        case "e": self = .done
        case "s": self = .snooze
        case "u": self = .toggleRead
        case "f": self = .fixWithAI
        case "o": self = .openOnProvider
        case "j": self = .next
        case "k": self = .previous
        case "?": self = .cheatSheet
        default: return nil
        }
    }

    /// The key shown in the cheat sheet.
    public var key: String {
        switch self {
        case .done: "E"
        case .snooze: "S"
        case .toggleRead: "U"
        case .fixWithAI: "F"
        case .openOnProvider: "O"
        case .next: "J"
        case .previous: "K"
        case .open: "↩"
        case .cheatSheet: "?"
        }
    }

    /// Cheat sheet text and VoiceOver action name.
    public var title: String {
        switch self {
        case .done: "Done"
        case .snooze: "Snooze"
        case .toggleRead: "Mark read or unread"
        case .fixWithAI: "Fix with your agent"
        case .openOnProvider: "Open on the provider"
        case .next: "Next"
        case .previous: "Previous"
        case .open: "Open"
        case .cheatSheet: "Show keyboard shortcuts"
        }
    }

    public var detail: String {
        switch self {
        case .done: "Clears it from the inbox, like the check mark"
        case .snooze: "1 hour, tomorrow 9:00 or Monday 9:00"
        case .toggleRead: "Toggles the unread dot"
        case .fixWithAI: "On a board card: Fix all feedback, or Review with AI"
        case .openOnProvider: "GitHub, GitLab or Bitbucket in your browser"
        case .next: "Moves down the list (↓ works too)"
        case .previous: "Moves up the list (↑ works too)"
        case .open: "Shows the details"
        case .cheatSheet: "This list"
        }
    }

    /// VoiceOver custom actions on a row: the triage keys that act on it.
    public static func voiceOverActions(showsAI: Bool) -> [TriageCommand] {
        [.done, .snooze, .toggleRead, .fixWithAI, .openOnProvider].filter { showsAI || $0 != .fixWithAI }
    }

    /// Rows of the `?` cheat sheet; Fix with your agent only while AI actions are on.
    public static func cheatSheet(showsAI: Bool) -> [TriageCommand] {
        [.next, .previous, .open, .done, .snooze, .toggleRead, .fixWithAI, .openOnProvider, .cheatSheet]
            .filter { showsAI || $0 != .fixWithAI }
    }
}

/// What a triage key acts on: an Inbox conversation, a board card's pull request or a popover task row.
public nonisolated enum TriageTarget: Sendable, Hashable {
    case attention(String)
    case changeRequest(String)
    case task(TaskID)
}

/// Where the `?` cheat sheet or the snooze choice shows.
public nonisolated enum TriageSurface: String, Sendable, Hashable, Identifiable {
    case window, popover
    public var id: String { rawValue }
}

/// The S key's choices (N2).
public nonisolated enum SnoozePreset: String, CaseIterable, Sendable, Identifiable {
    case oneHour, tomorrowMorning, mondayMorning

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .oneHour: "1 hour"
        case .tomorrowMorning: "Tomorrow 9:00"
        case .mondayMorning: "Monday 9:00"
        }
    }

    /// When the snooze ends: in an hour, 9:00 tomorrow, or 9:00 next Monday (a week ahead when today is Monday).
    public func date(after now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .oneHour:
            return now.addingTimeInterval(3_600)
        case .tomorrowMorning:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        case .mondayMorning:
            let weekday = calendar.component(.weekday, from: now)  // Sunday = 1, Monday = 2
            var days = (2 - weekday + 7) % 7
            if days == 0 { days = 7 }
            let monday = calendar.date(byAdding: .day, value: days, to: now) ?? now.addingTimeInterval(Double(days) * 86_400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: monday) ?? monday
        }
    }
}

/// A pending snooze choice: what it snoozes and where the choice shows.
public nonisolated struct SnoozeRequest: Sendable, Hashable, Identifiable {
    public var target: TriageTarget
    public var surface: TriageSurface
    public var id: String { "\(surface.rawValue)|\(target)" }

    public init(target: TriageTarget, surface: TriageSurface) {
        self.target = target
        self.surface = surface
    }
}

extension AppModel {
    /// Whether AI actions (Fix with your agent, Fix all feedback) show. Off when the owner turned AI off in Settings.
    public var showsAIActions: Bool { aiEnabled }

    /// The selected row of the Inbox as a triage target.
    public var inboxTriageTarget: TriageTarget? { selectedAttentionID.map(TriageTarget.attention) }

    /// The selected card of a board (Reviews, Pull requests) as a triage target.
    public var boardTriageTarget: TriageTarget? { selectedChangeRequestID.map(TriageTarget.changeRequest) }

    /// The popover row under the mouse, else the selected one, as a triage target.
    public var popoverTriageTarget: TriageTarget? {
        let row = [popoverHover, popoverSelection].lazy.compactMap(\.self).compactMap { id in self.popoverRows.first { $0.id == id } }.first
        guard let row else { return nil }
        switch row.source {
        case .attention(let id): return .attention(id)
        case .task(let id): return .task(id)
        }
    }

    /// The commands that do something for `target` (VoiceOver custom actions; the cheat sheet lists every key).
    public func triageCommands(for target: TriageTarget) -> [TriageCommand] {
        var commands: [TriageCommand] = []
        switch target {
        case .attention(let id):
            guard let item = attentionItem(id) else { return [] }
            if conversationItems(for: item).contains(where: { $0.isActionable(now: now) }) { commands += [.done, .snooze] }
            commands.append(.toggleRead)
            if showsAIActions, fixWithAIAvailable(for: item) { commands.append(.fixWithAI) }
            if providerURL(for: item) != nil { commands.append(.openOnProvider) }
        case .changeRequest(let id):
            guard let snapshot = snapshot(id: id) else { return [] }
            let items = attention(for: snapshot.key)
            if items.contains(where: { $0.isActionable(now: now) }) { commands += [.done, .snooze] }
            if !items.isEmpty { commands.append(.toggleRead) }
            if showsAIActions, snapshot.summary.state == .open { commands.append(.fixWithAI) }
            commands.append(.openOnProvider)
        case .task(let id):
            guard task(id) != nil else { return [] }
            commands += [.fixWithAI, .openOnProvider].filter { $0 != .fixWithAI || showsAIActions }
        }
        return commands
    }

    /// Whether a triage key does something on `target` (so keys that don't are not swallowed).
    public func handlesTriage(_ command: TriageCommand, on target: TriageTarget?) -> Bool {
        if command == .cheatSheet { return true }
        guard let target else { return false }
        return command == .open || triageCommands(for: target).contains(command)
    }

    /// A key press from a list or the popover: runs the command when it applies. Returns whether it was handled.
    public func handleTriageKey(_ command: TriageCommand, on target: TriageTarget?, surface: TriageSurface) -> Bool {
        guard handlesTriage(command, on: target) else { return false }
        Task { await triage(command, on: target, surface: surface) }
        return true
    }

    /// Runs a triage key on `target`. Returns false when the key does nothing there (so it is not swallowed).
    @discardableResult
    public func triage(_ command: TriageCommand, on target: TriageTarget?, surface: TriageSurface) async -> Bool {
        if command == .cheatSheet {
            triageCheatSheet = surface
            return true
        }
        guard handlesTriage(command, on: target), let target else { return false }
        switch (command, target) {
        case (.done, .attention(let id)):
            guard let item = attentionItem(id) else { return false }
            await acknowledgeConversation(item)
        case (.done, .changeRequest(let id)):
            guard let snapshot = snapshot(id: id) else { return false }
            let commands = attention(for: snapshot.key).filter { $0.isActionable(now: now) }.map { AppCommand.acknowledge(attentionID: $0.id) }
            await sendAttentionBatch(commands)
        case (.snooze, _):
            snoozeRequest = SnoozeRequest(target: target, surface: surface)
        case (.toggleRead, .attention(let id)):
            guard let item = attentionItem(id) else { return false }
            await markConversation(item, read: conversationIsUnread(item))
        case (.toggleRead, .changeRequest(let id)):
            guard let snapshot = snapshot(id: id) else { return false }
            let items = attention(for: snapshot.key)
            let unread = items.filter(\.isUnread)
            if unread.isEmpty, let latest = items.max(by: { $0.updatedAt < $1.updatedAt }) {
                await sendAttentionBatch([.markRead(attentionID: latest.id, read: false)])
            } else {
                await sendAttentionBatch(unread.map { .markRead(attentionID: $0.id, read: true) })
            }
        case (.fixWithAI, .attention(let id)):
            guard let item = attentionItem(id) else { return false }
            await fixWithAI(item)
        case (.fixWithAI, .changeRequest(let id)):
            guard let snapshot = snapshot(id: id) else { return false }
            if isOwnChangeRequest(snapshot.key) {
                if fixAllFeedbackSummary(snapshot.key) != nil {
                    await fixAllFeedback(snapshot.key)
                } else {
                    await fixFailingChecks(snapshot.key)
                }
            } else {
                startReview(snapshot.key)
            }
        case (.fixWithAI, .task(let id)), (.open, .task(let id)):
            showTask(id)
        case (.openOnProvider, _):
            guard let url = triageProviderURL(target) else { return false }
            await send(.openURL(url))
        case (.open, .attention(let id)):
            if surface == .popover, let row = popoverRows.first(where: { $0.source == .attention(id) }) {
                open(row)
            } else {
                openInboxItem(id)
            }
        case (.open, .changeRequest(let id)):
            openChangeRequest(id)
        default:
            return false
        }
        return true
    }

    /// Applies the chosen snooze to the pending request's target.
    public func applySnooze(_ preset: SnoozePreset) async {
        guard let request = snoozeRequest else { return }
        snoozeRequest = nil
        let until = preset.date(after: now)
        switch request.target {
        case .attention(let id):
            guard let item = attentionItem(id) else { return }
            await snoozeConversation(item, until: until)
        case .changeRequest(let id):
            guard let snapshot = snapshot(id: id) else { return }
            let items = attention(for: snapshot.key)
            let commands = items.filter { $0.isActionable(now: now) }.map { AppCommand.snooze(attentionID: $0.id, until: until) }
                + items.filter { $0.isUnread && !$0.isActionable(now: now) }.map { AppCommand.markRead(attentionID: $0.id, read: true) }
            await sendAttentionBatch(commands)
        case .task:
            break
        }
    }

    /// F on an Inbox conversation: its task when one is active, else the item's AI action ("Fix now", Review with AI).
    func fixWithAI(_ item: AttentionItem) async {
        if let task = activeConversationTask(for: item) {
            showTask(task.id)
            return
        }
        switch PopoverDerivation.primaryAction(for: item, aiEnabled: aiEnabled) {
        case .createTask(let id, let type): await createTaskAndShow(attentionID: id, type: type)
        case .reviewWithAI(let key): startReview(key)
        default: break
        }
    }

    private func fixWithAIAvailable(for item: AttentionItem) -> Bool {
        if activeConversationTask(for: item) != nil { return true }
        switch PopoverDerivation.primaryAction(for: item, aiEnabled: aiEnabled) {
        case .createTask, .reviewWithAI: return true
        default: return false
        }
    }

    private func triageProviderURL(_ target: TriageTarget) -> URL? {
        switch target {
        case .attention(let id): attentionItem(id).flatMap(providerURL(for:))
        case .changeRequest(let id): snapshot(id: id)?.summary.webURL
        case .task(let id): task(id)?.task.origin.webURL
        }
    }
}

/// Whether a key event may be read as a triage key: no ⌘, ⌃ or ⌥ (⇧ is fine, `?` needs it), and no text field holds
/// the keyboard. Keys are never taken from text fields.
public nonisolated enum TriageKeyFilter {
    public static func accepts(commandOrControlOrOption: Bool, textFieldHasFocus: Bool) -> Bool {
        !commandOrControlOrOption && !textFieldHasFocus
    }
}

extension TriageCommand {
    /// The triage command of a key press, if any (see `TriageKeyFilter`).
    @MainActor
    static func from(_ press: KeyPress) -> TriageCommand? {
        let blocked = !press.modifiers.intersection([.command, .control, .option]).isEmpty
        let textField = NSApp?.keyWindow?.firstResponder is NSText
        guard TriageKeyFilter.accepts(commandOrControlOrOption: blocked, textFieldHasFocus: textField) else { return nil }
        return TriageCommand(character: press.characters)
    }
}
