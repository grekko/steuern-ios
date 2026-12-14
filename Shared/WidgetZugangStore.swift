import Foundation
import Security
import SteuernKit

/// The Widget-Zugang in the Keychain group the app and the Fällig-Widget share (spec widget.md, decision 1;
/// `rails-companion-ios/reference/native-api.md`, "Where the tokens live"). The app writes, the widget reads. Values
/// never leave the Keychain except into the widget's request.
enum WidgetZugangStore {
    /// `$(AppIdentifierPrefix)de.grekko.steuern-ios.shared`, as both targets' entitlements name it.
    static let group = "G42DG8HWAK.de.grekko.steuern-ios.shared"
    static let service = "de.grekko.steuern-ios.widget"

    enum Account: String, CaseIterable {
        case apiToken = "api-token"
        case clientID = "cf-access-client-id"
        case clientSecret = "cf-access-client-secret"
    }

    static func read() -> WidgetZugang {
        WidgetZugang(apiToken: value(.apiToken), clientID: value(.clientID), clientSecret: value(.clientSecret))
    }

    enum WriteResult { case saved, invalid, keychainFailed }

    /// Writes what a paste holds (FW-9, FW-10), all of it or nothing: when the Keychain refuses one value, the values
    /// written before it go back to what they were.
    static func write(_ paste: WidgetZugang.Paste) -> WriteResult {
        let values: [(Account, String)]
        switch paste {
        case let .all(apiToken, clientID, clientSecret):
            values = [(.apiToken, apiToken), (.clientID, clientID), (.clientSecret, clientSecret)]
        case let .tokenOnly(apiToken):
            values = [(.apiToken, apiToken)]
        case .invalid:
            return .invalid
        }
        let before = values.map { account, _ in (account, value(account)) }
        for (account, new) in values where !set(account, new) {
            for (account, old) in before {
                if let old { _ = set(account, old) } else { SecItemDelete(query(account) as CFDictionary) }
            }
            return .keychainFailed
        }
        return .saved
    }

    private static func query(_ account: Account) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account.rawValue,
         kSecAttrAccessGroup as String: group]
    }

    private static func value(_ account: Account) -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Update, else add; readable after the first unlock (the widget refreshes while locked), never backed up or synced.
    private static func set(_ account: Account, _ value: String) -> Bool {
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query(account).merging(attributes) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}
