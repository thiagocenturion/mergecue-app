import MergeCueCore
import SwiftUI

/// One detail tab: id, title, provider and whether it has something unread.
struct DetailTab: Identifiable, Hashable {
    var id: String
    var title: String
    var providerKind: ProviderKind
    var isUnread = false
}

/// The tab strip above the detail panel (D48): glass capsules with a close button each, the active one tinted, and
/// a button at the right end that closes them all (D73). Tabs are turned off in Settings, not here.
struct DetailTabBar: View {
    var tabs: [DetailTab]
    var selected: String?
    var onSelect: (String) -> Void
    var onClose: (String) -> Void
    var onCloseAll: () -> Void
    @SwiftUI.Namespace private var highlight

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(tabs) { tab in
                            DetailTabChip(tab: tab, isSelected: tab.id == selected, onSelect: { onSelect(tab.id) },
                                          onClose: { withAnimation(Motion.smooth) { onClose(tab.id) } })
                                .id(tab.id)
                                .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity),
                                                        removal: .scale(scale: 0.85).combined(with: .opacity)))
                        }
                    }
                    .padding(.horizontal, 2)
                }
                // Tabs past either end fade out instead of being cut in a hard line (B7), and the selected tab is
                // scrolled into view when it changes.
                .scrollEdgeFade(.horizontal, length: 24)
                // Room for the chips' glass and shadow inside the horizontal scroll view (it clips to its bounds).
                .shadowRail()
                .scrollIndicators(.never)
                .animation(Motion.smooth, value: tabs.map(\.id))
                .onAppear { if let selected { proxy.scrollTo(selected) } }
                .onChange(of: selected) { _, id in
                    guard let id else { return }
                    withAnimation(Motion.smooth) { proxy.scrollTo(id) }
                }
            }
            Button { withAnimation(Motion.smooth) { onCloseAll() } } label: {
                Image(systemName: "xmark.circle")
            }
            .buttonStyle(IconButtonStyle(size: 26, filled: false))
            .help("Close all tabs (⌥⌘W)")
            .accessibilityLabel("Close all tabs")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Open details")
    }
}

private struct DetailTabChip: View {
    var tab: DetailTab
    var isSelected: Bool
    var onSelect: () -> Void
    var onClose: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 6) {
                    ProviderGlyph(kind: tab.providerKind, size: 13)
                    Text(UIFormat.untrustedDisplay(tab.title))
                        .scaledFont(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: 150, alignment: .leading)
                    if tab.isUnread {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .scaledFont(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(isHovering || isSelected ? Theme.surfaceHover : .clear))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .help(isSelected ? "Close tab (⌘W)" : "Close tab")
            .accessibilityLabel("Close \(tab.title)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .frame(minHeight: 28)
        .glassShape(Capsule(), tint: isSelected ? Theme.accent : nil, fallback: isSelected ? Theme.surfaceSelected : Theme.surface)
        .onHover { isHovering = $0 }
    }
}

/// The first time a detail opens: "Open details in tabs?" with Use Tabs / Not Now (D48).
struct DetailTabsPrompt: View {
    let model: AppModel

    var body: some View {
        // The detail panel can be narrow: the buttons go under the text rather than squeezing it to a word per line.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                icon
                text.frame(minWidth: 240, idealWidth: 240, maxWidth: .infinity, alignment: .leading)
                buttons
            }
            HStack(alignment: .top, spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 10) {
                    text
                    buttons
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 12)
        .glassCard(tint: Theme.accent)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var icon: some View {
        Image(systemName: "rectangle.stack")
            .scaledFont(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.accentText)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Theme.accentText.opacity(0.14)))
            .accessibilityHidden(true)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Open details in tabs?")
                .scaledFont(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Keep several pull requests open and switch between them. You can turn this off in Settings.")
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button("Not Now") { withAnimation(Motion.smooth) { model.detailTabsEnabled = false } }
                .buttonStyle(SecondaryButtonStyle(size: .small))
            Button("Use Tabs") { withAnimation(Motion.smooth) { model.detailTabsEnabled = true } }
                .buttonStyle(GradientButtonStyle(size: .small))
        }
        .fixedSize()
    }
}
