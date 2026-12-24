import SwiftUI

/// The filter icon beside a search field (D152): as tall as the field, with the number of filters in use. It opens a
/// panel that stays open while several are picked.
struct FilterButton<Footer: View>: View {
    var activeCount: Int
    /// Built only while the panel is open: the counts run over the whole list.
    var sections: () -> [FilterSection]
    var onClear: () -> Void
    @ViewBuilder var footer: Footer

    @State private var isPresented = false

    var body: some View {
        let isActive = activeCount > 0
        Button { isPresented.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease")
                    .scaledFont(.system(size: 14, weight: .medium))
                if isActive {
                    Text(verbatim: "\(activeCount)")
                        .scaledFont(.system(size: 12, weight: .semibold).monospacedDigit())
                }
            }
            .foregroundStyle(isActive ? Theme.accentText : Theme.textSecondary)
            .padding(.horizontal, isActive ? 11 : 0)
            // The search field's height, which grows with the text size.
            .frame(minWidth: 36, minHeight: 36, maxHeight: .infinity)
            .background(Capsule().fill(isActive ? Theme.accent.opacity(0.14) : .clear))
            .navigationGlass(Capsule(), isFilled: isActive)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help("Filter the list")
        .accessibilityLabel("Filters")
        .accessibilityValue(isActive ? "\(activeCount) in use" : "None in use")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            FilterPanel(sections: sections(), canClear: isActive, onClear: onClear) { footer }
        }
    }
}

/// The panel behind the filter icon: groups of choices that switch on and off, each with what it would show.
struct FilterPanel<Footer: View>: View {
    var sections: [FilterSection]
    var canClear: Bool
    var onClear: () -> Void
    @ViewBuilder var footer: Footer

    static var width: CGFloat { 460 }
    @State private var contentHeight: CGFloat = 480

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Filters")
                    .scaledFont(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Clear All") { withAnimation(Motion.snappy) { onClear() } }
                    .buttonStyle(.plain)
                    .scaledFont(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .opacity(canClear ? 1 : 0)
                    .disabled(!canClear)
                    .accessibilityHidden(!canClear)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(sections) { section in
                        FilterPanelGroup(section: section)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // More below shows as a fade, not a panel that seems to end.
            .scrollEdgeFade()
            .frame(height: min(contentHeight, 540))
            if Footer.self != EmptyView.self {
                Rectangle().fill(Theme.divider).frame(height: 1)
                footer
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
            }
        }
        .frame(width: Self.width)
    }
}

/// One group of the panel. A long list of repositories folds after the first ones.
private struct FilterPanelGroup: View {
    let section: FilterSection
    @State private var showsAll = false
    private let foldLimit = 12

    var body: some View {
        let folds = section.choices.count > foldLimit && !showsAll
        // A picked choice never folds away.
        let shown = folds ? section.choices.enumerated().filter { $0.offset < foldLimit || $0.element.isOn }.map(\.element) : section.choices
        VStack(alignment: .leading, spacing: 8) {
            Text(section.title)
                .scaledFont(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: 6) {
                ForEach(shown) { FilterChoiceButton(choice: $0) }
                if folds {
                    Button("Show all \(section.choices.count)") { showsAll = true }
                        .buttonStyle(.plain)
                        .scaledFont(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 28)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(section.title)
    }
}

private struct FilterChoiceButton: View {
    let choice: FilterChoice

    var body: some View {
        Button { withAnimation(Motion.snappy) { choice.toggle() } } label: {
            HStack(spacing: 5) {
                if let symbol = choice.symbol {
                    Image(systemName: symbol)
                        .scaledFont(.system(size: 10.5, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(choice.title).lineLimit(1)
                if let count = choice.count {
                    Text(verbatim: "\(count)")
                        .monospacedDigit()
                        .foregroundStyle(choice.isOn ? Color.white.opacity(0.85) : Theme.textTertiary)
                }
            }
            .scaledFont(.system(size: 12, weight: .medium))
            .foregroundStyle(choice.isOn ? Color.white : Theme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(minHeight: 28)
            .frame(maxWidth: FilterPanel<EmptyView>.width - 36)
            .background {
                if choice.isOn {
                    Capsule().fill(LinearGradient(colors: Palette.selectedChipStops.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
                } else {
                    Capsule().fill(Theme.controlFill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(choice.isUnavailable)
        .opacity(choice.isUnavailable ? 0.4 : 1)
        .accessibilityLabel(choice.count.map { "\(choice.title), \($0)" } ?? choice.title)
        .accessibilityAddTraits(choice.isOn ? [.isSelected] : [])
    }
}

/// The filters in use, as chips that remove them. They wrap; nothing shows without a filter.
struct AppliedFilterChips: View {
    var filters: [AppliedFilter]
    var onClear: () -> Void

    var body: some View {
        FlowLayout(spacing: 6, centersRows: true) {
            ForEach(filters) { filter in
                Button { withAnimation(Motion.snappy) { filter.remove() } } label: {
                    HStack(spacing: 5) {
                        if let symbol = filter.symbol {
                            Image(systemName: symbol).scaledFont(.system(size: 10.5, weight: .semibold))
                        }
                        Text(filter.title).lineLimit(1).truncationMode(.middle).frame(maxWidth: 240)
                            .fixedSize(horizontal: true, vertical: false)
                        Image(systemName: "xmark")
                            .scaledFont(.system(size: 8.5, weight: .bold))
                            .opacity(0.75)
                            .padding(.leading, 1)
                    }
                    .scaledFont(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .frame(minHeight: 26)
                    .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .help("Remove this filter")
                .accessibilityLabel("Remove filter \(filter.title)")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            if filters.count > 1 {
                Button("Clear All") { withAnimation(Motion.snappy) { onClear() } }
                    .buttonStyle(.plain)
                    .scaledFont(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 26)
                    .contentShape(Rectangle())
                    .help("Remove these filters")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filters in use")
    }
}
