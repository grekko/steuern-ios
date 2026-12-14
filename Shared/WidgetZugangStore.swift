import Foundation
import Security
import SteuernKit

/// The Widget-Zugang in the Keychain group the app and the Fällig-Widget share (spec widget.md, decision 1). The app
/// writes, the widget reads. Values never leave the Keychain except into the widget's request.
enum WidgetZugangStore {
    /// The Info.plist key `KeychainAccessGroup` of each target (`project.yml`), `$(AppIdentifierPrefix)de.grekko.steuern-ios.shared`
    /// as both targets' entitlements name it: no team ID in the code. Without the key the group is empty and every
    /// Keychain call fails, so the widget shows „Widget-Zugang fehlt" rather than reading another group.
    static let group = Bundle.main.object(forInfoDictionaryKey: "KeychainAccessGroup") as? String ?? ""
    static let service = "de.grekko.steuern-ios.widget"
    static let account = "api-token"
    /// The Cloudflare Access service token the widget sent until ADR 0002; deleted at launch (`removeServiceToken`).
    private static let formerAccounts = ["cf-access-client-id", "cf-access-client-secret"]

    static func read() -> WidgetZugang {
        WidgetZugang(apiToken: value(account))
    }

    enum WriteResult { case saved, invalid, keychainFailed }

    /// Writes the token a paste holds (FW-9); one Keychain item, so it is saved whole or not at all.
    static func write(_ paste: WidgetZugang.Paste) -> WriteResult {
        guard case let .token(token) = paste else { return .invalid }
        return set(account, token) ? .saved : .keychainFailed
    }

    /// Since ADR 0002 the widget sends no service token: no copy of one stays on the iPhone. Safe to run every launch.
    static func removeServiceToken() {
        formerAccounts.forEach { SecItemDelete(query($0) as CFDictionary) }
    }

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: group]
    }

    private static func value(_ account: String) -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Update, else add; readable after the first unlock (the widget refreshes while locked), never backed up or synced.
    private static func set(_ account: String, _ value: String) -> Bool {
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query(account).merging(attributes) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}
