import Darwin
import Foundation

/// The file reads skill discovery needs (injected in tests to prove nothing is read without consent).
public protocol SkillFileSystem: Sendable {
    /// The real path with every symlink resolved (`realpath`), or nil when it does not exist.
    func resolvedPath(_ url: URL) -> URL?
    /// Entries of a directory (not recursive), or nothing.
    func contentsOfDirectory(_ url: URL) -> [URL]
    func isDirectory(_ url: URL) -> Bool
    func fileSize(_ url: URL) -> Int?
    func modificationDate(_ url: URL) -> Date?
    /// The file's bytes, or nil when it is missing or larger than `maxBytes`.
    func read(_ url: URL, maxBytes: Int) -> Data?
}

/// The real file system, read-only.
public struct LocalSkillFileSystem: SkillFileSystem {
    public init() {}

    public func resolvedPath(_ url: URL) -> URL? {
        guard let resolved = realpath(url.path(percentEncoded: false), nil) else { return nil }
        defer { free(resolved) }
        return URL(filePath: String(cString: resolved))
    }

    public func contentsOfDirectory(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }

    public func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory) && isDirectory.boolValue
    }

    public func fileSize(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.size] as? Int
    }

    public func modificationDate(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.modificationDate] as? Date
    }

    public func read(_ url: URL, maxBytes: Int) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes + 1), data.count <= maxBytes else { return nil }
        return data
    }
}

/// A folder skills are looked for in: `<folder>/<skill>/SKILL.md`.
public struct SkillFolder: Sendable, Hashable {
    public var agent: AgentKind
    public var scope: SkillScope
    public var url: URL
    public var repository: SkillRepository?
}

/// Finds the owner's Claude Code and Codex skills (D106). Reads only `SKILL.md` files directly inside the known
/// skill folders, only for the scopes the owner allowed, never follows a symlink out of its folder (or a
/// repository's folder out of the repository), and bounds file sizes and counts. Never writes.
///
/// Folders: Claude Code `~/.claude/skills` and `<checkout>/.claude/skills`; Codex `~/.agents/skills`,
/// `$CODEX_HOME/skills` (default `~/.codex/skills`, where Codex installs skills; its hidden `.system` folder is
/// skipped) and `<checkout>/.agents/skills`.
public struct SkillDiscovery: Sendable {
    public struct Limits: Sendable, Hashable {
        public var maxFileBytes: Int
        public var maxSkillsPerFolder: Int
        public var maxSkills: Int
        public var maxRepositories: Int
        public var maxDescriptionCharacters: Int

        public init(maxFileBytes: Int = 128 * 1024, maxSkillsPerFolder: Int = 200, maxSkills: Int = 500,
                    maxRepositories: Int = 16, maxDescriptionCharacters: Int = 1_536) {
            self.maxFileBytes = maxFileBytes
            self.maxSkillsPerFolder = maxSkillsPerFolder
            self.maxSkills = maxSkills
            self.maxRepositories = maxRepositories
            self.maxDescriptionCharacters = maxDescriptionCharacters
        }
    }

    public struct Configuration: Sendable, Hashable {
        public var homeDirectory: URL
        /// Codex's home (`$CODEX_HOME`, default `~/.codex`).
        public var codexHome: URL
        public var limits: Limits

        public init(homeDirectory: URL, codexHome: URL? = nil, limits: Limits = Limits()) {
            self.homeDirectory = homeDirectory
            self.codexHome = codexHome ?? homeDirectory.appending(path: ".codex", directoryHint: .isDirectory)
            self.limits = limits
        }

        /// The Mac user's home, and `CODEX_HOME` when set to an absolute path.
        public static func live(environment: [String: String] = ProcessInfo.processInfo.environment) -> Configuration {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let codex = environment["CODEX_HOME"].flatMap { $0.hasPrefix("/") ? URL(filePath: $0, directoryHint: .isDirectory) : nil }
            return Configuration(homeDirectory: home, codexHome: codex)
        }
    }

    public let configuration: Configuration
    private let fileSystem: any SkillFileSystem

    public init(configuration: Configuration, fileSystem: any SkillFileSystem = LocalSkillFileSystem()) {
        self.configuration = configuration
        self.fileSystem = fileSystem
    }

    /// The folders that would be read for `access` (no I/O).
    public func folders(access: SkillAccess, repositories: [SkillRepository]) -> [SkillFolder] {
        var folders: [SkillFolder] = []
        let home = configuration.homeDirectory
        if access.global {
            folders.append(SkillFolder(agent: .claudeCode, scope: .global, url: home.appending(path: ".claude/skills", directoryHint: .isDirectory)))
            folders.append(SkillFolder(agent: .codex, scope: .global, url: home.appending(path: ".agents/skills", directoryHint: .isDirectory)))
            folders.append(SkillFolder(agent: .codex, scope: .global, url: configuration.codexHome.appending(path: "skills", directoryHint: .isDirectory)))
        }
        if access.repository {
            for repository in repositories.prefix(configuration.limits.maxRepositories) where repository.path.hasPrefix("/") {
                let root = URL(filePath: repository.path, directoryHint: .isDirectory)
                folders.append(SkillFolder(agent: .claudeCode, scope: .repository,
                                           url: root.appending(path: ".claude/skills", directoryHint: .isDirectory), repository: repository))
                folders.append(SkillFolder(agent: .codex, scope: .repository,
                                           url: root.appending(path: ".agents/skills", directoryHint: .isDirectory), repository: repository))
            }
        }
        return folders
    }

