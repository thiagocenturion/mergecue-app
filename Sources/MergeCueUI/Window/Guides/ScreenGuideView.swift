import MergeCueCore
import SwiftUI

/// A screen's guide (D132): its use cases on the left, the chosen one's video on the right. One click, Return or Esc
/// closes it.
public struct ScreenGuideView: View {
    let model: AppModel
    let guide: ScreenGuide
    @State private var selection: String
    @FocusState private var listFocused: Bool
    @Environment(\.textScale) private var textScale

    init(model: AppModel, guide: ScreenGuide, selection: String? = nil) {
        self.model = model
        self.guide = guide
        _selection = State(initialValue: selection ?? guide.cases.first?.id ?? "")
    }

    /// For the snapshot tool: the guide of `screen` with one use case chosen, still pictures instead of videos.
    public static func snapshot(model: AppModel, screen: MainScreen, index: Int = 0) -> AnyView {
        guard let guide = ScreenGuide.make(for: screen, mode: model.guideMode) else { return AnyView(EmptyView()) }
        let chosen = guide.cases[min(index, guide.cases.count - 1)].id
        return AnyView(ScreenGuideView(model: model, guide: guide, selection: chosen).environment(\.guideVideosPlay, false))
    }

    private var chosen: ScreenGuideCase? { guide.cases.first { $0.id == selection } ?? guide.cases.first }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 18)
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(guide.cases) { item in row(item) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onMoveCommand { direction in
                    if direction == .down { move(1) } else if direction == .up { move(-1) }
                }
                footer
                    .padding(.top, 16)
            }
            .padding(24)
            .frame(width: 340 * min(textScale, 1.15))
            if let chosen {
                GuideVideo(clip: chosen.clip, label: chosen.title)
                    .id(chosen.clip)
                    .transition(.opacity)
                    .overlay(alignment: .bottomLeading) {
                        Text("Sample data")
                            .scaledFont(Theme.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(14)
                            .accessibilityHidden(true)
                    }
                    .frame(width: 540, height: 540)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    .padding([.vertical, .trailing], 16)
            }
        }
        .frame(height: 572)
        .background(Theme.panel)
        .onAppear { listFocused = true }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: guide.screen.symbol)
                    .accessibilityHidden(true)
                Text(guide.screen.title)
            }
            .scaledFont(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.accentText)
            Text(guide.headline)
                .scaledFont(.system(size: 21, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Open this again with the ? button at the top right.")
                .scaledFont(Theme.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.closeScreenGuide() } label: { Text("Got It").frame(maxWidth: .infinity) }
                .buttonStyle(GradientButtonStyle(fullWidth: true))
                .keyboardShortcut(.defaultAction)
        }
        .background {
            Button("Close") { model.closeScreenGuide() }
                .keyboardShortcut(.cancelAction)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// A use case; the chosen one shows its text.
    private func row(_ item: ScreenGuideCase) -> some View {
        let isChosen = item.id == chosen?.id
        return Button { choose(item.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .scaledFont(.system(size: 14, weight: isChosen ? .semibold : .medium))
                        .foregroundStyle(isChosen ? Theme.textPrimary : Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                    if let feature = item.feature, !model.allows(feature) { Chip(text: "Pro") }
                    Spacer(minLength: 0)
                }
                if isChosen {
                    Text(item.text)
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(isChosen ? Theme.surfaceSelected : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.text)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choose(_ id: String) {
        withAnimation(Motion.smooth) { selection = id }
    }

    private func move(_ step: Int) {
        guard let index = guide.cases.firstIndex(where: { $0.id == chosen?.id }), guide.cases.indices.contains(index + step) else { return }
        choose(guide.cases[index + step].id)
    }
}
