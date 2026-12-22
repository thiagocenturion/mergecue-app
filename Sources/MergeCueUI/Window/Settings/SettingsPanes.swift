import AppKit
import MergeCueCore
import MergeCueEngine
import SwiftUI

// MARK: - Notifications

struct NotificationsSettings: View {
    let model: AppModel

    var body: some View {
        let quiet = model.state.quietHours
        VStack(alignment: .leading, spacing: 14) {
            NotificationPermissionCard(model: model)
            Card("Pause", systemImage: "bell.slash") {
                HStack(spacing: 8) {
                    if let until = model.state.notificationsPausedUntil, model.notificationsPaused {
                        Text("Paused until \(UIFormat.dateTime(until))").scaledFont(.callout)
                        Spacer()
                        Button("Resume") { Task { await model.send(.pauseNotifications(until: nil)) } }
                    } else {
                        Text("Notifications are on").scaledFont(.callout)
                        Spacer()
                        Button("Pause for 1 Hour") { Task { await model.send(.pauseNotifications(until: model.now.addingTimeInterval(3_600))) } }
                        Button("Until Tomorrow") { Task { await model.send(.pauseNotifications(until: PauseOptions.tomorrowMorning(after: model.now))) } }
                    }
                }
            }
            MorningDigestCard(model: model)
            Card("Quiet hours", systemImage: "moon") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Silence notifications during quiet hours", isOn: Binding(
                        get: { quiet != nil },
                        set: { enabled in
                            let hours = enabled ? QuietHours(start: (22, 0), end: (7, 0), timeZone: .current) : nil
                            Task { await model.send(.setQuietHours(hours)) }
                        }
                    ))
                    .toggleStyle(.switch)
                    if let quiet {
                        HStack(spacing: 12) {
                            DatePicker("From", selection: minuteBinding(quiet, start: true), displayedComponents: .hourAndMinute)
                            DatePicker("Until", selection: minuteBinding(quiet, start: false), displayedComponents: .hourAndMinute)
                        }
                        .fixedSize()
                        Text("Items still appear in the inbox; only alerts are held back (\(quiet.timeZoneID)).")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            Card("Notify me about", systemImage: "bell.badge") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(NotificationCategory.allCases.filter { model.aiEnabled || $0 != .agentResults }, id: \.self) { category in
                        Toggle(category.displayName, isOn: categoryBinding(category))
                    }
                    Text("One grouped notification per PR/MR. Your own comments and green re-runs never notify. Switching a kind off only silences its alerts. The items still appear in the inbox.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func categoryBinding(_ category: NotificationCategory) -> Binding<Bool> {
        Binding(
            get: { model.state.notificationPreferences.isEnabled(category) },
            set: { enabled in Task { await model.send(.setNotificationCategory(category, enabled: enabled)) } }
        )
    }

    private func minuteBinding(_ quiet: QuietHours, start: Bool) -> Binding<Date> {
        Binding(
            get: { RuleEditorSheet.date(minute: start ? quiet.startMinute : quiet.endMinute) },
            set: { date in
                var updated = quiet
                if start { updated.startMinute = RuleEditorSheet.minute(of: date) } else { updated.endMinute = RuleEditorSheet.minute(of: date) }
                Task { await model.send(.setQuietHours(updated)) }
            }
        )
    }
}

/// The app's notification permission as macOS reports it, with a way to change it.
struct NotificationPermissionCard: View {
    let model: AppModel

