import MergeCueCore
import SwiftUI

/// How the board is shown: a grid of blocks (the default) or the list column next to the detail (D74).
enum BoardPresentation {
    case grid, list
}

/// A block of the board (a group or one of the screen's sections): its header, then its cards in columns or as a
/// list. A group sits in a tray of its colour. While another block is dragged, the whole block becomes a drop target
/// whose nearest edge says where that block lands.
struct BoardSectionView: View {
    let model: AppModel
    let key: BoardKey
    let section: BoardSection
    let content: BoardContent
    /// The board's cards built so far (`BoardMountGate`, D79); the others are placeholders until they scroll into
    /// view.
    var mounted: Set<String>? = nil
    var mountGate: BoardMountGate? = nil
    let session: BoardDragSession
    @Binding var renamingGroupID: String?
    var boardFocused: FocusState<Bool>.Binding
    @State private var size: CGSize = .zero


    var body: some View {
        let isCollapsed = model.isBoardSectionCollapsed(section, in: key)
        let isTarget = session.tileID != nil && session.targetSectionID == section.id
        let isList = model.isBoardBlockList(section.id, in: key)
        VStack(alignment: .leading, spacing: 14) {
            if section.hasHeader {
                BoardSectionHeader(model: model, key: key, section: section, presentation: .grid, rows: content.rows, isCollapsed: isCollapsed,
                                   renamingGroupID: $renamingGroupID)
                    .onDrag {
                        session.end()
                        session.blockID = section.id
                        return NSItemProvider(object: section.title as NSString)
                    }
                    .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
            }
            if !isCollapsed {
                if section.tiles.isEmpty {
                    BoardSectionEmpty(section: section)
                } else if isList {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(section.tiles.enumerated()), id: \.element.id) { index, tile in
                            tileOrPlaceholder(tile, isList: true)
                                .transition(Motion.boardTransition)
                                .appearStaggered(index)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    BoardMasonryLayout {
                        ForEach(Array(section.tiles.enumerated()), id: \.element.id) { index, tile in
                            tileOrPlaceholder(tile, isList: false)
                                .transition(Motion.boardTransition)
                                .appearStaggered(index)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(section.group == nil ? 0 : 16)
        .background { tray(isTarget: isTarget) }
        .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay {
            // While a block is dragged, this block takes the drop as a whole (its cards don't).
            if let dragged = session.blockID, dragged != section.id {
                Color.clear
                    .contentShape(Rectangle())
                    .onDrop(of: BoardDrop.types, delegate: BoardBlockDropDelegate(
                        model: model, key: key, session: session, block: section.id,
                        edge: { BoardEdge.at($0, in: size, allowsColumns: true) }))
            }
        }
        .overlay {
            if let target = session.blockTarget, target.block == section.id {
                BlockDropIndicator(edge: target.edge)
            }
        }
        .opacity(session.blockID == section.id ? 0.45 : 1)
        .scaleEffect(session.blockID == section.id ? 0.985 : 1)
        .animation(Motion.hover, value: session.blockID == section.id)
    }

    @ViewBuilder
    private func tray(isTarget: Bool) -> some View {
        if let group = section.group {
            let color = group.color.color
            SmoothRect(radius: 40)
                .fill(color.opacity(isTarget ? 0.13 : 0.06))
                .overlay(SmoothRect(radius: 40).strokeBorder(color.opacity(isTarget ? 0.7 : 0.22), lineWidth: isTarget ? 2 : 1))
                .animation(Motion.hover, value: isTarget)
        } else if isTarget {
            SmoothRect(radius: 40)
                .strokeBorder(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                .padding(-10)
        }
    }

    /// The card, or (not built yet, D79) a placeholder of its height that builds it when it scrolls into view. The
    /// placeholder still takes dropped cards, and carries the card's id for the keyboard's scrolling.
    @ViewBuilder
    private func tileOrPlaceholder(_ tile: BoardTile, isList: Bool) -> some View {
        if let mountGate, let mounted, !mounted.contains(tile.id) {
            Color.clear
                .frame(height: isList ? 150 : mountGate.estimatedHeight(tile))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onScrollVisibilityChange(threshold: 0.01) { visible in if visible { mountGate.build(tile.id) } }
                .onDrop(of: BoardDrop.types, delegate: BoardTileDropDelegate(model: model, key: key, session: session, target: tile, section: section))
                .id(tile.id)
                .accessibilityHidden(true)
        } else {
            tileView(tile, isList: isList)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mountGate?.remember(tile.id, height: $0) }
        }
    }

    private func tileView(_ tile: BoardTile, isList: Bool) -> some View {
        BoardTileView(model: model, key: key, tile: tile, section: section, content: content, session: session, isList: isList,
                      groupColor: nil, renamingGroupID: $renamingGroupID, boardFocused: boardFocused)
    }
}

/// An empty block: a group asks for cards, a lane says it's clear.
struct BoardSectionEmpty: View {
    let section: BoardSection

    var body: some View {
        switch section.kind {
        case .group:
            HStack(spacing: 8) {
                Image(systemName: "hand.draw")
                Text("Drag cards here")
            }
            .scaledFont(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .overlay {
                SmoothRect(radius: 22)
                    .strokeBorder(Theme.borderStrong, style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
            }
        case .auto(let auto):
            if let text = auto.emptyText {
                Text(text)
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 6)
            }
        }
    }
}

/// One card or row of a block, draggable to rearrange, and a drop target that makes room for the dragged card.
struct BoardTileView: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let section: BoardSection
    let content: BoardContent
    let session: BoardDragSession
    var isList: Bool
    /// The list view marks a group's rows with its colour.
    var groupColor: Color?
    @Binding var renamingGroupID: String?
    var boardFocused: FocusState<Bool>.Binding

    var body: some View {
        let selected = model.selectedChangeRequestID
        let isDragged = session.tileID == tile.id
        Group {
            if let stack = tile.stack {
                BoardStackCard(model: model, key: key, tile: tile, stack: stack, content: content,
                               selectedID: tile.members.contains(selected ?? "") ? selected : nil,
                               showsFocusRing: boardFocused.wrappedValue,
                               onOpen: open, onRename: { renamingGroupID = $0 })
            } else if let snapshot = content.snapshots[tile.id] {
                if isList {
                    BoardListRow(model: model, key: key, tile: tile, snapshot: snapshot, reviewEntry: content.reviewEntries[tile.id],
                                 syncError: content.syncErrors[tile.id], isSelected: selected == tile.id,
                                 showsFocusRing: selected == tile.id && boardFocused.wrappedValue, groupColor: groupColor,
                                 onOpen: { open(tile.id) }, onRename: { renamingGroupID = $0 })
                        .id(tile.id)
                } else {
                    BoardPRCard(model: model, key: key, tile: tile, snapshot: snapshot, reviewEntry: content.reviewEntries[tile.id],
                                syncError: content.syncErrors[tile.id], isSelected: selected == tile.id,
                                showsFocusRing: selected == tile.id && boardFocused.wrappedValue,
                                onOpen: { open(tile.id) }, onRename: { renamingGroupID = $0 })
                        .id(tile.id)
                }
            }
        }
        // The dragged card stays as a dimmed placeholder where it would land.
        .opacity(isDragged ? 0.35 : 1)
        .scaleEffect(isDragged ? 0.97 : 1)
        .overlay {
            if isDragged {
                SmoothRect()
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .accessibilityHidden(true)
            }
        }
        .animation(Motion.hover, value: isDragged)
        .onDrag {
            session.end()
            session.tileID = tile.id
            return BoardDrop.itemProvider(for: content.snapshots[tile.members.first ?? tile.id])
        }
        .onDrop(of: BoardDrop.types, delegate: BoardTileDropDelegate(model: model, key: key, session: session, target: tile, section: section))
    }

    private func open(_ id: String) {
        model.openChangeRequest(id)
        boardFocused.wrappedValue = true
    }
}

extension BoardSection {
    /// Every block has a header except the screen's lone untitled section (no groups, nothing closed).
    var hasHeader: Bool {
        switch kind {
        case .group: true
        case .auto(let auto): !auto.title.isEmpty
        }
    }

    var title: String {
        switch kind {
        case .group(let group): group.name
        case .auto(let auto): auto.title
        }
    }
}
