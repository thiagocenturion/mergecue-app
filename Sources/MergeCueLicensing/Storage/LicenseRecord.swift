import Foundation
import MergeCueCore

/// Everything licensing keeps locally. Stored in the Keychain so deleting Application Support does not reset the
/// trial. Contains no provider data: the app user ID is random (`mc_` + UUID).
public struct LicenseRecord: Sendable, Codable, Hashable {
    /// Anonymous RevenueCat app user ID; also the "license code" shown in Settings to move Pro to another Mac.
    public var appUserID: String
    public var trialStartedAt: Date
    /// Last successful remote answer (nil before the first successful check).
    public var lastVerified: VerifiedEntitlement?
    /// Set once a check returned an active Pro; distinguishes "Pro lapsed" (`.free`) from "trial ended".
    public var hasEverBeenPro: Bool

    public init(appUserID: String, trialStartedAt: Date, lastVerified: VerifiedEntitlement? = nil, hasEverBeenPro: Bool = false) {
        self.appUserID = appUserID
        self.trialStartedAt = trialStartedAt
        self.lastVerified = lastVerified
        self.hasEverBeenPro = hasEverBeenPro
    }

    /// A new random app user ID: `mc_` + lower-case UUID. Never derived from accounts, e-mail or tokens.
    public static func makeAppUserID() -> String {
        "mc_" + UUID().uuidString.lowercased()
    }

    /// Whether `code` is acceptable as a license code / app user ID (letters, digits, `_`, `-`, `.`; 8 to 100).
    public static func isValidAppUserID(_ code: String) -> Bool {
        guard (8...100).contains(code.count) else { return false }
        return code.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || "_-.".unicodeScalars.contains(scalar))
        }
    }
}

/// Persists the single `LicenseRecord`.
public protocol LicenseRecordStoring: Sendable {
    func loadRecord() throws -> LicenseRecord?
    func saveRecord(_ record: LicenseRecord) throws
}

/// `LicenseRecordStoring` on top of the existing `CredentialStoring` abstraction: the record is one item under a
/// fixed synthetic key. Production passes `KeychainCredentialStore(service: CredentialStoreLicenseVault.keychainService)`
/// so it never mixes with provider credentials; tests pass `InMemoryCredentialStore`.
public struct CredentialStoreLicenseVault: LicenseRecordStoring {
    /// Keychain service for the license item (separate from provider credentials).
    public static let keychainService = "dev.mergecue.license"
    /// Fixed key of the license item. Not a real account; `.invalid` host can never collide with a provider.
    public static let recordKey = AccountKey(kind: .github, host: "license.mergecue.invalid", remoteUserID: "license")

    private let store: any CredentialStoring

    public init(store: any CredentialStoring) {
        self.store = store
    }

    public func loadRecord() throws -> LicenseRecord? {
        guard let credential = try store.load(for: Self.recordKey) else { return nil }
        guard case .bearer(let json) = credential.secret,
              let record = try? JSONDecoder.licensing.decode(LicenseRecord.self, from: Data(json.utf8))
        else { throw CredentialStoreError.corruptedPayload }
        return record
    }

    public func saveRecord(_ record: LicenseRecord) throws {
        let data = try JSONEncoder.licensing.encode(record)
        try store.save(.bearer(String(decoding: data, as: UTF8.self)), for: Self.recordKey)
    }
}

extension JSONEncoder {
    static var licensing: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        return encoder
    }
}

extension JSONDecoder {
    static var licensing: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
