import Foundation
import Security

public enum KeychainCredentialError: LocalizedError, Sendable {
    case unreadableToken
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unreadableToken:
            return "The saved Home Assistant access token could not be decoded."
        case .osStatus(let status):
            if status == errSecMissingEntitlement {
                return "Keychain access is unavailable in this build."
            }
            return "Keychain error (\(status))."
        }
    }
}

public protocol CredentialStore: Sendable {
    func save(token: String, for account: String) throws
    func loadToken(for account: String) throws -> String?
    func deleteToken(for account: String) throws
}

/// Keychain-backed access token storage matching Home Assistant Companion security practices,
/// with an automatic UserDefaults fallback on unsigned simulator builds.
public struct KeychainCredentialStore: CredentialStore {
    private let service: String
    private let simulatorPrefix = "hatv.sim.token."

    public init(service: String = "app.delattre.me.HATV.credentials") {
        self.service = service
    }

    public func save(token: String, for account: String) throws {
        if isSimulator {
            UserDefaults.standard.set(token, forKey: simulatorPrefix + account)
            return
        }

        let data = Data(token.utf8)
        let query = baseQuery(for: account)
        let updateStatus = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            throw KeychainCredentialError.osStatus(updateStatus)
        }

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainCredentialError.osStatus(addStatus)
        }
    }

    public func loadToken(for account: String) throws -> String? {
        if isSimulator {
            return UserDefaults.standard.string(forKey: simulatorPrefix + account)
        }

        var query = baseQuery(for: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainCredentialError.osStatus(status)
        }
        guard let data = result as? Data, let token = String(data: data, encoding: .utf8) else {
            throw KeychainCredentialError.unreadableToken
        }
        return token
    }

    public func deleteToken(for account: String) throws {
        if isSimulator {
            UserDefaults.standard.removeObject(forKey: simulatorPrefix + account)
            return
        }

        let status = SecItemDelete(baseQuery(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainCredentialError.osStatus(status)
        }
    }

    private func baseQuery(for account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }
}
