import Foundation

/// A native tab: one link of Steuern's top navigation (`nav.main > a`), read from the page (spec AB-3, ADR 0003). Its
/// path is its identity; the title is the web's text.
public struct SteuernTab: Hashable, Codable, Sendable {
    public let path: String
    public let title: String

    public init(path: String, title: String) {
        self.path = path
        self.title = title
    }

    public func url(base: URL) -> URL { URL(string: path, relativeTo: base)!.absoluteURL }

    /// The page script's `tabs: [{title, href}]` in the page's order, one per path. Nil when none is left: a page
    /// without Steuern's nav (the login page, an error page) leaves the tabs as they are.
    public static func list(message: Any, base: URL) -> [SteuernTab]? {
        guard let raw = (message as? [String: Any])?["tabs"] as? [Any] else { return nil }
        var seen: Set<String> = []
        let tabs = raw.compactMap { $0 as? [String: Any] }.compactMap { entry -> SteuernTab? in
            guard let title = (entry["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let url = (entry["href"] as? String).flatMap(URL.init(string:)), LinkPolicy.sameOrigin(url, base),
                  case let path = path(of: url), !path.hasPrefix("//"),  // `//…` would resolve to another host
                  seen.insert(path).inserted else { return nil }
            return SteuernTab(path: path, title: title)
        }
        return tabs.isEmpty ? nil : tabs
    }

    /// The list the last page had, so the tab bar is complete before the first page loads; `initial` before any.
    public static func stored(in defaults: UserDefaults, initial: [SteuernTab]) -> [SteuernTab] {
        let tabs = defaults.data(forKey: "tabs").flatMap { try? JSONDecoder().decode([SteuernTab].self, from: $0) }
        return tabs.flatMap { $0.isEmpty ? nil : $0 } ?? initial
    }

    public static func store(_ tabs: [SteuernTab], in defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(tabs), forKey: "tabs")
    }

    static func path(of url: URL) -> String {
        url.path().isEmpty ? "/" : url.path()
    }

    /// A Steuern page that proves the app is signed in: any page of the host except Steuern's own login.
    public static func isSignedInPage(_ url: URL, base: URL) -> Bool {
        LinkPolicy.sameOrigin(url, base) && !url.path().hasPrefix("/session")
    }
}

extension [SteuernTab] {
    /// The tab whose own page `url` is: its path exactly, any query; nil for every other page and host.
    public func root(of url: URL, base: URL) -> SteuernTab? {
        guard LinkPolicy.sameOrigin(url, base) else { return nil }
        return first { $0.path == SteuernTab.path(of: url) }
    }

    /// The tab `url` should be shown in at its root, or nil to let Hotwire take it (AB-4). `shown` is the page on
    /// screen when the tab shows only its one page with nothing over it, else nil (a sheet, a pushed page).
    public func switchTarget(for url: URL, from tab: SteuernTab?, shown: URL?, base: URL) -> SteuernTab? {
        guard let target = root(of: url, base: base) else { return nil }
        let atRoot = shown.flatMap { root(of: $0, base: base) }
        return target == tab && atRoot == target ? nil : target
    }
}