    /// Every skill the owner allowed MergeCue to read. Returns at once, reading nothing, when no scope is allowed.
    public func discover(access: SkillAccess, repositories: [SkillRepository]) -> SkillCatalog {
        var catalog = SkillCatalog()
        var seenFolders = Set<String>()
        var seenFiles = Set<String>()
        for folder in folders(access: access, repositories: repositories) {
            guard let root = boundedRoot(folder), seenFolders.insert(root.path(percentEncoded: false)).inserted else { continue }
            scan(folder, root: root, into: &catalog, seenFiles: &seenFiles)
        }
        return catalog
    }

    /// The folder's real path, if it exists and (for a repository) stays inside the repository.
    private func boundedRoot(_ folder: SkillFolder) -> URL? {
        guard let root = fileSystem.resolvedPath(folder.url), fileSystem.isDirectory(root) else { return nil }
        if let repository = folder.repository {
            guard let checkout = fileSystem.resolvedPath(URL(filePath: repository.path, directoryHint: .isDirectory)),
                  Self.isInside(root, checkout) else { return nil }
        }
        return root
    }

    private func scan(_ folder: SkillFolder, root: URL, into catalog: inout SkillCatalog, seenFiles: inout Set<String>) {
        let limits = configuration.limits
        let entries = fileSystem.contentsOfDirectory(root)
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var found = 0
        for entry in entries {
            let file = entry.appending(path: "SKILL.md")
            guard found < limits.maxSkillsPerFolder, catalog.skills.count < limits.maxSkills else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .limitReached))
                continue
            }
            // A symlinked skill folder or file must stay inside the skill folder.
            guard let directory = fileSystem.resolvedPath(entry), fileSystem.isDirectory(directory) else { continue }
            guard let resolvedFile = fileSystem.resolvedPath(file) else { continue }
            guard Self.isInside(directory, root), Self.isInside(resolvedFile, root) else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .outsideFolder))
                continue
            }
            guard seenFiles.insert(resolvedFile.path(percentEncoded: false)).inserted else { continue }
            guard let size = fileSystem.fileSize(resolvedFile), size <= limits.maxFileBytes else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .tooLarge))
                continue
            }
            guard let data = fileSystem.read(resolvedFile, maxBytes: limits.maxFileBytes) else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .unreadable))
                continue
            }
            let text = String(decoding: data, as: UTF8.self)
            // S2-M1: the folder name is part of the path a prompt may quote, so it must be a plain name too
            // (as written and as resolved), whatever name the file declares.
            guard Self.isValidName(entry.lastPathComponent), Self.isValidName(directory.lastPathComponent) else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .invalidName))
                continue
            }
            guard let skill = makeSkill(folder, root: root, file: resolvedFile, directoryName: entry.lastPathComponent, text: text) else {
                catalog.skipped.append(SkippedSkill(path: file.path(percentEncoded: false), reason: .invalidName))
                continue
            }
            catalog.skills.append(skill)
            found += 1
        }
    }

    private func makeSkill(_ folder: SkillFolder, root: URL, file: URL, directoryName: String, text: String) -> AgentSkill? {
        let parsed = SkillFrontmatter.parse(text)
        let declared = parsed.fields["name"]?.text.trimmingCharacters(in: .whitespaces)
        guard let name = [declared, directoryName].compactMap({ $0 }).first(where: Self.isValidName) else { return nil }
        var description = parsed.fields["description"]?.text ?? ""
        if let extra = parsed.fields["when_to_use"]?.text, !extra.isEmpty { description += (description.isEmpty ? "" : " ") + extra }
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { description = SkillFrontmatter.firstParagraph(parsed.body) }
        description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = configuration.limits.maxDescriptionCharacters
        if description.count > limit { description = String(description.prefix(limit - 1)) + "…" }
        return AgentSkill(agent: folder.agent, scope: folder.scope, name: name, description: description,
                          arguments: SkillFrontmatter.arguments(parsed.fields),
                          argumentHint: parsed.fields["argument-hint"]?.text,
                          fileURL: file, folderURL: root, repository: folder.repository,
                          modifiedAt: fileSystem.modificationDate(file), text: text)
    }

    /// A name an agent can be told to use: 1 to 64 ASCII letters, digits, `.`, `_` or `-`, starting with a letter
    /// or digit. Anything else (spaces, `<`, invisible characters) is refused.
    public static func isValidName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, name.unicodeScalars.count <= 64,
              CharacterSet.alphanumerics.contains(first), first.isASCII else { return false }
        return name.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0)) }
    }

    /// Whether `child` is strictly inside `parent` (both resolved).
    static func isInside(_ child: URL, _ parent: URL) -> Bool {
        let parentPath = parent.path(percentEncoded: false)
        let prefix = parentPath.hasSuffix("/") ? parentPath : parentPath + "/"
        return child.path(percentEncoded: false).hasPrefix(prefix)
    }
}
