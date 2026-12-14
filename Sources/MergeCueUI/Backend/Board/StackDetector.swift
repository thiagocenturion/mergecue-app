import Foundation
import MergeCueCore

/// Pull requests built on top of each other (D74): one targets the branch another one proposes, in the same
/// repository. Found from the branches alone, so it works the same on every provider and with any stacking tool.
public nonisolated struct PRStack: Sendable, Hashable {
    /// One change request of the stack.
    public struct Node: Sendable, Hashable {
        public var id: String
        /// The change request this one is based on; nil for the one on the trunk.
        public var parentID: String?
        /// 0 for the one on the trunk, 1 for the one above it, …
        public var depth: Int
    }

    /// From the top of the stack (the newest branch) down to the one on the trunk, so it reads like `git log`. When
    /// two change requests sit on the same one, each branch is listed above its base.
    public var nodes: [Node]
    /// The branch the bottom change request merges into ("main").
    public var trunk: String

    /// Ids from the top down.
    public var ids: [String] { nodes.map(\.id) }
    /// The change request on the trunk.
    public var rootID: String { nodes.last?.id ?? "" }
    /// How many change requests are stacked (the tallest branch).
    public var height: Int { (nodes.map(\.depth).max() ?? 0) + 1 }
}

public nonisolated enum StackDetector {
    /// The stacks among `snapshots`. Only open change requests from the repository itself (not forks) count: a
    /// merged branch can be reused, and a fork's branch names say nothing about the base repository's. A branch
    /// name that two open change requests both propose is ambiguous and starts no stack.
    public static func detect(_ snapshots: [ChangeRequestSnapshot]) -> [PRStack] {
        let candidates = snapshots.filter { $0.summary.state == .open && $0.source?.isFork != true }
        let byRepo = Dictionary(grouping: candidates) { $0.summary.repository.key }
        var stacks: [PRStack] = []
        for repoKey in byRepo.keys.sorted(by: { $0.id < $1.id }) {
            guard let members = byRepo[repoKey], members.count > 1 else { continue }
            stacks += Self.stacks(in: members)
        }
        return stacks
    }

    private static func stacks(in members: [ChangeRequestSnapshot]) -> [PRStack] {
        let bySource = Dictionary(grouping: members) { $0.summary.sourceBranch }
        let byID = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0) })
        var parent: [String: String] = [:]
        var children: [String: [String]] = [:]
        for snapshot in members {
            guard let bases = bySource[snapshot.summary.targetBranch], bases.count == 1, let base = bases.first,
                  base.id != snapshot.id else { continue }
            parent[snapshot.id] = base.id
            children[base.id, default: []].append(snapshot.id)
        }
        guard !parent.isEmpty else { return [] }
        let older: (String, String) -> Bool = { lhs, rhs in
            let left = byID[lhs]?.summary.createdAt ?? .distantPast
            let right = byID[rhs]?.summary.createdAt ?? .distantPast
            return (left, lhs) < (right, rhs)
        }
        for key in children.keys { children[key]?.sort(by: older) }

        var visited = Set<String>()
        var stacks: [PRStack] = []
        // Roots first (on the trunk), oldest first; then whatever is left, which is only a cycle of branches that
        // target each other: start it at its oldest change request.
        let linked = Set(parent.keys).union(children.keys)
        let roots = linked.filter { parent[$0] == nil }.sorted(by: older)
        let rest = linked.sorted(by: older)
        for start in roots + rest where !visited.contains(start) {
            var preorder: [PRStack.Node] = []
            var pending: [(id: String, parent: String?, depth: Int)] = [(start, nil, 0)]
            while let next = pending.popLast() {
                guard visited.insert(next.id).inserted else { continue }
                preorder.append(PRStack.Node(id: next.id, parentID: next.parent, depth: next.depth))
                for child in (children[next.id] ?? []).reversed() where !visited.contains(child) {
                    pending.append((child, next.id, next.depth + 1))
                }
            }
            guard preorder.count > 1, let root = byID[start] else { continue }
            stacks.append(PRStack(nodes: preorder.reversed(), trunk: root.summary.targetBranch))
        }
        return stacks
    }
}
