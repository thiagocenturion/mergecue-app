import MergeCueCore
import SwiftUI

/// App tile, "MergeCue", "Your PRs at a glance", the non-live badge and "● Synced now".
struct PopoverHeader: View {
    let model: AppModel

    var body: some View {
        let summary = Presentation.syncSummary(accounts: model.state.accounts, now: model.now, refreshing: model.isRefreshing)
        HStack(alignment: .center, spacing: 12) {
            // The whole brand area opens the app (D48).
            Button {
                model.showScreen(.inbox)
            } label: {
                HStack(spacing: 12) {
                    AppMark(size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MergeCue")
                            .scaledFont(.system(size: 18, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(summary.tone == .success ? Theme.mint : (summary.tone == .neutral ? Theme.textTertiary : Theme.color(summary.tone)))
                                .frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                            Text(summary.text.replacingOccurrences(of: "Synced just now", with: "Synced now"))
                                .scaledFont(.system(size: 12.5))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        .help(accountLines)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .help("Open MergeCue")
            .accessibilityLabel("Open MergeCue. \(summary.text)")
            .accessibilityHint(accountLines)
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 8) {
            PopoverTabBar(model: model)
            ModeBadge(mode: model.mode)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    /// Per-account last successful sync, for the tooltip.
    private var accountLines: String {
        model.state.accounts.map { "\($0.kind.displayName) · \($0.account.displayLabel): \(UIFormat.syncText($0.status, now: model.now))" }
            .joined(separator: "\n")
    }
}

/// Accounts that are offline, rate limited or need new credentials — each independently.
struct AccountProblemsStrip: View {
    let model: AppModel

    var body: some View {
        let problems = model.accountsWithProblems
        if !problems.isEmpty || model.notificationsPaused {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(problems) { account in
                    AccountStatusLine(model: model, account: account)
                }
                if model.notificationsPaused, let until = model.state.notificationsPausedUntil {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.slash.fill")
                            .scaledFont(.system(size: 11))
                            .foregroundStyle(Theme.waiting)
                            .frame(width: 18)
                        Text("Notifications paused until \(UIFormat.time(until))")
                            .scaledFont(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Button("Resume") { Task { await model.send(.pauseNotifications(until: nil)) } }
                            .buttonStyle(PlainRowButtonStyle())
                            .scaledFont(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.accentText)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }
}

struct AccountStatusLine: View {
    let model: AppModel
    let account: AccountState

    var body: some View {
        let failures = account.status.state.isProblem ? nil : UIFormat.changeRequestFailureText(account.status, kind: account.kind)
        let tone = failures == nil ? UIFormat.tone(of: account.status.state) : .attention
        let text = failures ?? UIFormat.syncText(account.status, now: model.now)
        HStack(spacing: 8) {
            ProviderGlyph(kind: account.kind, size: 14)
                .frame(width: 18)
            Text("\(account.kind.displayName) · \(account.account.displayLabel)")
                .scaledFont(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Image(systemName: symbol)
                .scaledFont(.system(size: 10.5))
                .foregroundStyle(Theme.color(tone))
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textColor(tone))
                .lineLimit(1)
            if failures != nil {
                Button("Retry") { Task { await model.send(.refresh(account: account.id)) } }
                    .buttonStyle(PlainRowButtonStyle())
                    .scaledFont(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .accessibilityLabel("Retry loading \(account.kind.displayName) account \(account.account.displayLabel)")
            }
            if account.status.state == .authExpired {
                Button("Reconnect") {
                    model.connectSheetKind = account.kind
                    model.showSettings(.accounts)
                }
                .buttonStyle(PlainRowButtonStyle())
                .scaledFont(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accentText)
                .accessibilityLabel("Reconnect \(account.kind.displayName) account \(account.account.displayLabel)")
            }
        }
        .help(account.status.message.map { SecretRedactorHelp.safe($0) } ?? account.status.state.displayText)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(account.kind.displayName) account \(account.account.displayLabel): \(text)")
    }

    private var symbol: String {
        switch account.status.state {
        case .offline: "wifi.slash"
        case .authExpired: "key.slash"
        case .rateLimited: "gauge.with.dots.needle.100percent"
        default: "exclamationmark.triangle.fill"
        }
    }
}

enum SecretRedactorHelp {
    /// Account messages come from providers; redact before showing them.
    static func safe(_ message: String) -> String { SecretRedactor.redact(message) }
}

/// "Open MergeCue" + Refresh, Pause notifications and Settings.
struct PopoverFooter: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Button {
                model.showScreen(.inbox)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.forward.square")
                        .scaledFont(.system(size: 15))
                    Text("Open MergeCue")
                        .scaledFont(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.vertical, 6)
            }
            .buttonStyle(PlainRowButtonStyle())
            .keyboardShortcut("o", modifiers: .command)
            .help("Open the MergeCue window (⌘O)")
            Spacer()
            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.rotate, isActive: model.isRefreshing && !reduceMotion)
            }
            .buttonStyle(IconButtonStyle(size: 30, filled: false))
            .keyboardShortcut("r", modifiers: .command)
            .help("Refresh all accounts (⌘R)")
            .accessibilityLabel("Refresh")
            PauseNotificationsMenu(model: model)
            Rectangle().fill(Theme.divider).frame(width: 1, height: 22).padding(.horizontal, 4)
                .accessibilityHidden(true)
            // Settings, the window and Quit in one menu, so quitting doesn't depend on right-clicking the menu bar icon.
            AppKitMenuButton {
                var entries: [AppKitMenuEntry] = [
                    .action("Settings…") { model.showSettings() },
                    .action("Open MergeCue") { model.showScreen(.inbox) },
                ]
                if let quit = model.quitHandler { entries += [.divider, .action("Quit MergeCue", quit)] }
                return entries
            } label: {
                Image(systemName: "gearshape")
                    .scaledFont(.system(size: 13.5, weight: .medium))
            }
            .help("Settings and Quit (⌘, opens Settings)")
            .accessibilityLabel("Settings and more")
            .background {
                Button("") { model.showSettings() }
                    .keyboardShortcut(",", modifiers: .command)
                    .hidden()
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// Pause notifications for 1 hour / until tomorrow, or resume.
struct PauseNotificationsMenu: View {
    let model: AppModel

    var body: some View {
        AppKitMenuButton {
            var entries: [AppKitMenuEntry] = [
                .action("Pause for 1 Hour") {
                    Task { await model.send(.pauseNotifications(until: model.now.addingTimeInterval(3_600))) }
                },
                .action("Pause Until Tomorrow") {
                    Task { await model.send(.pauseNotifications(until: PauseOptions.tomorrowMorning(after: model.now))) }
                },
            ]
            if model.notificationsPaused {
                entries += [.divider, .action("Resume Notifications") { Task { await model.send(.pauseNotifications(until: nil)) } }]
            }
            return entries
        } label: {
            Image(systemName: model.notificationsPaused ? "bell.slash.fill" : "bell")
                .scaledFont(.system(size: 13.5, weight: .medium))
                .foregroundStyle(model.notificationsPaused ? Theme.waitingText : Theme.textSecondary)
        }
        .help(model.notificationsPaused ? "Notifications paused" : "Pause notifications")
        .accessibilityLabel(model.notificationsPaused ? "Notifications paused" : "Pause notifications")
    }
}

enum PauseOptions {
    /// 9:00 tomorrow (local time).
    static func tomorrowMorning(after now: Date, calendar: Calendar = .current) -> Date {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }
}
