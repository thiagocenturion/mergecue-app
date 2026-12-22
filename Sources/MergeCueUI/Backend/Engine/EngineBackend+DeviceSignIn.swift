import Foundation
import MergeCueCore
import MergeCueRuntime

// Browser sign-in (OAuth device flow, D118): the runtime asks the provider for a code, the UI shows it, and the
// runtime polls until the owner approves in the browser. The device code never leaves this actor.

extension EngineBackend {
    func beginDeviceSignIn(_ request: DeviceSignInRequest) async throws -> AppCommandResult {
        guard request.instance.kind == request.kind else { throw AppBackendError.invalidInput("The instance doesn't match the provider.") }
        let session = try await runtime.beginDeviceSignIn(instance: request.instance, wantsWrites: request.wantsWrites)
        let id = UUID().uuidString
        // One pending sign-in per provider: a new code replaces an abandoned one.
        deviceSignIns = deviceSignIns.filter { $0.value.kind != request.kind }
        deviceSignIns[id] = session
        let prompt = DeviceSignInPrompt(id: id, kind: session.kind, userCode: session.userCode,
                                        verificationURL: session.verificationURI, expiresAt: session.expiresAt,
                                        scopes: session.scopes)
        return AppCommandResult(deviceSignIn: prompt)
    }

    func finishDeviceSignIn(id: String, label: String?) async throws -> AppCommandResult {
        guard let session = deviceSignIns.removeValue(forKey: id) else {
            throw AppBackendError.invalidInput("That sign-in code is no longer pending. Start again.")
        }
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = try await runtime.completeDeviceSignIn(session, label: (trimmed?.isEmpty ?? true) ? nil : trimmed)
        notifyLocalChange()
        if account.signedInAsBot == true {
            return AppCommandResult(message: "Signed in to \(account.kind.displayName) · \(account.displayLabel). \(AccountBotWarning.text(account.kind))",
                                    tone: .attention)
        }
        return AppCommandResult(message: "Signed in to \(account.kind.displayName) · \(account.displayLabel). Remote writes stay off until you turn them on.",
                                tone: .success)
    }
}