    var body: some View {
        let permission = model.notificationPermission
        Card("Permission", systemImage: "bell.badge") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: symbol(permission))
                        .foregroundStyle(Theme.color(permission.tone))
                        .accessibilityHidden(true)
                    Text("macOS: \(permission.title)")
                        .scaledFont(.callout.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    if permission == .notDetermined {
                        Button("Allow Notifications…") {
                            Task {
                                await model.send(.requestNotificationPermission)
                                await model.refreshNotificationPermission()
                            }
                        }
                        .buttonStyle(GradientButtonStyle(size: .small))
                    }
                    if model.canOpenNotificationSettings && permission != .unavailable {
                        Button("Open System Settings…") { model.openNotificationSettings() }
                            .help("System Settings › Notifications › MergeCue")
                    }
                    Button("Send Test Notification") {
                        Task {
                            await model.send(.sendTestNotification)
                            await model.refreshNotificationPermission()
                        }
                    }
                    .help("Shows one notification now and tells you if macOS blocked it")
                }
                .accessibilityElement(children: .contain)
                Text(explanation(permission))
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await model.refreshNotificationPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshNotificationPermission() }
        }
    }

    private func explanation(_ permission: NotificationPermission) -> String {
        switch model.mode {
        case .live: permission.explanation
        case .demo: permission.explanation + " Demo notifications are titled “Demo · …”."
        case .preview: permission == .unavailable
            ? "Preview data: this build can't read or change macOS notification permission."
            : permission.explanation + " (This is the app's real macOS setting; the items shown are preview data.)"
        }
    }

    private func symbol(_ permission: NotificationPermission) -> String {
        switch permission {
        case .authorized: "checkmark.circle.fill"
        case .denied: "bell.slash.fill"
        case .provisional: "tray.full"
        case .notDetermined: "questionmark.circle"
        case .unknown, .unavailable: "minus.circle"
        }
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Bindable var model: AppModel
    @State private var confirmModeSwitch = false

    private func trackingBinding(_ keyPath: WritableKeyPath<TrackingPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.state.trackingPreferences[keyPath: keyPath] },
            set: { enabled in
                var updated = model.state.trackingPreferences
                updated[keyPath: keyPath] = enabled
                Task { await model.send(.setTrackingPreferences(updated)) }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Card("Startup", systemImage: "power") {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Launch MergeCue at login", isOn: Binding(
                        get: { loginItem == .enabled || loginItem == .requiresApproval },
                        set: { enabled in Task { await model.send(.setLaunchAtLogin(enabled)) } }
                    ))
                    .toggleStyle(.switch)
                    .disabled(loginItem == nil || loginItem == .unavailable || loginItem == .notInstalled)
                    Text(loginItemNote)
                        .scaledFont(.caption)
                        .foregroundStyle(loginItem == .requiresApproval || loginItem == .notInstalled ? Theme.waitingText : Theme.textSecondary)
                    if model.updatesConfigured {
                        Toggle("Check for updates automatically", isOn: $model.automaticUpdateChecks)
                            .toggleStyle(.switch)
                            .padding(.top, 8)
                        Text("Once a week MergeCue asks its website for the newest version number. Nothing about you or your work is sent, and nothing is installed without you.")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Card("Tracking", systemImage: "person.crop.circle.badge.checkmark") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your own PRs/MRs are always tracked.")
                        .scaledFont(.callout)
                    Toggle("Also track PRs/MRs that request my review", isOn: trackingBinding(\.includeReviewRequests))
                        .toggleStyle(.switch)
                    Toggle("Also track PRs/MRs I've reviewed or commented on", isOn: trackingBinding(\.includeInvolved))
                        .toggleStyle(.switch)
                    Text("Off by default: MergeCue then lists only pull/merge requests you authored. Other people's work appears only if you switch these on.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card("Data source", systemImage: "externaldrive.connected.to.line.below") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Demo mode", isOn: Binding(get: { model.mode != .live }, set: { _ in confirmModeSwitch = true }))
                        .toggleStyle(.switch)
                        .disabled(model.switchModeHandler == nil || model.mode == .preview)
                    Text(model.mode == .preview
                         ? "Preview data (development build). Launch without --preview to use your accounts."
                         : "Demo mode shows bundled fixture PRs/MRs through the real engine, always badged “Demo data”. Its data is kept separately from your accounts; switching relaunches MergeCue.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card("Setup", systemImage: "wand.and.rays") {
                HStack {
                    Text("Accounts, repositories, agents and notifications, step by step.")
                        .scaledFont(.callout)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button("Run Setup Assistant…") { model.showOnboarding() }
                }
            }
            Card("Menu bar", systemImage: "menubar.rectangle") {
                Toggle("Show the “Needs you” count next to the icon", isOn: $model.showCountInMenuBar)
                    .toggleStyle(.switch)
            }
            Card("Appearance", systemImage: "circle.lefthalf.filled") {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Appearance", selection: $model.appearance) {
                        ForEach(AppearancePreference.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("Appearance")
                    HStack(spacing: 10) {
                        Text("Dark mode style")
                            .scaledFont(.callout)
                        Spacer(minLength: 8)
                        Picker("Dark mode style", selection: $model.darkStyle) {
                            ForEach(DarkStyle.allCases) { Text($0.displayName).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel("Dark mode style")
                    }
                    Text("Graphite uses neutral grays. Midnight blue is the original deep blue.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card("Details", systemImage: "rectangle.stack") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Open details in tabs", isOn: Binding(
                        get: { model.detailTabsEnabled == true },
                        set: { enabled in withAnimation(Motion.smooth) { model.detailTabsEnabled = enabled } }
                    ))
                    .toggleStyle(.switch)
                    Text("Keep several pull requests and inbox items open side by side and switch between them.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Ask before archiving an open pull request", isOn: Binding(
                        get: { model.finishedPullRequests.asksBeforeArchivingOpen },
                        set: { model.finishedPullRequests.asksBeforeArchivingOpen = $0 }
                    ))
                    .toggleStyle(.switch)
                    .padding(.top, 4)
                    Text("MergeCue stops checking an archived open pull request for updates until you unarchive it.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card("Text size", systemImage: "textformat.size") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Text size", selection: $model.textSize) {
                        ForEach(TextSizePreference.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("Text size")
                    Text("Sizes text in the MergeCue window and popover. macOS has no system-wide text size for Mac apps, so MergeCue has its own.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card("Keyboard", systemImage: "keyboard") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Text("Show the popover from any app")
                            .scaledFont(.callout)
                        Spacer(minLength: 8)
                        Picker("Global shortcut", selection: $model.globalHotKey) {
                            ForEach(HotKeyPreset.allCases) { preset in
                                Text(preset.displayName).tag(preset)
                                    .accessibilityLabel(preset.spokenName)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel("Global shortcut")
                        .accessibilityValue(model.globalHotKey.spokenName)
                    }
                    if let taken = model.globalHotKeyUnavailable {
                        Label("\(taken.displayName) is used by another app, so it does nothing. Choose another shortcut.", systemImage: "exclamationmark.triangle.fill")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.color(.attention))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        shortcut(model.globalHotKey == .off ? "Off" : model.globalHotKey.displayName, "Show or hide the popover (works in any app, no Accessibility permission needed)")
                        shortcut("⌘1 … ⌘6", "Inbox, Reviews, PRs & MRs, Tasks, Rules, Settings")
                        shortcut("⌘R", "Refresh all accounts")
                        shortcut("⌘,", "Settings")
                        shortcut("⌘K or ⌘F", "Search the inbox")
                        shortcut("↑ ↓", "Move through the popover, the inbox, pull requests and rules")
                        shortcut("↩ or Space", "Open the selected item")
                        shortcut("⌘↩", model.aiEnabled ? "Primary action of the selected item (Fix now, view task, edit rule)" : "Primary action of the selected item (open, approve, edit rule)")
                        shortcut("J K", "Next or previous item in the popover and the inbox")
                        shortcut(model.aiEnabled ? "E S U F O" : "E S U O", model.aiEnabled ? "Done, snooze, read or unread, fix with your agent, open on the provider" : "Done, snooze, read or unread, open on the provider")
                        shortcut("?", "All triage keys")
                        shortcut("Esc", "Close the popover or a sheet")
                    }
                }
            }
        }
        .confirmationDialog(model.mode == .demo ? "Switch to your accounts?" : "Switch to demo data?", isPresented: $confirmModeSwitch) {
            Button(model.mode == .demo ? "Relaunch with My Accounts" : "Relaunch in Demo Mode") {
                model.switchModeHandler?(model.mode == .demo ? .live : .demo)
            }
        } message: {
            Text(model.mode == .demo
                 ? "MergeCue relaunches with your connected accounts. The demo data stays in its own folder."
                 : "MergeCue relaunches with bundled demo data (badged “Demo data”). Your accounts and data are untouched.")
        }
    }

    private var loginItem: LoginItemState? { model.state.runtime?.loginItem }

    private var loginItemNote: String {
        switch loginItem {
        case .enabled: "Opens in the menu bar when you log in. Manage it in System Settings › General › Login Items."
        case .requiresApproval: "Waiting for your approval in System Settings › General › Login Items."
        case .disabled: "Off. MergeCue opens only when you start it."
        case .unavailable: "Available in the installed app (not in development builds run from SwiftPM)."
        case .notInstalled: InstallLocationCopy.loginItemNote
        case nil: "Not available with preview data."
        }
    }

    private func shortcut(_ keys: String, _ action: String) -> some View {
        GridRow {
            Text(keys).scaledFont(.callout.monospaced()).foregroundStyle(Theme.textSecondary)
            Text(action).scaledFont(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
