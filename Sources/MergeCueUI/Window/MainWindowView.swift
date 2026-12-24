import MergeCueCore
import SwiftUI

/// The main window: the sidebar (logo, navigation, connected accounts, sync footer) and the current screen.
/// Laid out edge to edge under a transparent title bar; the sidebar reserves room for the traffic lights.
public struct MainWindowView: View {
    @Bindable var model: AppModel
    /// Icon-only sidebar below `MainWindowMetrics.compactSidebarThreshold`.
    /// The window's width, held inside the range where the sidebar switches so a resize updates nothing else.
    @State private var thresholdWidth: CGFloat = .infinity
    /// When the window's aurora drifts: a few seconds per screen, and again back at the top of a list (D63).
    @State private var aurora = AuroraActivity()
    /// The window is too narrow for the full sidebar beside the Inbox's two columns.
    private var narrowWindow: Bool {
        thresholdWidth < MainWindowMetrics.compactSidebarThreshold(textScale: Theme.textScale(for: model.textSize.dynamicTypeSize))
    }
    /// Icon-only sidebar: chosen with the title bar toggle (D48), or forced by a narrow window.
    private var compactSidebar: Bool { model.sidebarCollapsed || narrowWindow }

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        HStack(spacing: 0) {
            // A floating sidebar (D43): inset from the window edges, the glow running underneath.
            Sidebar(model: model, compact: compactSidebar)
                .frame(width: compactSidebar ? Theme.compactSidebarWidth : Theme.sidebarWidth)
                .frame(maxHeight: .infinity)
                .navigationGlass(SmoothRect(), interactive: false)
                // The panel floats below the traffic lights and the sidebar toggle, never under them (D48).
                .padding(.top, MainWindowMetrics.titlebarInset)
                .padding([.leading, .bottom, .trailing], Sidebar.floatingInset)
            ScreenContent(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(Motion.smooth, value: compactSidebar)
        // One glow for the whole window, so navigating keeps the loop running instead of restarting it.
        .auroraBackdrop(height: 560)
        .environment(\.auroraActivity, aurora)
        .onAppear { aurora.wake() }
        .onChange(of: model.screen) { aurora.wake() }
        .background(Theme.windowBackground)
        .overlay(alignment: .top) { BannerStack(model: model) }
        // Trial days left / trial ended / couldn't verify (D104): small, dismissible, never in the way of reading.
        .overlay(alignment: .bottomTrailing) {
            VStack(alignment: .trailing, spacing: 8) {
                SetupNoticeBanner(model: model)
                UpdateBanner(model: model)
                LicenseBanner(model: model)
            }
            .frame(maxWidth: 520)
            .padding(16)
        }
        .ignoresSafeArea()
        .frame(minWidth: MainWindowMetrics.minimumSize.width, minHeight: MainWindowMetrics.minimumSize.height)
        .onGeometryChange(for: CGFloat.self) { proxy in
            min(max(proxy.size.width, MainWindowMetrics.compactSidebarThreshold - 1), MainWindowMetrics.compactSidebarThreshold + 200)
        } action: { thresholdWidth = $0 }
        .sheet(item: $model.pendingPreview) { preview in
            ApprovalSheet(model: model, preview: preview)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
                .environment(\.avatarImages, model.avatarImages)
        }
        .sheet(isPresented: $model.showsAcknowledgements) {
            AcknowledgementsSheet(model: model)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
        .sheet(item: $model.feedbackSelection) { _ in
            FeedbackSelectionSheet(model: model)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
        .sheet(item: $model.replyBatch) { batch in
            ReplyBatchSheet(model: model, batch: batch)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
                .environment(\.avatarImages, model.avatarImages)
        }
        .sheet(item: windowCheatSheet) { _ in
            TriageCheatSheet(showsAI: model.showsAIActions) { model.triageCheatSheet = nil }
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
        .snoozeChooser(model, surface: .window)
        .sheet(item: $model.ruleEditor) { context in
            RuleEditorSheet(model: model, context: context)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
                .environment(\.avatarImages, model.avatarImages)
        }
        .sheet(item: connectSheetBinding) { item in
            ConnectAccountSheet(model: model, kind: item.kind)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
                .environment(\.avatarImages, model.avatarImages)
        }
        .sheet(item: $model.screenGuide, onDismiss: { model.closeScreenGuide() }) { guide in
            ScreenGuideView(model: model, guide: guide)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
        .sheet(isPresented: $model.showsOnboarding) {
            OnboardingView(model: model)
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
                .environment(\.avatarImages, model.avatarImages)
        }
        .alert(
            "Open a link to \(model.pendingLinkConfirmation?.host ?? "another site")?",
            isPresented: linkConfirmationBinding,
            presenting: model.pendingLinkConfirmation
        ) { _ in
            Button("Open in Browser") { model.confirmPendingLink() }
            Button("Cancel", role: .cancel) { model.cancelPendingLink() }
        } message: { pending in
            Text("This link comes from provider data and points outside your connected accounts and known CI services:\n\(pending.url.absoluteString)")
        }
        .approvalConfirmation(model)
        .dynamicTypeSize(model.textSize.dynamicTypeSize)
        .environment(\.avatarImages, model.avatarImages)
        .defaultGlassButtons()
        // Palette colours resolve the dark style when drawn; a new identity redraws everything after a change.
        .id(model.darkStyle)
    }

    /// The `?` keyboard shortcut list, when it was asked for in the window (N2).
    private var windowCheatSheet: Binding<TriageSurface?> {
        Binding(
            get: { model.triageCheatSheet == .window ? .window : nil },
            set: { if $0 == nil { model.triageCheatSheet = nil } }
        )
    }

    private var linkConfirmationBinding: Binding<Bool> {
        Binding(
            get: { model.pendingLinkConfirmation != nil },
            set: { if !$0 { model.cancelPendingLink() } }
        )
    }

    private var connectSheetBinding: Binding<ConnectSheetItem?> {
        Binding(
            get: { model.connectSheetKind.map(ConnectSheetItem.init) },
            set: { model.connectSheetKind = $0?.kind }
        )
    }
}

/// The current screen, right of the sidebar.
struct ScreenContent: View {
    let model: AppModel

    var body: some View {
        // The "Review with AI" panel opens inside the screen (D72), not as a screen change.
        // Switching Reviews or Pull requests between grid and list cross-fades too (D74).
        let key = "\(model.screen)|\(model.selectedTaskID?.rawValue ?? "")|\(model.showsBoard)"
        ZStack {
            screen
                .id(key)
                .transition(Motion.screenTransition)
        }
        .animation(Motion.smooth, value: key)
    }

    @ViewBuilder
    private var screen: some View {
        switch model.screen {
        case .inbox:
            InboxScreen(model: model)
        case .reviews where model.viewMode(.reviews) == .grid:
            board(.reviews)
        case .changeRequests where model.viewMode(.pullRequests) == .grid:
            board(.pullRequests)
        case .reviews:
            TwoColumnScreen(model: model, key: "reviews", listWidth: 400, minListWidth: 380,
                            showsInspector: model.reviewHandoff != nil) {
                PullRequestBoard(model: model, key: .reviews, presentation: .list)
            } detail: {
                ChangeRequestDetail(model: model)
            } inspector: {
                ReviewAIPanel(model: model)
            }
        case .changeRequests:
            TwoColumnScreen(model: model, key: "pullRequests", listWidth: 380, minListWidth: 380,
                            showsInspector: model.reviewHandoff != nil) {
                PullRequestBoard(model: model, key: .pullRequests, presentation: .list)
            } detail: {
                ChangeRequestDetail(model: model)
            } inspector: {
                ReviewAIPanel(model: model)
            }
        case .tasks:
            if let record = model.task(model.selectedTaskID) {
                TaskDetailScreen(model: model, record: record)
                    .id(record.id)
            } else {
                TaskList(model: model)
            }
        case .rules:
            TwoColumnScreen(model: model, key: "rules", listWidth: 360, minListWidth: 300) {
                RuleList(model: model)
            } detail: {
                RuleDetail(model: model)
            }
        case .settings:
            TwoColumnScreen(model: model, key: "settings", listWidth: 250, minListWidth: 230, minDetailWidth: 600) {
                SettingsList(model: model)
            } detail: {
                SettingsDetail(model: model)
            }
        }
    }
}

extension ScreenContent {
    /// Reviews or Pull requests as a board, the opened pull request in a panel beside it (D74).
    private func board(_ key: BoardKey) -> some View {
        BoardScreen(model: model, key: "\(key.rawValue).boardDetail",
                    showsDetail: model.snapshot(id: model.selectedChangeRequestID) != nil,
                    showsInspector: model.reviewHandoff != nil) {
            PullRequestBoard(model: model, key: key)
        } detail: {
            ChangeRequestDetail(model: model)
        } inspector: {
            ReviewAIPanel(model: model)
        }
        .modifier(ArchiveConfirmation(model: model))
    }
}

/// A list column and a detail column below the invisible title bar, and optionally an inspector column on the
/// right (the "Review with AI" panel, D72), with a line to drag between neighbours (`SplitLayout`, D149). While the
/// inspector shows, the list folds away when the window has no room for all three at their minimums.
struct TwoColumnScreen<List: View, Detail: View, Inspector: View>: View {
    let model: AppModel
    /// Saves the dragged widths per screen.
    var key: String
    /// Default list width.
    var listWidth: CGFloat
    /// The narrowest the list content fits in (its filters and rows); dragging stops there.
    var minListWidth: CGFloat
    /// The narrowest the detail content fits in, when it needs more than `SplitMetrics.detail`.
    var minDetailWidth: CGFloat
    var showsInspector: Bool
    var list: List
    var detail: Detail
    var inspector: Inspector
    /// The line being dragged (saved when the drag ends).
    @State private var drag: SplitDrag?
    @Environment(\.textScale) private var textScale

    init(model: AppModel, key: String, listWidth: CGFloat, minListWidth: CGFloat, minDetailWidth: CGFloat = SplitMetrics.detail,
         showsInspector: Bool = false,
         @ViewBuilder list: () -> List, @ViewBuilder detail: () -> Detail, @ViewBuilder inspector: () -> Inspector) {
        self.model = model
        self.key = key
        self.listWidth = listWidth
        self.minListWidth = minListWidth
        self.minDetailWidth = minDetailWidth
        self.showsInspector = showsInspector
        self.list = list()
        self.detail = detail()
        self.inspector = inspector()
    }

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let layout = SplitLayout(total: total, columns: SplitColumn.listAndDetail(
                key: key, listWidth: listWidth, minListWidth: minListWidth, minDetailWidth: minDetailWidth,
                inspector: showsInspector, total: total, textScale: textScale), saved: model.splitWidths, drag: drag)
            HStack(spacing: 0) {
                if layout.shows(0) {
                    list
                        .padding(.top, MainWindowMetrics.contentTopInset - 8)
                        // Anchored left: content wider than the pane never spills over the sidebar.
                        .frame(width: layout.widths[0], alignment: .leading)
                        .frame(maxHeight: .infinity)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    SplitLine(model: model, layout: layout, total: total, line: 1, controlsLeading: true, drag: $drag)
                }
                if layout.shows(1) {
                    VStack(alignment: .leading, spacing: 4) {
                        // With the list folded away its chevron goes too: the detail carries it (D135).
                        if !layout.shows(0) { ScreenBackButton(model: model).padding(.leading, 16) }
                        // Anchored at the line: content wider than the pane never spills over the list.
                        detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                    .padding(.top, MainWindowMetrics.contentTopInset - 8)
                    // Set, not proposed: content that would rather be wide never pushes the inspector out of the window.
                    .frame(width: layout.widths[1], alignment: .leading)
                }
                if showsInspector {
                    HStack(spacing: 0) {
                        if layout.showsLine(before: 2) { SplitLine(model: model, layout: layout, total: total, line: 2, drag: $drag) }
                        inspector
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .frame(width: layout.widths[2], alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: total, alignment: .leading)
            .animation(Motion.smooth, value: showsInspector)
            .animation(Motion.smooth, value: layout.firstShown)
        }
    }
}

nonisolated extension SplitColumn {
    /// List | detail, and the "Review with AI" panel while it is open.
    static func listAndDetail(key: String, listWidth: CGFloat, minListWidth: CGFloat, minDetailWidth: CGFloat = SplitMetrics.detail,
                              inspector: Bool, total: CGFloat, textScale: CGFloat) -> [SplitColumn] {
        let list = SplitColumn(key: key, minimum: SplitMetrics.minimum(minListWidth, textScale: textScale), standard: listWidth)
        let detail = SplitColumn(key: "\(key).detail", minimum: SplitMetrics.minimum(minDetailWidth, textScale: textScale),
                                 standard: SplitMetrics.minimum(max(minDetailWidth, SplitMetrics.comfortableDetail), textScale: textScale),
                                 isFlexible: true)
        return [list, detail] + (inspector ? [SplitMetrics.reviewPanelColumn(key: "\(key).reviewPanel", total: total, textScale: textScale)] : [])
    }
}

extension TwoColumnScreen where Inspector == EmptyView {
    init(model: AppModel, key: String, listWidth: CGFloat, minListWidth: CGFloat, minDetailWidth: CGFloat = SplitMetrics.detail,
         @ViewBuilder list: () -> List, @ViewBuilder detail: () -> Detail) {
        self.init(model: model, key: key, listWidth: listWidth, minListWidth: minListWidth, minDetailWidth: minDetailWidth,
                  showsInspector: false,
                  list: list, detail: detail, inspector: { EmptyView() })
    }
}

/// Transient messages, top centre of the window.
struct BannerStack: View {
    let model: AppModel

    var body: some View {
        if !model.banners.isEmpty {
            VStack(spacing: 6) {
                ForEach(model.banners) { banner in
                    BannerView(banner: banner, onHold: { model.setBannerHeld(banner.id, $0) },
                               onAction: { withAnimation(Motion.smooth) { model.performBannerAction(banner) } }) {
                        model.dismissBanner(banner.id)
                    }
                }
            }
            .frame(maxWidth: 560)
            .padding(.top, 14)
        }
    }
}

public enum MainWindowColumn: String, Sendable, CaseIterable {
    case sidebar, content, detail
}

struct ConnectSheetItem: Identifiable {
    var kind: ProviderKind
    var id: String { kind.rawValue }
}

/// Placeholder shown when nothing is selected.
struct NothingSelected: View {
    var title: String
    var symbol: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .scaledFont(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            Text(title)
                .scaledFont(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .scaledFont(Theme.body)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
