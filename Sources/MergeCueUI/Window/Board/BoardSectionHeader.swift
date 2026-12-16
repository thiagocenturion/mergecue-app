import MergeCueCore
import SwiftUI

/// A block's header (D74). A group's shows its colour, name (double-click to rename) and count; one of the screen's
/// sections shows its title and hint like the list's lane headers. On the board each block has its own grid/list
/// switch. The menu moves the block (the keyboard's way to do what dragging the header does), and for a group
/// renames, recolours or deletes it.
struct BoardSectionHeader: View {
    let model: AppModel
    let key: BoardKey
    let section: BoardSection
    var presentation: BoardPresentation
    /// The board's rows as shown, for the move items (passed in so headers don't each rebuild the board).
    var rows: [[String]]
    var isCollapsed: Bool
    @Binding var renamingGroupID: String?
    @State private var draftName = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                withAnimation(Motion.smooth) { model.toggleBoardSection(section, in: key) }
            } label: {
                Image(systemName: "chevron.right")
                    .scaledFont(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCollapsed ? "Expand \(section.title)" : "Collapse \(section.title)")
            if let group = section.group {
                Circle()
                    .fill(group.color.color)
                    .frame(width: 10, height: 10)
                    .shadow(color: group.color.color.opacity(0.6), radius: 4)
                    .accessibilityHidden(true)
                if renamingGroupID == group.id {
                    TextField("Group name", text: $draftName)
                        .textFieldStyle(.plain)
                        .scaledFont(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .focused($nameFocused)
                        .frame(maxWidth: 320)
                        .onAppear {
                            draftName = group.name
                            nameFocused = true
                        }
                        .onSubmit { commitRename(group) }
                        .onExitCommand { renamingGroupID = nil }
                        .onChange(of: nameFocused) { _, focused in if !focused { commitRename(group) } }
                } else {
                    Text(group.name)
                        .scaledFont(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .onTapGesture(count: 2) { renamingGroupID = group.id }
                        .help("Double-click to rename. Drag to move the group.")
                }
                CountBadge(count: section.ids.count)
            } else if case .auto(let auto) = section.kind {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(auto.title)
                            .scaledFont(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        CountBadge(count: section.ids.count, highlighted: auto.id == ReviewLane.toReview.rawValue && !section.ids.isEmpty)
                    }
                    if let hint = auto.hint {
                        Text(hint)
                            .scaledFont(.system(size: 11.5))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                }
                .help("Drag to move this section between groups or beside one.")
            }
            Spacer(minLength: 0)
            if presentation == .grid {
                ViewModeToggle(mode: Binding(
                    get: { model.isBoardBlockList(section.id, in: key) ? .list : .grid },
                    set: { mode in withAnimation(Motion.smooth) { model.setBoardBlockList(section.id, mode == .list, in: key) } }
                ), compact: true)
            }
            menu
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(section.title), \(section.ids.count)")
        .accessibilityAddTraits(.isHeader)
    }

    private func commitRename(_ group: BoardGroup) {
        guard renamingGroupID == group.id else { return }
        model.updateBoard(key) { $0.renameGroup(group.id, to: draftName) }
        renamingGroupID = nil
    }

    private var menu: some View {
        Menu {
            if let group = section.group {
                Button("Rename") { renamingGroupID = group.id }
                Menu("Color") {
                    ForEach(BoardGroupColor.allCases) { color in
                        Button {
                            withAnimation(Motion.smooth) { model.updateBoard(key) { $0.recolorGroup(group.id, color) } }
                        } label: {
                            if color == group.color { Label(color.displayName, systemImage: "checkmark") } else { Text(color.displayName) }
                        }
                    }
                }
                Divider()
            }
            if key == .pullRequests, section.autoID == AppModel.recentFinishedSectionID {
                FinishedSectionMenuItems(model: model, ids: section.ids)
                Divider()
            }
            let layout = model.boardLayout(key)
            shiftButton("Move Up", .up, enabled: layout.canShift(section.id, .up, shown: rows))
            shiftButton("Move Down", .down, enabled: layout.canShift(section.id, .down, shown: rows))
            if presentation == .grid {
                shiftButton("Move Left", .left, enabled: layout.canShift(section.id, .left, shown: rows))
                shiftButton("Move Right", .right, enabled: layout.canShift(section.id, .right, shown: rows))
            }
            if let group = section.group {
                Divider()
                Button("Delete Group", role: .destructive) {
                    withAnimation(Motion.smooth) { model.updateBoard(key) { $0.deleteGroup(group.id) } }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .modifier(IconButtonLook(size: 26, filled: false))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(section.group != nil ? "Group options. Deleting a group keeps its pull requests."
              : section.autoID == AppModel.recentFinishedSectionID && key == .pullRequests ? "Archive or move this section"
              : "Move this section")
        .accessibilityLabel("\(section.title) options")
    }

    private func shiftButton(_ title: String, _ shift: BoardShift, enabled: Bool) -> some View {
        Button(title) { withAnimation(Motion.smooth) { model.shiftBoardBlock(section.id, shift, in: key) } }
            .disabled(!enabled)
    }
}

extension BoardGroupColor {
    var color: Color {
        switch self {
        case .blue: Theme.blue
        case .violet: Theme.violet
        case .cyan: Theme.cyan
        case .mint: Theme.mint
        case .amber: Theme.waiting
        case .rose: Theme.needs
        }
    }
}

/// "Recently merged and closed" (D81): archive every card in it, and how long cards stay before they are archived.
struct FinishedSectionMenuItems: View {
    let model: AppModel
    let ids: [String]

    var body: some View {
        Button {
            withAnimation(Motion.smooth) { model.archivePullRequests(ids) }
        } label: {
            Label("Archive All", systemImage: "archivebox")
        }
        .disabled(ids.isEmpty)
        Menu("Archive After") {
            ForEach(FinishedWindow.allCases) { window in
                Button {
                    withAnimation(Motion.smooth) { model.setFinishedWindow(window) }
                } label: {
                    if window == model.finishedPullRequests.window { Label(window.title, systemImage: "checkmark") } else { Text(window.title) }
                }
            }
        }
    }
}
