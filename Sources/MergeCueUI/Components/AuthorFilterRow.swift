import MergeCueCore
import SwiftUI

/// The author filter (D67): the list's authors as a row of slightly overlapping avatars. Click one to show only their
/// pull/merge requests, click more to add them, click a selected one again to remove it. Resting on an avatar lifts it
/// above its neighbours and, after a moment, names the author beside the row (and in the tooltip).
struct AuthorFilterRow: View {
    let options: [AuthorOption]
    @Binding var selection: Set<AuthorKey>
    /// Avatars shown before the rest fold into a "+N" menu.
    var maxVisible = 9
    var size: CGFloat = 26

    @State private var hovered: String?
    /// The author named beside the row: set a moment after the pointer rests on an avatar.
    @State private var named: String?
    @State private var nameTask: Task<Void, Never>?

    /// How far each avatar slides under the previous one: enough to read as a stack, never enough to hide a face.
    private var overlap: CGFloat { (size * 0.22).rounded() }

    var body: some View {
        let visible = Array(options.prefix(maxVisible))
        let folded = Array(options.dropFirst(maxVisible))
        HStack(spacing: 10) {
            HStack(spacing: -overlap) {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, option in
                    avatar(option)
                        // Earlier avatars sit on top, the hovered one above all.
                        .zIndex(hovered == option.id ? 1_000 : Double(visible.count - index))
                }
                if !folded.isEmpty {
                    overflowMenu(folded)
                        .zIndex(0)
                }
            }
            .padding(.vertical, 3)
            caption
                .frame(maxWidth: .infinity, alignment: .leading)
            if !selection.isEmpty {
                Button("Clear") {
                    withAnimation(Motion.snappy) { selection = [] }
                }
                .buttonStyle(.plain)
                .scaledFont(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accentText)
                .accessibilityLabel("Show every author")
                .transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Authors")
        .onDisappear { nameTask?.cancel() }
    }

    private func avatar(_ option: AuthorOption) -> some View {
        let isSelected = option.isSelected(in: selection)
        let isDimmed = !selection.isEmpty && !isSelected
        let isHovered = hovered == option.id
        return Button {
            withAnimation(Motion.snappy) {
                if isSelected { selection.subtract(option.keys) } else { selection.formUnion(option.keys) }
            }
        } label: {
            PersonAvatar(person: option.person, size: size)
                .saturation(isDimmed && !isHovered ? 0.2 : 1)
                .opacity(isDimmed && !isHovered ? 0.5 : 1)
                // A ring in the window colour separates overlapping faces; the selected ones get the accent.
                .padding(2)
                .background(Circle().fill(Theme.windowBackground))
                .overlay(Circle().strokeBorder(isSelected ? Theme.accent : .clear, lineWidth: 2))
                .scaleEffect(isHovered ? 1.12 : 1)
                .offset(y: isHovered ? -1.5 : 0)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .help(option.detail)
        .onHover { inside in hover(inside ? option.id : nil, leaving: option.id) }
        .animation(Motion.hover, value: isHovered)
        .accessibilityLabel(option.detail)
        .accessibilityHint(isSelected ? "Removes this author from the filter" : "Shows this author's pull requests")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func overflowMenu(_ folded: [AuthorOption]) -> some View {
        let selectedInside = folded.contains { $0.isSelected(in: selection) }
        return Menu {
            ForEach(folded) { option in
                Toggle(option.detail, isOn: Binding(
                    get: { option.isSelected(in: selection) },
                    set: { isOn in
                        if isOn { selection.formUnion(option.keys) } else { selection.subtract(option.keys) }
                    }
                ))
            }
        } label: {
            Text("+\(folded.count)")
                .scaledFont(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(selectedInside ? Theme.accentText : Theme.textSecondary)
                .frame(width: size, height: size)
                .background(Circle().fill(selectedInside ? Theme.accent.opacity(0.16) : Theme.surfaceRaised))
                .padding(2)
                .background(Circle().fill(Theme.windowBackground))
                .overlay(Circle().strokeBorder(selectedInside ? Theme.accent : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(folded.count) more author\(folded.count == 1 ? "" : "s")")
        .accessibilityLabel("\(folded.count) more authors")
    }

    /// The hovered author's name and count, else who is selected, else "All authors".
    @ViewBuilder
    private var caption: some View {
        let byKey = Dictionary(options.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        Group {
            if let named, let option = byKey[named] {
                Text(option.detail)
                    .foregroundStyle(Theme.textPrimary)
            } else if !selection.isEmpty {
                Text(Self.selectedSummary(options.filter { $0.isSelected(in: selection) }))
                    .foregroundStyle(Theme.accentText)
            } else {
                Text("All authors")
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .scaledFont(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .truncationMode(.tail)
        .contentTransition(.opacity)
        .animation(Motion.hover, value: named)
        .accessibilityHidden(true)
    }

    /// "Mona", "Mona and Sam", "Mona, Sam and 2 more"; "Selected authors" when none of them is in the list any more.
    static func selectedSummary(_ selected: [AuthorOption]) -> String {
        let names = selected.map { $0.isYou ? "You" : Self.firstName($0.person) }
        switch names.count {
        case 0: return "Selected authors"
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
    }

    static func firstName(_ person: Person) -> String {
        guard let display = person.displayName, let first = display.split(separator: " ").first else { return person.username }
        return String(first)
    }

    private func hover(_ key: String?, leaving: String) {
        if key == nil, hovered != leaving { return }
        withAnimation(Motion.hover) { hovered = key }
        nameTask?.cancel()
        guard let key else {
            named = nil
            return
        }
        // Moving across the row does not flicker names; resting on one names it.
        nameTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            named = key
        }
    }
}
