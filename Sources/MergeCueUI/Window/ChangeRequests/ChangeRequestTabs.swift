import MergeCueCore
import SwiftUI

// MARK: - Tabs

struct ChangeRequestFilesTab: View {
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        let additions = snapshot.changedFiles.compactMap(\.additions).reduce(0, +)
        let deletions = snapshot.changedFiles.compactMap(\.deletions).reduce(0, +)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("\(snapshot.changedFiles.count) changed file\(snapshot.changedFiles.count == 1 ? "" : "s")")
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("+\(additions)").foregroundStyle(Theme.mintText)
                Text("−\(deletions)").foregroundStyle(Theme.criticalText)
            }
            .scaledFont(.system(size: 12.5, weight: .medium).monospacedDigit())
            ChangedFileList(files: snapshot.changedFiles)
                .padding(Theme.cardPadding)
                .cardBackground(Theme.surface)
        }
    }
}

struct ChangeRequestChecksTab: View {
    let model: AppModel
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        if snapshot.checks.isEmpty {
            Text("No checks reported for this \(snapshot.summary.providerKind.changeRequestNoun).")
                .scaledFont(Theme.body)
                .foregroundStyle(Theme.textSecondary)
        }
        // Runs a newer run of the same check replaced (D84) are listed dimmed and no longer count or open a log.
        let current = Set(CheckRun.currentRuns(snapshot.checks).map(\.id))
        VStack(spacing: 0) {
            ForEach(Array(snapshot.checks.enumerated()), id: \.element.id) { index, check in
                if index > 0 { ThemeDivider() }
                let isReplaced = !current.contains(check.id)
                HStack(spacing: 10) {
                    CheckStatusIcon(status: check.status)
                    Text(check.name)
                        .scaledFont(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if check.isRequired == true { Chip(text: "Required") }
                    Spacer(minLength: 6)
                    Text(isReplaced ? "Older run, replaced by a newer one" : check.summary ?? check.status.displayName)
                        .scaledFont(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    if let url = check.detailsURL {
                        Button {
                            Task { await model.send(.openURL(url)) }
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                        }
                        .buttonStyle(IconButtonStyle(size: 24, filled: false))
                        .help("Open the check in \(snapshot.summary.providerKind.displayName)")
                        .accessibilityLabel("Open \(check.name)")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .opacity(isReplaced ? 0.55 : 1)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(isReplaced
                    ? "\(check.name): older run, \(check.status.displayName), replaced by a newer one"
                    : "\(check.name)\(check.isRequired == true ? ", required" : ""): \(check.summary ?? check.status.displayName)")
            }
        }
        .cardBackground(Theme.surface)
        ForEach(snapshot.checks.filter { $0.status.isFailing && $0.key.source != .gitlabPipeline && current.contains($0.id) }) { check in
            CheckDetail(model: model, check: check)
                .padding(Theme.cardPadding)
                .cardBackground(Theme.surface)
        }
    }
}

/// Opened, commits, reviews and comments in time order.
struct ChangeRequestTimelineTab: View {
    let snapshot: ChangeRequestSnapshot
    let now: Date

    private struct Event: Identifiable {
        var id: String
        var date: Date
        var symbol: String
        var color: Color
        var title: String
        var detail: String?
    }

    private var events: [Event] {
        var events: [Event] = [Event(id: "opened", date: snapshot.summary.createdAt, symbol: "arrow.triangle.pull", color: Theme.accent,
                                     title: "\(snapshot.summary.author.displayLabel) opened the \(snapshot.summary.providerKind.changeRequestNoun)",
                                     detail: "\(snapshot.summary.sourceBranch) → \(snapshot.summary.targetBranch)")]
        for commit in snapshot.commits {
            guard let date = commit.authoredAt else { continue }
            events.append(Event(id: "c-" + commit.sha, date: date, symbol: "smallcircle.filled.circle", color: Theme.textSecondary,
                                title: commit.title, detail: "\(UIFormat.shortSHA(commit.sha))\(commit.author.map { " · @\($0)" } ?? "")"))
        }
        for review in snapshot.reviews {
            guard let date = review.submittedAt else { continue }
            let (verb, color): (String, Color) = switch review.state {
            case .approved: ("approved", Theme.mint)
            case .changesRequested: ("requested changes", Theme.needs)
            case .commented: ("reviewed", Theme.accent)
            case .pending: ("started a review", Theme.textSecondary)
            case .dismissed: ("had a review dismissed", Theme.textSecondary)
            }
            events.append(Event(id: "r-" + review.remoteID, date: date, symbol: "person.crop.circle.badge.checkmark", color: color,
                                title: "\(review.author.displayLabel) \(verb)", detail: review.body.map(UIFormat.untrustedDisplay)))
        }
        for thread in snapshot.threads {
            for comment in thread.comments {
                events.append(Event(id: "m-" + comment.id, date: comment.createdAt, symbol: "bubble.left", color: Theme.violet,
                                    title: "\(comment.author.displayLabel) commented\(thread.anchor.map { " on \($0.path.split(separator: "/").last ?? "")" } ?? "")",
                                    detail: Presentation.firstLine(comment.body, limit: 90)))
            }
        }
        return events.sorted { $0.date < $1.date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let all = events
            ForEach(Array(all.enumerated()), id: \.element.id) { index, event in
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        Image(systemName: event.symbol)
                            .scaledFont(.system(size: 11, weight: .semibold))
                            .foregroundStyle(event.color)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(event.color.opacity(0.14)))
                        if index < all.count - 1 {
                            Rectangle().fill(Theme.divider).frame(width: 1.5).frame(maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(event.title)
                                .scaledFont(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)
                            Spacer(minLength: 6)
                            Text(UIFormat.relative(from: event.date, now: now))
                                .scaledFont(.system(size: 11.5))
                                .foregroundStyle(Theme.textTertiary)
                                .help(UIFormat.dateTime(event.date))
                        }
                        if let detail = event.detail, !detail.isEmpty {
                            Text(detail)
                                .scaledFont(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.bottom, 14)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(Theme.cardPadding)
        .cardBackground(Theme.surface)
    }
}
