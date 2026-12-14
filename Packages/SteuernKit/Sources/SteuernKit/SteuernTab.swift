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

    /// The tab `url` should be shown in at its root, or nil to let Hotwire take it (AB-4). `shown` is the page on
    /// screen when the tab shows only its one page with nothing over it, else nil (a sheet, a pushed page).
    public static func switchTarget(for url: URL, from tab: SteuernTab?, shown: URL?, base: URL) -> SteuernTab? {
        guard let target = root(of: url, base: base) else { return nil }
        let atRoot = shown.flatMap { root(of: $0, base: base) }
        return target == tab && atRoot == target ? nil : target
    }

    /// A Steuern page that proves the app is signed in: any page of the host except Steuern's own login.
    public static func isSignedInPage(_ url: URL, base: URL) -> Bool {
        LinkPolicy.sameOrigin(url, base) && !url.path().hasPrefix("/session")
    }
}
