import MergeCueCore
import SwiftUI

/// Right column of the Inbox: the change request panel focused on the selected item.
struct InboxDetail: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            if model.detailTabsEnabled == true, !model.inboxTabs.isEmpty {
                DetailTabBar(
                    tabs: model.inboxTabs.compactMap { id in
                        model.attentionItem(id).map { item in
                            // The item's own headline ("Roman requested changes"): several tabs can share one PR.
                            DetailTab(id: id, title: Presentation.attentionText(item, snapshot: model.snapshot(item.changeRequest)).headline,
                                      providerKind: item.providerKind, isUnread: model.conversationIsUnread(item))
                        }
                    },
                    selected: model.selectedAttentionID,
                    onSelect: { model.selectedAttentionID = $0 },
                    onClose: { model.closeInboxDetail($0) },
                    onCloseAll: { model.closeAllDetailTabs() }
                )
            } else if model.detailTabsEnabled == nil, model.selectedAttentionID != nil {
                DetailTabsPrompt(model: model)
            }
        ZStack {
            if let item = model.attentionItem(model.selectedAttentionID) {
                ChangeRequestPanel(model: model, changeRequest: item.changeRequest, focus: item,
                                   onClose: model.detailTabsEnabled == true ? nil : { model.closeInboxDetail(item.id) })
                    .id(item.id)
            } else {
                NothingSelected(title: "Select an item", symbol: "tray",
                                message: "Pick an item to see its conversation, code context, checks and actions.")
            }
        }
        }
        // Selection swaps the panel at once (D66); only turning tabs on or off animates.
        .transaction(value: model.selectedAttentionID) { $0.animation = nil }
        .animation(Motion.smooth, value: model.detailTabsEnabled)
        .padding(.top, MainWindowMetrics.contentTopInset - 6)
        .padding(.bottom, 14)
        .padding(.trailing, 14)
    }
}

extension Theme {
    /// The large rounded detail panel (right column).
    static let panel = Palette.panel.color
}

/// The task that handles an attention item.
struct LinkedTaskCard: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        let color = TaskStateStyle.color(record)
        let headline = Presentation.taskHeadline(record, snapshot: model.snapshot(record.task.origin.changeRequest), now: model.now)
        // A narrow detail puts the button under the text rather than cutting the headline to a letter or two.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                icon(color)
                text(color, headline: headline, stacked: false)
                    .frame(minWidth: 230, idealWidth: 230, maxWidth: .infinity, alignment: .leading)
                openButton
            }
            HStack(alignment: .top, spacing: 12) {
                icon(color)
                VStack(alignment: .leading, spacing: 10) {
                    text(color, headline: headline, stacked: true)
                    openButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .cardSurface(tint: color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Task \(record.id.rawValue), \(TaskStateStyle.label(record)): \(headline)")
    }

    private func icon(_ color: Color) -> some View {
        Image(systemName: record.task.state.symbolName)
            .scaledFont(.system(size: 15, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 34, height: 34)
            .background(Circle().fill(color.opacity(0.14)))
            .accessibilityHidden(true)
    }

    private func text(_ color: Color, headline: String, stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 3) {
            layout {
                Text(headline)
                    .scaledFont(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(stacked ? 2 : 1)
                StatusPill(text: TaskStateStyle.label(record), color: color, textColor: TaskStateStyle.textColor(record), size: 11)
            }
            Text("Task \(record.id.rawValue) · \(record.task.type.displayName) · updated \(UIFormat.relative(from: record.task.updatedAt, now: model.now))")
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(stacked ? 2 : 1)
        }
    }

    private var openButton: some View {
        Button("Open task") { model.showTask(record.id) }
            .buttonStyle(SecondaryButtonStyle(size: .small))
            .fixedSize()
    }
}

/// A check with status, metadata and its on-demand CI log excerpt.
struct CheckDetail: View {
    let model: AppModel
    let check: CheckRun

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                CheckStatusIcon(status: check.status)
                Text(check.name)
                    .scaledFont(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                StatusPill(text: check.status.displayName, color: Theme.color(CheckStatusIcon.tone(check.status)), textColor: Theme.textColor(CheckStatusIcon.tone(check.status)), size: 11)
                if check.isRequired == true { Chip(text: "Required") }
                Spacer()
                if let url = check.detailsURL {
                    Button {
                        Task { await model.send(.openURL(url)) }
                    } label: {
                        HStack(spacing: 5) {
                            Text("Open log")
                            Image(systemName: "arrow.up.right.square").scaledFont(.system(size: 11))
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                }
            }
            if let summary = check.summary {
                Text(summary)
                    .scaledFont(Theme.body)
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 14) {
                if let completed = check.completedAt {
                    Label("Finished \(UIFormat.relative(from: completed, now: model.now))", systemImage: "clock")
                }
                if let sha = check.commitSHA {
                    Label(UIFormat.shortSHA(sha), systemImage: "number")
                        .scaledFont(Theme.monoSmall)
                }
                if let started = check.startedAt, let completed = check.completedAt {
                    Label(UIFormat.duration(from: started, to: completed), systemImage: "timer")
                }
            }
            .scaledFont(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            if check.status.isFailing {
                if let excerpt = model.logExcerpts[check.key.id] {
                    LogExcerptView(excerpt: excerpt)
                } else {
                    // Nothing stored yet (D66): shimmering log lines while the provider is read.
                    LogExcerptSkeleton()
                        .task { await model.loadLog(for: check.key) }
                }
            }
        }
    }
}

/// Placeholder for a CI log excerpt that has never been loaded (D66).
struct LogExcerptSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach([0.82, 0.64, 0.9, 0.48, 0.7], id: \.self) { fraction in
                GeometryReader { proxy in
                    Capsule().fill(Theme.surfaceRaised).frame(width: proxy.size.width * fraction, height: 9)
                }
                .frame(height: 9)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface.opacity(0.6)))
        .shimmering()
        .accessibilityElement()
        .accessibilityLabel("Loading log excerpt")
    }
}

struct CheckStatusIcon: View {
    var status: CheckStatus

    var body: some View {
        Image(systemName: Self.symbol(status))
            .foregroundStyle(Theme.color(Self.tone(status)))
            .accessibilityLabel(status.displayName)
    }

    static func symbol(_ status: CheckStatus) -> String {
        switch status {
        case .success: "checkmark.circle.fill"
        case .failure, .timedOut: "xmark.circle.fill"
        case .actionRequired: "exclamationmark.circle.fill"
        case .inProgress: "circle.dotted.circle"
        case .queued: "clock"
        case .cancelled, .skipped, .stale: "minus.circle"
        case .neutral, .unknown: "circle"
        }
    }

    static func tone(_ status: CheckStatus) -> Tone {
        if status.isFailing { return .critical }
        if status == .success { return .success }
        if status.isPending { return .progress }
        return .neutral
    }
}
