import Foundation

/// Where a link opens (spec AB-1, AB-10): Steuern's pages in Hotwire, its Cloudflare Access login in the app's own
/// web view, every other site in a Safari sheet inside the app.
public enum LinkPolicy {
    public enum Destination: Equatable, Sendable {
        case app
        /// The Access login, shown in the app's own login web view rather than a Hotwire screen.
        case accessLogin
        /// Another site: http(s) in a Safari sheet, `mailto:` and `tel:` in their system app.
        case external
    }

    /// The Cloudflare Access team domain that serves the login of steuern.grekko.de.
    public static let access = URL(string: "https://grekko.cloudflareaccess.com")!

    public static func destination(of url: URL, base: URL, access: URL = access) -> Destination {
        if sameOrigin(url, base) { return url.path().hasPrefix("/cdn-cgi/access/") ? .accessLogin : .app }
        if sameOrigin(url, access) || isAccessHop(url, base: base) { return .accessLogin }
        return .external
    }

    /// Access's own steps (`/cdn-cgi/access/…`) on a sibling host under the same parent domain (G-HAUTH-2).
    static func isAccessHop(_ url: URL, base: URL) -> Bool {
        guard url.scheme == "https", let host = url.host(), let baseHost = base.host(),
              url.path().hasPrefix("/cdn-cgi/access/") else { return false }
        let parent = baseHost.split(separator: ".").suffix(2).joined(separator: ".")
        return host == parent || host.hasSuffix("." + parent)
    }

    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        a.scheme == b.scheme && a.host() == b.host() && a.port == b.port
    }

    /// The `exp` of a JWT such as `CF_Authorization`: the end of the Access session (AB-2, G-HAUTH-3).
    public static func jwtExpiry(_ token: String) -> Date? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = json["exp"] as? TimeInterval else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
}
