import MergeCueCore
import SwiftUI

/// The menu bar popover: header (app tile, "Your PRs at a glance", sync state), account problems, the sections
/// Needs you / In progress (waiting for an agent or being worked on) / Ready (top 3 each, collapsible) and the footer
/// (Open MergeCue, Refresh, Pause notifications, Settings).
/// Keyboard: ↑/↓ select, Return or Space open the selected row's details, ⌘↩ runs its primary action, ⌘R refreshes,
/// ⌘, opens Settings, ⌘O opens the window, Esc closes. The global shortcut (Settings › General) opens it from any app.
public struct PopoverView: View {
    let model: AppModel
    var onClose: () -> Void
    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var voiceOverFocus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentHeight: CGFloat = 320
    @State private var topHeight: CGFloat = 90
    @State private var bottomHeight: CGFloat = 64

    public init(model: AppModel, onClose: @escaping () -> Void = {}) {
        self.model = model
        self.onClose = onClose
    }

    private var maxScrollHeight: CGFloat {
        max(220, Theme.popoverMaxHeight - topHeight - bottomHeight - 2)
    }

    /// The popover widens a little with larger text (the full scale would crowd the menu bar).
    private var width: CGFloat {
        let scale = Theme.textScale(for: model.textSize.dynamicTypeSize)
        return (Theme.popoverWidth * (1 + (scale - 1) * 0.6)).rounded()
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                if model.isLoaded && model.state.accounts.isEmpty {
                    OnboardingPrompt(model: model)
                } else {
                    sectionsScroll
                }
            }
            .scrollHeader(fills: false) {
                VStack(spacing: 0) {
                    PopoverHeader(model: model)
                    AccountProblemsStrip(model: model)
                    if !model.banners.isEmpty || model.handoffOffer != nil || model.showsMoveToApplications || model.showsGitNotice {
                        VStack(spacing: 8) {
                            SetupNoticeBanner(model: model)
                            ForEach(model.banners) { banner in
                                BannerView(banner: banner, onHold: { model.setBannerHeld(banner.id, $0) },
                                           onAction: { withAnimation(Motion.smooth) { model.performBannerAction(banner) } }) {
                                    model.dismissBanner(banner.id)
                                }
                            }
                            if let offer = model.handoffOffer {
                                HandoffCallout(model: model, offer: offer)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }
                }
                // Room for the blur's transition, so the last row stays readable over scrolled text.
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
            }
            // A floating footer bar, like the window's floating sidebar (D43).
            PopoverFooter(model: model)
                .navigationGlass(Capsule(), interactive: false)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .padding(.top, 4)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
        }
        .frame(width: width)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                Theme.popoverBackground
                AuroraGlow(opacity: 0.55).frame(height: 260)
            }
            .ignoresSafeArea()
        }
        // The container takes keyboard focus for ↑/↓/Return; the selected row shows it (a 2 pt focus ring)
        // instead of a system ring around the whole popover.
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.downArrow) {
            model.movePopoverSelection(by: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            model.movePopoverSelection(by: -1)
            return .handled
        }
        .onKeyPress(keys: [.return, .space], phases: .down) { press in
            guard model.popoverSelection != nil else { return .ignored }
            if press.key == .return && press.modifiers.contains(.command) {
                Task { await model.activatePopoverSelection() }
            } else if press.modifiers.isEmpty {
                model.openPopoverSelection()
            } else {
                return .ignored
            }
            return .handled
        }
        // Single-key triage on the selected row (N2): E, S, U, F, O, J/K and `?`.
        .onKeyPress(phases: .down) { press in
            guard let command = TriageCommand.from(press) else { return .ignored }
            switch command {
            case .next: model.movePopoverSelection(by: 1)
            case .previous: model.movePopoverSelection(by: -1)
            default:
                return model.handleTriageKey(command, on: model.popoverTriageTarget, surface: .popover) ? .handled : .ignored
            }
            return .handled
        }
        .overlay { popoverTriageOverlay }
        .onExitCommand(perform: onClose)
        .onAppear { isFocused = true }
        .onChange(of: model.popoverPresentationCount) { _, _ in isFocused = true }
        .onChange(of: model.popoverSelection) { _, id in
            if let id { voiceOverFocus = id }
        }
        .dynamicTypeSize(model.textSize.dynamicTypeSize)
        .environment(\.avatarImages, model.avatarImages)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("MergeCue")
        .defaultGlassButtons()
        .id(model.darkStyle)
    }

    /// The `?` shortcut list and the S key's snooze choice, drawn over the popover (N2).
    @ViewBuilder
    private var popoverTriageOverlay: some View {
        if model.triageCheatSheet == .popover {
            ZStack {
                Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { model.triageCheatSheet = nil }
                TriageCheatSheet(showsAI: model.showsAIActions, compact: true) { model.triageCheatSheet = nil }
                    .cardSurface()
                    .padding(20)
            }
            .transition(.opacity)
        } else if model.snoozeRequest?.surface == .popover {
            ZStack {
                Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { model.snoozeRequest = nil }
                SnoozeChoiceCard(model: model)
                    .padding(20)
            }
            .transition(.opacity)
        }
    }

    private var sectionsScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    // Approvals of your own PRs; the Reviews tab is about others' PRs only (D54).
                    if !model.popoverShowsReviewLanes { ApprovalHighlights(model: model, compact: true) }
                    switch model.popoverTab {
                    case .inbox:
                        PopoverScopeChips(model: model)
                        if model.inboxFilter.scope == .reviewing {
                            // Reviews filter (D56): the review lanes instead of Needs you / In progress / Ready.
                            PopoverReviewList(model: model)
                                .transition(.opacity)
                        } else {
                            ForEach(PopoverSection.allCases) { section in
                                PopoverSectionView(model: model, section: section, voiceOverFocus: $voiceOverFocus)
                            }
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                        }
                    case .pullRequests:
                        PopoverPullRequestList(model: model)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    case .reviews:
                        PopoverReviewList(model: model)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .animation(Motion.smooth, value: model.popoverTab)
                .animation(Motion.smooth, value: model.inboxFilter.scope)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 18)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Rows scrolling under the header or above the footer fade out instead of ending in a hard line (B7).
            .scrollEdgeFade()
            // A row lights up once the list rests, not each one that passes under the pointer (D139).
            .hoverWaitsForScroll()
            .frame(height: min(contentHeight, maxScrollHeight))
            .onChange(of: model.popoverSelection) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }
}
