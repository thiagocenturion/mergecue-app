import AppKit
import MergeCueCore
import SwiftUI
import UniformTypeIdentifiers

/// Drop handling on a board (D74). Cards make room live while another card moves over them; the drop itself only
/// ends the drag. A drag that leaves the window is ended by the next pointer move over the board.
@MainActor
enum BoardDrop {
    /// Dragging a card hands other apps its pull request's link (drop it in a chat or a browser); on the board only
    /// the drag session counts.
    static func itemProvider(for snapshot: ChangeRequestSnapshot?) -> NSItemProvider {
        guard let url = snapshot?.summary.webURL else { return NSItemProvider() }
        return NSItemProvider(object: url as NSURL)
    }

    static let types: [UTType] = [.url, .text, .data]
}

/// A card under the dragged one: the dragged card takes its place.
struct BoardTileDropDelegate: DropDelegate {
    let model: AppModel
    let key: BoardKey
    let session: BoardDragSession
    let target: BoardTile
    let section: BoardSection

    func validateDrop(info: DropInfo) -> Bool { session.tileID != nil }

    func dropEntered(info: DropInfo) {
        session.targetSectionID = section.id
        guard let draggedID = session.tileID, draggedID != target.id else { return }
        let board = model.board(key)
        guard let dragged = board.tile(draggedID), let from = board.section(ofTile: draggedID) else { return }
        let destination: BoardDestination
        if let group = section.group {
            destination = .group(group.id)
        } else {
            // The screen's own sections are derived (a review lane follows the review): a card only moves within
            // its own one, or out of a group into it.
            guard from.group != nil || from.id == section.id else { return }
            destination = .loose
        }
        // Moving down puts the card after the target, moving up before it.
        let tiles = section.tiles
        let before: BoardTile?
        if from.id == section.id, let fromIndex = tiles.firstIndex(where: { $0.id == draggedID }),
           let toIndex = tiles.firstIndex(where: { $0.id == target.id }), fromIndex < toIndex {
            before = tiles.indices.contains(toIndex + 1) ? tiles[toIndex + 1] : nil
        } else {
            before = target
        }
        withAnimation(Motion.snappy) {
            model.moveBoardTile(dragged, to: destination, before: before, in: key)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(Motion.snappy) { session.end() }
        return true
    }
}

/// A section's header or empty space under a dragged card: the card joins the group (at its end) or leaves its
/// group for the screen's own sections.
struct BoardSectionDropDelegate: DropDelegate {
    let model: AppModel
    let key: BoardKey
    let session: BoardDragSession
    let section: BoardSection

    func validateDrop(info: DropInfo) -> Bool { session.tileID != nil }

    func dropEntered(info: DropInfo) {
        withAnimation(Motion.hover) { session.targetSectionID = section.id }
        guard let draggedID = session.tileID else { return }
        let board = model.board(key)
        guard let dragged = board.tile(draggedID), let from = board.section(ofTile: draggedID), from.id != section.id else { return }
        if let group = section.group {
            withAnimation(Motion.snappy) { model.moveBoardTile(dragged, to: .group(group.id), before: nil, in: key) }
        } else if from.group != nil {
            withAnimation(Motion.snappy) { model.moveBoardTile(dragged, to: .loose, before: nil, in: key) }
        }
    }

    func dropExited(info: DropInfo) {
        if session.targetSectionID == section.id { withAnimation(Motion.hover) { session.targetSectionID = nil } }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(Motion.snappy) { session.end() }
        return true
    }
}

/// A block under a dragged block (D74): the pointer's edge says where it lands, above or below in a row of its own,
/// or beside it as a column. An accent bar shows the spot; the move happens on drop, so nothing jumps while you aim.
struct BoardBlockDropDelegate: DropDelegate {
    let model: AppModel
    let key: BoardKey
    let session: BoardDragSession
    let block: String
    /// The edge a pointer location (in the target's coordinates) means.
    let edge: (CGPoint) -> BoardEdge

