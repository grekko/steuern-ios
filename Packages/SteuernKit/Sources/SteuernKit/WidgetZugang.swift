import Foundation

/// The secret the Fällig-Widget sends (GLOSSARY: Widget-Zugang): Steuern's widget bearer token, alone (ADR 0002;
/// Cloudflare Access itself is gone since Steuern ADR 0006), so no service token goes along. Kept in the shared Keychain
/// (`Shared/WidgetZugangStore.swift`).
public struct WidgetZugang: Equatable, Sendable {
    public let apiToken: String?

    public init(apiToken: String?) { self.apiToken = apiToken }

    /// The token is there: the widget can ask.
    public var isComplete: Bool { !(apiToken ?? "").isEmpty }

    /// What a paste on the Widget-Zugang sheet writes (spec FW-9, FW-11).
    public enum Paste: Equatable, Sendable {
        /// One line: the token.
        case token(String)
        /// Anything else: nothing is written.
        case invalid
    }

    /// One non-empty line, trimmed.
    public static func paste(_ text: String?) -> Paste {
        let lines = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard lines.count == 1, !lines[0].isEmpty else { return .invalid }
        return .token(String(lines[0]))
    }
}
