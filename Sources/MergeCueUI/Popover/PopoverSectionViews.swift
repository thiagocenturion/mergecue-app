import MergeCueCore
import SwiftUI

/// Section header (dot, "Needs you · 2", collapse chevron), its top rows and "View all N".
struct PopoverSectionView: View {
    @Bindable var model: AppModel
    let section: PopoverSection
    /// Moves VoiceOver to the row the keyboard selects.
    var voiceOverFocus: AccessibilityFocusState<String?>.Binding?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCollapsed: Bool { model.collapsedPopoverSections.contains(section) }

    var body: some View {
        let items = model.popoverSections.items(section)
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
                    if isCollapsed { model.collapsedPopoverSections.remove(section) } else { model.collapsedPopoverSections.insert(section) }
                }
            } label: {
                HStack(spacing: 10) {
                    SectionMarker(section: section, glow: true)
                    Text("\(section.title)  ·  \(items.count)")
                        .scaledFont(.system(size: 15, weight: .semibold))
                        .foregroundStyle(items.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .scaledFont(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainRowButtonStyle())
            .accessibilityLabel("\(section.title), \(items.count) item\(items.count == 1 ? "" : "s")")
            .accessibilityHint(isCollapsed ? "Expands the section" : "Collapses the section")
            .accessibilityAddTraits(.isHeader)

            if !isCollapsed {
                if items.isEmpty {
                    EmptySectionRow(section: section)
                } else {
                    // Rows grouped by pull/merge request under collapsible headers (D46), expanded by default.
                    VStack(spacing: 10) {
                        ForEach(model.popoverGroups(section)) { group in
                            PopoverPRGroupView(model: model, group: group, voiceOverFocus: voiceOverFocus)
                                .transition(Motion.listTransition)
                        }
                    }
                    if items.count > AppModel.popoverRowLimit {
                        Button {
                            model.showAll(section)
                        } label: {
                            HStack(spacing: 4) {
                                Text("View all \(items.count)")
                                Image(systemName: "arrow.right").scaledFont(.system(size: 10, weight: .semibold))
                            }
                            .scaledFont(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.accentText)
                            .padding(.leading, 4)
                        }
                        .buttonStyle(PlainRowButtonStyle())
                        .accessibilityLabel("View all \(section.title), \(items.count) items")
                    }
                }
            }
        }
    }
}

struct EmptySectionRow: View {
    let section: PopoverSection

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: section == .needsYou ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(section == .needsYou ? Theme.mint : Theme.textTertiary)
                .accessibilityHidden(true)
            Text(section.emptyTitle)
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(Theme.surface.opacity(0.6))
        .accessibilityElement(children: .combine)
    }
}

/// Shown right after "Fix now" in the popover: hand the new task to an agent.
struct HandoffCallout: View {
    let model: AppModel
    let offer: HandoffOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .foregroundStyle(Theme.waitingText)
                    .accessibilityHidden(true)
                Text("Waiting for agent · \(offer.taskID.rawValue)")
                    .scaledFont(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button {
                    model.handoffOffer = nil
                } label: {
                    Image(systemName: "xmark").scaledFont(.system(size: 10, weight: .bold)).foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(PlainRowButtonStyle())
                .accessibilityLabel("Dismiss")
            }
            Text(model.copyHandoffTitle(offer.taskID) == "Copy command"
                ? "Paste the command into your agent, or open the agent in the repository's folder. The status changes only after it connects."
                : "Paste the prompt into your agent, or open the agent in the repository's folder. Then paste its answer into the task.")
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if let agent = model.preferredAgent, agent.canOpenTasks, let record = model.task(offer.taskID),
                   let directory = model.localCheckout(for: record.task.origin.changeRequest, task: record) {
                    Button {
                        Task { await model.openHandoff(record, agent: agent.kind, directory: directory) }
                    } label: {
                        HStack(spacing: 6) {
                            AgentMark(kind: agent.kind, size: 13, monochrome: .white)
                            Text("Open in \(agent.kind.shortName)")
                        }
                    }
                    .buttonStyle(GradientButtonStyle(size: .small))
                }
                Button(model.copyHandoffTitle(offer.taskID)) {
                    Task { await model.copyHandoff(offer.taskID) }
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                Spacer()
                Button("Details") { model.showTask(offer.taskID) }
                    .buttonStyle(PlainRowButtonStyle())
                    .scaledFont(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
        }
        .padding(12)
        .cardSurface(tint: Theme.waiting)
    }
}

/// First launch: no accounts yet.
struct OnboardingPrompt: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            Text("Welcome to MergeCue")
                .scaledFont(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("PRs move forward. You stay in flow.")
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
            Text("Connect GitHub, GitLab or Bitbucket Cloud to see what needs you across all of them.")
                .scaledFont(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                ForEach(ProviderKind.allCases, id: \.self) { ProviderBadge(kind: $0, size: 34, style: .tile) }
            }
            .padding(.vertical, 6)
            HStack(spacing: 8) {
                Button("Connect an Account…") {
                    if model.mode == .live { model.showOnboarding() } else { model.showSettings(.accounts) }
                }
                .buttonStyle(GradientButtonStyle())
                if model.mode == .live, let switchMode = model.switchModeHandler {
                    Button("Try the Demo") { switchMode(.demo) }
                        .buttonStyle(SecondaryButtonStyle())
                        .help("Relaunches MergeCue with sample pull requests. Switch back from Settings › General.")
                }
            }
        }
        .padding([.horizontal, .bottom], 24)
        // The header above leaves 8 points itself.
        .padding(.top, 16)
        .frame(maxWidth: .infinity)
    }
}

/// One change request's rows in a popover section under a compact collapsible header (D46).
struct PopoverPRGroupView: View {
    let model: AppModel
    let group: PopoverPRGroup
    var voiceOverFocus: AccessibilityFocusState<String?>.Binding?

    var body: some View {
        let first = group.first
        PRGroupView(
            providerKind: group.changeRequest.kind, repoFullPath: first?.repoFullPath ?? "", number: group.changeRequest.number,
            title: model.snapshot(group.changeRequest)?.summary.title ?? first?.title ?? "", count: group.items.count,
            unreadCount: group.items.filter(\.isUnread).count, marks: marks, latest: group.items.map(\.date).max(), now: model.now,
            isCollapsed: model.isPopoverGroupCollapsed(group), approval: model.approvalSummary(group.changeRequest),
            onOpen: { model.openChangeRequestFromPopover(group.changeRequest) },
            onOpenExternal: model.snapshot(group.changeRequest).map { snapshot in { Task { await model.send(.openURL(snapshot.summary.webURL)) } } },
            compact: true,
            toggle: { model.togglePopoverGroup(group) }
        ) {
            VStack(spacing: 8) {
                ForEach(group.items) { item in
                    PopoverRowView(model: model, item: item, voiceOverFocus: voiceOverFocus, inGroup: true)
                        .id(item.id)
                        .transition(Motion.listTransition)
                }
            }
        }
    }

    private var marks: [PRGroupMark] {
        var seen: Set<String> = []
        return group.items.compactMap { item in
            guard seen.insert(item.reasonSymbol).inserted else { return nil }
            return PRGroupMark(symbol: item.reasonSymbol, color: Theme.color(item.tone))
        }
    }
}
