import SwiftUI

/// The `?` list of single-key triage shortcuts (N2).
struct TriageCheatSheet: View {
    var showsAI: Bool
    var compact = false
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            HStack {
                Text("Keyboard shortcuts")
                    .scaledFont(.system(size: compact ? 15 : 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done", action: onClose)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .keyboardShortcut(.cancelAction)
            }
            Text("Select a row, then press a key. Keys never reach a text field you are typing in.")
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: compact ? 6 : 9) {
                ForEach(TriageCommand.cheatSheet(showsAI: showsAI)) { command in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(command.key)
                            .scaledFont(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(minWidth: 26, minHeight: 22)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.surfaceSunken))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.borderStrong, lineWidth: 1))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(command.title)
                                .scaledFont(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            if !compact {
                                Text(command.detail)
                                    .scaledFont(.system(size: 11.5))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(command.title): \(command.key == "↩" ? "Return" : command.key)")
                }
            }
        }
        .padding(compact ? 16 : 24)
        .frame(width: compact ? nil : 420)
        .background(compact ? Color.clear : Theme.panel)
    }
}

/// The S key's choices in the popover: an in-place card (sheets don't belong in a menu bar popover).
struct SnoozeChoiceCard: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Snooze until")
                .scaledFont(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(SnoozePreset.allCases) { preset in
                Button(preset.title) { Task { await model.applySnooze(preset) } }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
            }
            Button("Cancel", role: .cancel) { model.snoozeRequest = nil }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textSecondary)
                .keyboardShortcut(.cancelAction)
        }
        .padding(16)
        .cardSurface()
    }
}

extension View {
    /// The S key's snooze choice in the window: 1 hour, tomorrow 9:00, Monday 9:00 (N2).
    func snoozeChooser(_ model: AppModel, surface: TriageSurface) -> some View {
        confirmationDialog(
            "Snooze until",
            isPresented: Binding(
                get: { model.snoozeRequest?.surface == surface },
                set: { if !$0, model.snoozeRequest?.surface == surface { model.snoozeRequest = nil } }
            ),
            titleVisibility: .visible
        ) {
            ForEach(SnoozePreset.allCases) { preset in
                Button(preset.title) { Task { await model.applySnooze(preset) } }
            }
            Button("Cancel", role: .cancel) { model.snoozeRequest = nil }
        }
    }

    /// VoiceOver custom actions for the triage keys that apply to `target` (N2).
    func triageAccessibilityActions(_ model: AppModel, target: TriageTarget, surface: TriageSurface) -> some View {
        modifier(TriageAccessibilityActions(model: model, target: target, surface: surface))
    }
}

private struct TriageAccessibilityActions: ViewModifier {
    let model: AppModel
    let target: TriageTarget
    let surface: TriageSurface

    func body(content: Content) -> some View {
        // A fixed list (no per-row state reads, so long lists stay cheap, D86); a command that does not apply to the row
        // does nothing.
        content.accessibilityActions {
            ForEach(TriageCommand.voiceOverActions(showsAI: model.showsAIActions)) { command in
                Button(command.title) { Task { await model.triage(command, on: target, surface: surface) } }
            }
        }
    }
}
