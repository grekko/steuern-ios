import Foundation

/// The app's three native tabs, Steuern's top navigation (spec AB-3). Fixed: the navigation has had the same three
/// links since Stage 1 (decisions.md, 4).
public enum SteuernTab: String, CaseIterable, Sendable {
    case uebersicht = "/"
    case jahre = "/jahre"
    case finanzamt = "/finanzamt"

    public var path: String { rawValue }

    public func url(base: URL) -> URL { URL(string: path, relativeTo: base)!.absoluteURL }

    /// The tab whose own page `url` is: its path exactly, any query; nil for every other page and host.
    public static func root(of url: URL, base: URL) -> SteuernTab? {
        guard LinkPolicy.sameOrigin(url, base) else { return nil }
        let path = url.path()
        return SteuernTab(rawValue: path.isEmpty ? "/" : path)
    }

    /// A link to another tab's own page switches to that tab (AB-4); nil keeps it where it is.
    public static func switchTarget(for url: URL, from tab: SteuernTab?, base: URL) -> SteuernTab? {
        guard let target = root(of: url, base: base), target != tab else { return nil }
        return target
    }

    /// A Steuern page that proves the app is signed in: any page of the host except Steuern's own login.
    public static func isSignedInPage(_ url: URL, base: URL) -> Bool {
        LinkPolicy.sameOrigin(url, base) && !url.path().hasPrefix("/session")
    }
}
