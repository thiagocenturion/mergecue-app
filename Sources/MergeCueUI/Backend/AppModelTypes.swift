import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

/// Main window screens (⌘1–⌘6).
public nonisolated enum MainScreen: String, Sendable, Hashable, CaseIterable, Identifiable {
    case inbox, reviews, changeRequests, tasks, rules, settings

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .inbox: "Inbox"
        case .reviews: "Reviews"
        case .changeRequests: "Pull requests"
        case .tasks: "Tasks"
        case .rules: "Rules"
        case .settings: "Settings"
        }
    }

    public var symbol: String {
        switch self {
        case .inbox: "tray"
        case .reviews: "checkmark.bubble"
        case .changeRequests: "arrow.triangle.pull"
        case .tasks: "checklist.checked"
        case .rules: "wand.and.stars"
        case .settings: "gearshape"
        }
    }

    /// "1"…"6" for ⌘1–⌘6.
    public var shortcutDigit: Character {
        switch self {
        case .inbox: "1"
        case .reviews: "2"
        case .changeRequests: "3"
        case .tasks: "4"
        case .rules: "5"
        case .settings: "6"
        }
    }
}

/// Tabs of the change request panel (Conversation / Files / Checks / Timeline).
public nonisolated enum ChangeRequestTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case conversation, files, checks, timeline

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// Tabs of the result review (Changes / Tests / Reply).
public nonisolated enum ReviewTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case changes, tests, reply

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public nonisolated enum SettingsTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case accounts, repositories, agents, notifications, general, data, license, about

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    public var symbol: String {
        switch self {
        case .accounts: "person.crop.circle"
        case .repositories: "folder"
        case .agents: "terminal"
        case .notifications: "bell"
        case .general: "gearshape"
        case .data: "externaldrive"
        case .license: "checkmark.seal"
        case .about: "info.circle"
        }
    }
}

/// A transient message shown at the top of the popover and the window.
public nonisolated struct Banner: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var tone: Tone
    public var message: String
    /// A button on the banner, such as Undo (D92).
    public var action: BannerAction?

    public init(id: UUID = UUID(), tone: Tone, message: String, action: BannerAction? = nil) {
        self.id = id
        self.tone = tone
        self.message = message
        self.action = action
    }
}

/// What a banner's button does (`AppModel.performBannerAction`).
public nonisolated enum BannerAction: Sendable, Hashable {
    /// Takes back the archive `AppModel.archiveUndos[id]` (D92).
    case undoArchive(UUID)
    /// Opens Settings › License (calm upgrade prompts, D96).
    case showLicense

    public var title: String {
        switch self {
        case .undoArchive: "Undo"
        case .showLicense: "See Pro"
        }
    }
}

/// Offered right after a task was created: copy the command or open the agent.
public nonisolated struct HandoffOffer: Sendable, Hashable {
    public var taskID: TaskID

    public init(taskID: TaskID) {
        self.taskID = taskID
    }
}

/// A provider link to an unfamiliar host, waiting for the user to confirm before it opens (`WebLinkPolicy`).
public nonisolated struct LinkConfirmation: Sendable, Hashable, Identifiable {
    public var url: URL
    public var host: String
    public var id: String { url.absoluteString }

    public init(url: URL, host: String) {
        self.url = url
        self.host = host
    }
}

/// The rule being edited in the rule editor sheet.
public nonisolated struct RuleEditorContext: Sendable, Hashable, Identifiable {
    public var rule: Rule
    public var isNew: Bool
    public var id: String { rule.id }
}
