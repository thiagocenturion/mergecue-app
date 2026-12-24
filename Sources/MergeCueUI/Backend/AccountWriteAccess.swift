import Foundation
import MergeCueCore

/// Where an account's provider writes (replies, resolving threads, approving) run, from its writes switch and what
/// its token can do (access-modes report §5.1). Pure: Settings › Accounts shows it under the account name and
/// disables the "Allow remote writes" switch when the token can't write.
public nonisolated enum AccountWriteAccess: Sendable, Hashable {
    /// Writes on and the token can write: replies, resolving and approving run in MergeCue after a preview.
    case inApp
    /// Writes off; the token could write.
    case off
    /// The token can't write (read-only scopes, or a write the provider refused for the token). `missing` names
    /// the scope or permission it lacks.
    case tokenCannotWrite(missing: String)
    /// The provider doesn't say whether the token can write (GitHub fine-grained tokens): MergeCue tries, and
    /// remembers a refusal.
    case unknown(note: String)

    /// The writes the switch controls.
    static let switchedWrites: [Capability] = [.createReply, .resolveThread, .approve]

    public static func of(_ account: AccountState) -> AccountWriteAccess {
        let supports = switchedWrites.map { account.capabilities.support(for: $0) }
        let blocked = supports.compactMap { support -> String? in
            if case .requiresWriteAccess(let scope) = support { return scope }
            return nil
        }
        // Every switched write that the adapter offers at all needs more access.
        let offered = supports.filter { if case .unsupported = $0 { false } else { true } }
        if !offered.isEmpty, blocked.count == offered.count, let missing = blocked.first {
            return .tokenCannotWrite(missing: missing)
        }
        guard account.account.writesEnabled else { return .off }
        if let note = supports.lazy.compactMap({ support -> String? in
            if case .partial(let note) = support { return note }
            return nil
        }).first {
            return .unknown(note: note)
        }
        return .inApp
    }

    /// The "Allow remote writes" switch can't do anything for this token.
    public var disablesSwitch: Bool {
        if case .tokenCannotWrite = self { true } else { false }
    }

    /// One line under the account name.
    public func summary(provider: ProviderKind) -> String {
        let name = provider.displayName
        switch self {
        case .inApp:
            return "Replies, resolving threads and approvals run in MergeCue after you approve a preview."
        case .off:
            return "Writes are off: approvals and replies open \(name)."
        case .tokenCannotWrite(let missing):
            return "Read-only token (needs \(missing) to write): approvals and replies open \(name)."
        case .unknown:
            return "\(name) doesn't say whether this token can write. MergeCue tries, and opens \(name) from then on if it can't."
        }
    }
}

/// What an account's token can do, for the row of checks in Settings › Accounts.
public nonisolated struct AccountTokenAbility: Sendable, Hashable, Identifiable {
    public var title: String
    public var isAvailable: Bool
    /// Why not, or a caveat (empty when fully available).
    public var detail: String

    public var id: String { title }

    /// Read pull requests, read checks and CI, write replies and resolve, approve.
    public static func abilities(of account: AccountState) -> [AccountTokenAbility] {
        let manifest = account.capabilities
        let noun = account.kind.changeRequestNoun
        func ability(_ title: String, _ capabilities: [Capability]) -> AccountTokenAbility {
            let supports = capabilities.map { manifest.support(for: $0) }
            let unusable = supports.first { !$0.isUsable }
            let partial = supports.compactMap { support -> String? in
                if case .partial(let note) = support { return note }
                return nil
            }.first
            return AccountTokenAbility(title: title, isAvailable: unusable == nil,
                                       detail: unusable?.userFacingDescription ?? partial ?? "")
        }
        return [
            ability("Read \(noun)s", [.listAuthored, .readThreads]),
            ability("Read checks and CI logs", [.readChecks, .readFailureLog]),
            ability("Reply and resolve threads", [.createReply, .resolveThread]),
            ability("Approve", [.approve]),
        ]
    }
}
