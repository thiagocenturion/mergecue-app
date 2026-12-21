import AppKit
import MergeCueCore
import MergeCueEngine
import SwiftUI

// MARK: - Data

struct DataSettings: View {
    let model: AppModel
    @State private var confirmReset = false
    @State private var confirmCleanup = false

    var body: some View {
        let info = model.state.runtime
        VStack(alignment: .leading, spacing: 14) {
            Card("Local data", systemImage: "externaldrive") {
                VStack(alignment: .leading, spacing: 6) {
                    if let info {
                        row("Data folder", info.dataRoot)
                        row("Database", info.databasePath)
                        row("Task worktrees", info.worktreesPath)
                        row("Agent config backups", info.backupsPath)
                        row("Logs", info.logsPath)
                        row("Agent socket", info.socketPath + (info.ipcRunning ? "" : " (not running)"))
                    } else {
                        Text("Preview data lives only in memory.").scaledFont(.callout).foregroundStyle(Theme.textSecondary)
                    }
                    Text(model.mode == .demo
                         ? "Demo data is kept in its own folder, separate from your accounts. Demo tokens are fixtures held in memory."
                         : "Tokens live only in your Keychain, never in the database or logs. Your pull requests, code and tokens go only to the providers you connect. No telemetry.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let legal = model.configuration.legal {
                        Button("Privacy Policy") { model.openAppLink(legal.privacy) }
                            .buttonStyle(.link)
                            .scaledFont(.caption)
                    }
                }
            }
            if info != nil {
                Card("Housekeeping", systemImage: "clock.arrow.circlepath") {
                    HousekeepingCard(model: model) { confirmCleanup = true }
                }
            }
            Card("Maintenance", systemImage: "wrench.and.screwdriver") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("Show in Finder") {
                            if let info { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: info.dataRoot, directoryHint: .isDirectory)]) }
                        }
                        .disabled(info == nil)
                        Button("Export Database…") { export() }
                            .disabled(info == nil)
                        Button("Reset Local Data…", role: .destructive) { confirmReset = true }
                            .disabled(info == nil)
                    }
                    Text(info == nil
                         ? "\(model.mode.badgeText ?? "Preview"): nothing is stored, so there is nothing to export or reset."
                         : "Export writes a copy of the database (no tokens). Reset deletes every stored token and all local data; your checkouts and agent configs are not touched.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .confirmationDialog(
            "Remove \(model.state.worktreeCleanupCandidates.count) task worktree\(model.state.worktreeCleanupCandidates.count == 1 ? "" : "s")?",
            isPresented: $confirmCleanup
        ) {
            Button("Clean Up", role: .destructive) {
                Task { await model.send(.cleanUpWorktrees(model.state.worktreeCleanupCandidates.map(\.taskID))) }
            }
        } message: {
            Text("MergeCue removes the isolated git worktrees of these finished tasks. Your mapped checkouts, the tasks and their history stay. Unapplied agent changes in those worktrees are lost.")
        }
        .confirmationDialog("Reset all local data?", isPresented: $confirmReset) {
            Button("Delete Tokens and Data", role: .destructive) { Task { await model.send(.resetAllData) } }
        } message: {
            Text("MergeCue deletes every account token from your Keychain and all tasks, inbox items, rules and mappings\(model.mode == .demo ? " of the demo data" : ""). This can't be undone. Export the database first if you want a copy.")
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "MergeCue-\(model.mode == .demo ? "demo-" : "")\(Self.stamp(model.now)).sqlite"
        panel.canCreateDirectories = true
        panel.message = "Export a copy of MergeCue's database (contains no tokens)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await model.send(.exportDatabase(to: url)) }
    }

    static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return formatter.string(from: date)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).scaledFont(.callout).foregroundStyle(Theme.textSecondary).frame(width: 150, alignment: .leading)
            Text(UIFormat.abbreviatedPath(value)).scaledFont(.caption.monospaced()).textSelection(.enabled)
        }
    }
}

/// History retention status and the worktrees of finished tasks that can be removed (listed only; removal is the
/// owner's explicit "Clean up").
struct HousekeepingCard: View {
    let model: AppModel
    let onCleanUp: () -> Void

    var body: some View {
        let candidates = model.state.worktreeCleanupCandidates
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.retentionText(model.state.lastMaintenance))
                .scaledFont(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if candidates.isEmpty {
                Text("No worktrees of finished tasks to clean up.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text("Worktrees of finished tasks (unchanged for 14 days or more):")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                ForEach(candidates) { candidate in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(candidate.taskID.rawValue).scaledFont(.caption.monospaced())
                        Text("\(candidate.repoFullPath) · \(candidate.title)")
                            .scaledFont(.caption)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(candidate.state.displayName).scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    .help(candidate.worktreePath)
                    .accessibilityElement(children: .combine)
                }
                HStack {
                    Spacer()
                    Button("Clean Up…", action: onCleanUp)
                }
            }
        }
    }

    static func retentionText(_ report: MaintenanceReport?) -> String {
        let policy = "History older than 90 days (events, finished tasks' activity and audit, resolved items of PRs/MRs no longer tracked) is pruned once a day."
        guard let report else { return policy + " Not run yet." }
        let size = ByteCountFormatter.string(fromByteCount: Int64(report.databaseBytes), countStyle: .file)
        return policy + " Last run \(UIFormat.dateTime(report.at)): \(report.removedRows) rows removed, database \(size)."
    }
}
