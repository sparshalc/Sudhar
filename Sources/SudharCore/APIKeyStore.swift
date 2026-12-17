import Foundation
import Security

public protocol APIKeyStore: Sendable {
    func hasKey(for providerID: String) -> Bool
    func key(for providerID: String) throws -> String?
    func save(_ key: String, for providerID: String) throws
    func deleteKey(for providerID: String) throws
}

public enum APIKeyError: LocalizedError, Equatable {
    case malformed
    case keychain(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .malformed:
            return "That does not look like an API key. Copy the whole key and paste it again."
        case .keychain(let status):
            let reason = SecCopyErrorMessageString(status, nil) as String? ?? "Error \(status)"
            return "Could not use the Keychain: \(reason)"
        }
    }
}

/// Stores API keys in the macOS Keychain, which encrypts them on disk and
/// lets only this app read them without asking the user.
public struct KeychainAPIKeyStore: APIKeyStore {
    private let service: String

    public init(service: String) {
        self.service = service
    }

    private func query(for providerID: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: providerID,
        ]
    }

    /// Looks only at the item's attributes, so it never triggers a Keychain prompt.
    public func hasKey(for providerID: String) -> Bool {
        SecItemCopyMatching(query(for: providerID) as CFDictionary, nil) == errSecSuccess
    }

    public func key(for providerID: String) throws -> String? {
        var query = query(for: providerID)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
        case errSecItemNotFound: return nil
        default: throw APIKeyError.keychain(status)
        }
    }

    public func save(_ key: String, for providerID: String) throws {
        let data = Data(try Self.validated(key).utf8)
        let query = query(for: providerID)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            let attributes: [CFString: Any] = [
                kSecValueData: data,
                kSecAttrLabel: "Sudhar API key",
                kSecAttrSynchronizable: false,
            ]
            status = SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw APIKeyError.keychain(status) }
    }

    public func deleteKey(for providerID: String) throws {
        let status = SecItemDelete(query(for: providerID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw APIKeyError.keychain(status) }
    }

    /// Trims the key, and rejects anything that could not be sent in an HTTP header.
    static func validated(_ key: String) throws -> String {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) else {
            throw APIKeyError.malformed
        }
        return key
    }
}
