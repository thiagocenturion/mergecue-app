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
    /// The width the board gives this block, used until the block has measured itself (first frame).
    var availableWidth: CGFloat = 0
    /// The block has the board's whole width: its header, and its rows as a list, get narrower beside a panel over the
    /// board (D87, D147). Blocks side by side keep their width; the board scrolls sideways to them.
    var makesRoom = false
    let session: BoardDragSession
    @Binding var renamingGroupID: String?
    var boardFocused: FocusState<Bool>.Binding
    /// The block's width, for its column count. Only the width is observed: lazy columns change the block's height
    /// as they measure cards while scrolling, and re-running this body on each of those changes laid out the block
    /// again mid-scroll (D86).
    @State private var width: CGFloat = 0
    /// The block's size for drop edges, kept without invalidating the body.
    @State private var geometry = BlockGeometry()


    var body: some View {
        let isCollapsed = model.isBoardSectionCollapsed(section, in: key)
        let isTarget = session.tileID != nil && session.targetSectionID == section.id
        let isList = model.isBoardBlockList(section.id, in: key)
        // Without cards in columns the whole block fits beside a panel and stays put while the board scrolls sideways.
        let fits = makesRoom && (isList || isCollapsed || section.tiles.isEmpty)
        VStack(alignment: .leading, spacing: 14) {
            if section.hasHeader {
                BoardSectionHeader(model: model, key: key, section: section, presentation: .grid, rows: content.rows, isCollapsed: isCollapsed,
                                   renamingGroupID: $renamingGroupID)
                    .modifier(BoardPanelInsetPadding(isActive: makesRoom && !fits))
                    .onDrag {
                        session.end()
                        session.blockID = section.id
                        return NSItemProvider(object: section.title as NSString)
                    }
                    .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
                    .boardStaysPut(makesRoom && !fits, at: BoardReach.margin + (section.group == nil ? 0 : BoardReach.trayPadding))
            }
            if !isCollapsed {
                if section.tiles.isEmpty {
                    BoardSectionEmpty(section: section)
                } else if isList {
                    // Lazy (D86): only the rows on screen are built and laid out.
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(section.tiles) { tile in
                            tileView(tile, isList: true)
                                .transition(Motion.boardTransition)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    columns
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(section.group == nil ? 0 : BoardReach.trayPadding)
        .background { tray(isTarget: isTarget) }
        .modifier(BoardPanelInsetPadding(isActive: fits))
        .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            geometry.size = size
            if size.width != width { width = size.width }
        }
        .overlay {
            // While a block is dragged, this block takes the drop as a whole (its cards don't).
            if let dragged = session.blockID, dragged != section.id {
                Color.clear
                    .contentShape(Rectangle())
                    .onDrop(of: BoardDrop.types, delegate: BoardBlockDropDelegate(
                        model: model, key: key, session: session, block: section.id,
                        edge: { [geometry] in BoardEdge.at($0, in: geometry.size, allowsColumns: true) }))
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
        .boardStaysPut(fits)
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

    /// The block's cards in columns, each a lazy stack (D86): only the cards on screen are built, measured and laid
    /// out, and a card that scrolls away is let go. Cards are placed by `AppModel.boardColumns`.
    private var columns: some View {
        let width = (width > 0 ? width : availableWidth) - (section.group == nil ? 0 : 2 * BoardReach.trayPadding)
        let count = BoardMasonryLayout.columns(for: width, minColumnWidth: BoardReach.minColumnWidth, spacing: BoardReach.columnSpacing)
        let columns = model.boardColumns(section, in: key, count: count)
        return HStack(alignment: .top, spacing: 14) {
            ForEach(columns.indices, id: \.self) { index in
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(columns[index]) { tile in
                        tileView(tile, isList: false)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.rememberBoardCardHeight(tile.id, $0) }
                            .transition(Motion.boardTransition)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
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
        // Only this card's selection flags are observed (D86), not the selected id every card would redraw for.
        let selected = tile.members.first { model.selectionFlag($0).isSelected }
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

/// A block's last measured size, read by drop delegates (not observed, D86).
final class BlockGeometry {
    var size: CGSize = .zero
}
