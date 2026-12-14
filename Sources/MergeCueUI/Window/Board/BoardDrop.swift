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

/// A section's header or empty space: a card joins the group (at its end) or leaves its group for the screen's own
/// sections; a dragged group header takes this group's place.
struct BoardSectionDropDelegate: DropDelegate {
    let model: AppModel
    let key: BoardKey
    let session: BoardDragSession
    let section: BoardSection

    func validateDrop(info: DropInfo) -> Bool { session.isActive }

    func dropEntered(info: DropInfo) {
        withAnimation(Motion.hover) { session.targetSectionID = section.id }
        if let groupID = session.groupID {
            guard let target = section.group, target.id != groupID else { return }
            withAnimation(Motion.snappy) { model.updateBoard(key) { $0.moveGroup(groupID, before: target.id) } }
            return
        }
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