    func validateDrop(info: DropInfo) -> Bool { session.blockID != nil && session.blockID != block }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let target = BoardDragSession.BlockTarget(block: block, edge: edge(info.location))
        if session.blockTarget != target { withAnimation(Motion.hover) { session.blockTarget = target } }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if session.blockTarget?.block == block { withAnimation(Motion.hover) { session.blockTarget = nil } }
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let dragged = session.blockID else { return false }
        let landing = edge(info.location)
        withAnimation(Motion.smooth) {
            model.moveBoardBlock(dragged, to: block, edge: landing, in: key)
            session.end()
        }
        return true
    }
}

/// A list header: a dragged card joins or leaves the section, a dragged block lands before it (or after the last).
struct BoardHeaderDropDelegate: DropDelegate {
    let cards: BoardSectionDropDelegate
    let blocks: BoardBlockDropDelegate
    let session: BoardDragSession

    func validateDrop(info: DropInfo) -> Bool { cards.validateDrop(info: info) || blocks.validateDrop(info: info) }
    func dropEntered(info: DropInfo) { if session.tileID != nil { cards.dropEntered(info: info) } }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        session.blockID != nil ? blocks.dropUpdated(info: info) : cards.dropUpdated(info: info)
    }
    func dropExited(info: DropInfo) {
        if session.blockID != nil { blocks.dropExited(info: info) } else { cards.dropExited(info: info) }
    }
    func performDrop(info: DropInfo) -> Bool {
        session.blockID != nil ? blocks.performDrop(info: info) : cards.performDrop(info: info)
    }
}

/// Where a dragged block would land: a glowing bar on the target's edge.
struct BlockDropIndicator: View {
    var edge: BoardEdge

    var body: some View {
        let vertical = edge == .leading || edge == .trailing
        Capsule()
            .fill(Theme.brandGradient)
            .frame(width: vertical ? 4 : nil, height: vertical ? nil : 4)
            .shadow(color: Theme.accent.opacity(0.7), radius: 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(vertical ? .horizontal : .vertical, -9)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
    }

    private var alignment: Alignment {
        switch edge {
        case .above: .top
        case .below: .bottom
        case .leading: .leading
        case .trailing: .trailing
        }
    }
}

/// "Drop here to make a group": shown while a card is dragged.
struct NewGroupDropDelegate: DropDelegate {
    let model: AppModel
    let key: BoardKey
    let session: BoardDragSession
    var onCreate: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { session.tileID != nil }

    func dropEntered(info: DropInfo) {
        withAnimation(Motion.hover) { session.targetSectionID = NewGroupDropZone.id }
    }

    func dropExited(info: DropInfo) {
        if session.targetSectionID == NewGroupDropZone.id { withAnimation(Motion.hover) { session.targetSectionID = nil } }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        guard let draggedID = session.tileID, let tile = model.board(key).tile(draggedID) else {
            session.end()
            return false
        }
        var id = ""
        withAnimation(Motion.smooth) {
            id = model.addBoardGroup(key, with: tile)
            session.end()
        }
        onCreate(id)
        return true
    }
}

/// The dashed drop zone for a new group.
struct NewGroupDropZone: View {
    static let id = "new-group"
    var isTargeted: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.rectangle.on.rectangle")
                .scaledFont(.system(size: 16, weight: .medium))
            VStack(alignment: .leading, spacing: 2) {
                Text("New group")
                    .scaledFont(.system(size: 13.5, weight: .semibold))
                Text("Drop here to start a group with this card")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(isTargeted ? Theme.accentText : Theme.textPrimary)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            SmoothRect(radius: 24)
                .fill(isTargeted ? Theme.accent.opacity(0.12) : Theme.surface.opacity(0.4))
        }
        .overlay {
            SmoothRect(radius: 24)
                .strokeBorder(isTargeted ? Theme.accent : Theme.borderStrong, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .scaleEffect(isTargeted ? 1.01 : 1)
        .accessibilityElement(children: .combine)
    }
}
