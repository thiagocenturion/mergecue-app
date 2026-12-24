import Foundation

// Learned write denials (access-modes report §5.1, item 2): a provider 403 that blames the *token* (a missing scope
// or permission) is remembered on the account so that action opens the provider page from then on. A 403 for the
// person's role or the repository's settings is not learned: another pull request may allow it.

extension ProviderError {
    /// What the token lacks when this is a token-level refusal of a write; nil for any other error (including a
    /// 403 that names no scope or permission, e.g. a role or branch rule).
    public var tokenWriteDenial: String? {
        guard case .forbidden(let missingScope, let message) = self else { return nil }
        if let missingScope {
            let trimmed = missingScope.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        let lowered = message.lowercased()
        // GitHub fine-grained or app token without the permission.
        if lowered.contains("resource not accessible by personal access token")
            || lowered.contains("resource not accessible by integration")
        {
            return "Pull requests: Read and write"
        }
        // GitLab (`insufficient_scope`) and Bitbucket ("token does not have the required privilege scopes").
        if lowered.contains("insufficient_scope") || lowered.contains("insufficient scope") { return "write access" }
        if lowered.contains("required privilege scope") || lowered.contains("required scope") { return "write access" }
        return nil
    }
}
