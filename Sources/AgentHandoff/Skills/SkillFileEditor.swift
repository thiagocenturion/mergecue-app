import Darwin
import Foundation

/// A line-by-line diff (longest common subsequence), for showing exactly what saving a skill changes (D106).
public enum LineDiff {
    public enum Kind: String, Sendable, Hashable { case same, added, removed }

    public struct Line: Sendable, Hashable {
        public var kind: Kind
        public var text: String
    }

    /// Lines compared beyond this are shown as removed and added (the LCS table stays small).
    static let maxLines = 4_000
    /// Largest LCS table (rows × columns of the differing middle) built (S2-L1): about 1,000 × 1,000. Beyond it the
    /// middle shows as removed then added, which is still exact about what is written.
    static let maxTableCells = 1_000_000

    public static func lines(old: String, new: String) -> [Line] {
        let a = split(old), b = split(new)
        guard a.count <= maxLines, b.count <= maxLines else {
            return a.map { Line(kind: .removed, text: $0) } + b.map { Line(kind: .added, text: $0) }
        }
        // Trim the common head and tail first: an edit usually touches a few lines.
        var head = 0
        while head < a.count, head < b.count, a[head] == b[head] { head += 1 }
        var tail = 0
        while tail < a.count - head, tail < b.count - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
        let midA = Array(a[head..<(a.count - tail)]), midB = Array(b[head..<(b.count - tail)])
        guard (midA.count + 1) * (midB.count + 1) <= maxTableCells else {
            return a[..<head].map { Line(kind: .same, text: $0) } + midA.map { Line(kind: .removed, text: $0) }
                + midB.map { Line(kind: .added, text: $0) } + a[(a.count - tail)...].map { Line(kind: .same, text: $0) }
        }
        var table = [[Int]](repeating: [Int](repeating: 0, count: midB.count + 1), count: midA.count + 1)
        for i in stride(from: midA.count - 1, through: 0, by: -1) {
            for j in stride(from: midB.count - 1, through: 0, by: -1) {
                table[i][j] = midA[i] == midB[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var result = a[..<head].map { Line(kind: .same, text: $0) }
        var i = 0, j = 0
        while i < midA.count || j < midB.count {
            if i < midA.count, j < midB.count, midA[i] == midB[j] {
                result.append(Line(kind: .same, text: midA[i])); i += 1; j += 1
            } else if j < midB.count, i == midA.count || table[i][j + 1] >= table[i + 1][j] {
                result.append(Line(kind: .added, text: midB[j])); j += 1
            } else {
                result.append(Line(kind: .removed, text: midA[i])); i += 1
            }
        }
        result += a[(a.count - tail)...].map { Line(kind: .same, text: $0) }
        return result
    }

    /// Whether the two texts differ at all.
    public static func hasChanges(old: String, new: String) -> Bool { old != new }

    private static func split(_ text: String) -> [String] {
        text.isEmpty ? [] : text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
    }
}

/// Why a skill edit was not written.
public enum SkillWriteError: Error, Sendable, Equatable, LocalizedError {
    case notASkillFile
    case symlink
    case outsideFolder
    case changedOnDisk
    case tooLarge
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notASkillFile: "Only a skill's SKILL.md can be saved."
        case .symlink: "This SKILL.md is a link to another file, so MergeCue doesn't write it. Edit the file it points to instead."
        case .outsideFolder: "This file is no longer inside its skill folder, so MergeCue doesn't write it."
        case .changedOnDisk: "The file changed on disk since you opened it. Close the editor and open it again to see the new version."
        case .tooLarge: "The skill is too large to save from MergeCue."
        case .writeFailed(let reason): "The file couldn't be saved: \(reason)"
        }
    }
}

/// Writes an edited `SKILL.md` (D106), the only file the skills feature ever writes. The owner sees the diff and
/// confirms first (the UI); here the write is refused unless the target is a regular `SKILL.md` (not a symlink)
/// inside the folder it was found in, and still has the text the owner started from. The write is atomic.
public struct SkillFileWriter: Sendable {
    public var maxBytes: Int

    public init(maxBytes: Int = SkillDiscovery.Limits().maxFileBytes) {
        self.maxBytes = maxBytes
    }

    /// The file's current text, read again from disk for the editor (bounded).
    public func currentText(of skill: AgentSkill) -> String? {
        LocalSkillFileSystem().read(skill.fileURL, maxBytes: maxBytes).map { String(decoding: $0, as: UTF8.self) }
    }

    public func write(_ proposed: String, to skill: AgentSkill, expectedOriginal: String) throws(SkillWriteError) {
        let file = skill.fileURL
        guard file.lastPathComponent == "SKILL.md" else { throw .notASkillFile }
        let path = file.path(percentEncoded: false)
        var info = stat()
        guard lstat(path, &info) == 0 else { throw .writeFailed("it no longer exists.") }
        guard (info.st_mode & S_IFMT) != S_IFLNK else { throw .symlink }
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw .notASkillFile }
        let fileSystem = LocalSkillFileSystem()
        guard let resolved = fileSystem.resolvedPath(file), let folder = fileSystem.resolvedPath(skill.folderURL),
              SkillDiscovery.isInside(resolved, folder) else { throw .outsideFolder }
        guard currentText(of: skill) == expectedOriginal else { throw .changedOnDisk }
        let data = Data(proposed.utf8)
        guard data.count <= maxBytes else { throw .tooLarge }
        do {
            try data.write(to: resolved, options: .atomic)
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }
}
