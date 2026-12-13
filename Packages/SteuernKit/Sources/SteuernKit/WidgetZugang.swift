import Foundation

/// The three secrets the Fällig-Widget sends (GLOSSARY: Widget-Zugang): Steuern's widget bearer token and this
/// iPhone's Cloudflare Access service token. Kept in the shared Keychain (`Shared/WidgetZugangStore.swift`).
public struct WidgetZugang: Equatable, Sendable {
    public let apiToken: String?
    public let clientID: String?
    public let clientSecret: String?

    public init(apiToken: String?, clientID: String?, clientSecret: String?) {
        self.apiToken = apiToken
        self.clientID = clientID
        self.clientSecret = clientSecret
    }

    /// All three are there: the widget can ask.
    public var isComplete: Bool {
        [apiToken, clientID, clientSecret].allSatisfy { !($0 ?? "").isEmpty }
    }

    /// What a paste on the Widget-Zugang sheet writes (spec FW-9 to FW-11).
    public enum Paste: Equatable, Sendable {
        /// Three lines: token, Client ID, Client Secret.
        case all(apiToken: String, clientID: String, clientSecret: String)
        /// One line: a rotated token; the service token stays.
        case tokenOnly(String)
        /// Anything else: nothing is written.
        case invalid
    }

    /// One or three non-empty lines, each trimmed; an empty line between them makes it invalid.
    public static func paste(_ text: String?) -> Paste {
        let lines = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !lines.contains(where: \.isEmpty) else { return .invalid }
        switch lines.count {
        case 1: return .tokenOnly(lines[0])
        case 3: return .all(apiToken: lines[0], clientID: lines[1], clientSecret: lines[2])
        default: return .invalid
        }
    }
}
