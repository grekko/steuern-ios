import Foundation

/// Where a link opens (spec AB-1, AB-10): Steuern's pages in Hotwire, its own login page in the app's login screen,
/// every other site in a Safari sheet inside the app.
public enum LinkPolicy {
    public enum Destination: Equatable, Sendable {
        case app
        /// Steuern's own login (`/session/new`, Steuern ADR 0006), shown by the login screen rather than in a tab.
        case login
        /// Another site: http(s) in a Safari sheet, `mailto:` and `tel:` in their system app.
        case external
    }

    public static let loginPath = "/session/new"

    public static func destination(of url: URL, base: URL) -> Destination {
        guard sameOrigin(url, base) else { return .external }
        return isLogin(url) ? .login : .app
    }

    /// Steuern's login and what it posts to (`/session…`): no page of the app proper.
    static func isLogin(_ url: URL) -> Bool {
        let path = url.path()
        return path == "/session" || path.hasPrefix("/session/")
    }

    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        a.scheme == b.scheme && a.host() == b.host() && a.port == b.port
    }
}
