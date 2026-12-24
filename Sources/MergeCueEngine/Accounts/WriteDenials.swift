import Foundation
import MergeCueCore

// Learned write denials (access-modes report §5.1): a write the provider refuses because of the token (missing
// scope or permission) is remembered on the account; the account's manifest then marks it `requiresWriteAccess`,
// so the preview is blocked and the UI's browser fallback takes over. Reconnecting stores a fresh `Account`
// (no denials), so a new token is tried again.

extension MergeCueEngine {
    /// The account's capability manifest (token scopes via the provider factory) with learned denials applied.
    /// Every write gate in the engine reads this one.
    func capabilities(for account: Account) -> CapabilityManifest {
        account.applyingLearnedDenials(to: env.providers.capabilities(for: account))
    }

    /// Records a token-level 403 for `capability` on the account. Other errors are ignored. Audited once per change.
    func noteWriteFailure(_ error: any Error, capability: Capability?, account key: AccountKey) async {
        guard let capability, capability.isWrite, let providerError = ProviderError.classify(error),
              let missing = providerError.tokenWriteDenial,
              var account = try? await database.account(key) else { return }
        var denied = account.deniedWrites ?? [:]
        guard denied[capability] != missing else { return }
        denied[capability] = missing
        account.deniedWrites = denied
        do {
            try await database.upsertAccount(account)
        } catch {
            log.error("could not record a write denial: \(error)")
            return
        }
        await appendAudit(
            actor: "system", action: "learn_write_denial", target: "\(key.kind.rawValue):\(key.host)/\(account.username)",
            outcome: .succeeded, detail: "\(capability.displayName) needs \(missing); it opens \(key.kind.displayName) from now on."
        )
        emit(.accounts)
    }
}
