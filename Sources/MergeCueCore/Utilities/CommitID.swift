import Foundation

/// Comparing commit ids across providers: Bitbucket's API abbreviates a pull request's head to 12 characters where
/// the synced snapshot, git and the other providers use all 40 (D127).
public enum CommitID {
    /// Whether two ids name the same commit. An abbreviation of at least 7 characters matches the full id.
    public static func same(_ lhs: String?, _ rhs: String?) -> Bool {
        guard let lhs = lhs?.lowercased(), let rhs = rhs?.lowercased(), !lhs.isEmpty, !rhs.isEmpty else { return false }
        if lhs == rhs { return true }
        guard min(lhs.count, rhs.count) >= 7 else { return false }
        return lhs.hasPrefix(rhs) || rhs.hasPrefix(lhs)
    }
}
