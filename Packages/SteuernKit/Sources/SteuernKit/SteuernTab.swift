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
}

extension [SteuernTab] {
    /// The tab whose own page `url` is: its path exactly, any query; nil for every other page and host.
    public func root(of url: URL, base: URL) -> SteuernTab? {
        guard LinkPolicy.sameOrigin(url, base) else { return nil }
        return first { $0.path == SteuernTab.path(of: url) }
    }

    /// The tab to select in this list: the one at `selected`'s path while it stays, else the first.
    public func selection(keeping selected: String?) -> SteuernTab? {
        first { $0.path == selected } ?? first
    }

    /// The tab `url` should be shown in at its root, or nil to let Hotwire take it (AB-4). `shown` is the page on
    /// screen when the tab shows only its one page with nothing over it, else nil (a sheet, a pushed page).
    public func switchTarget(for url: URL, from tab: SteuernTab?, shown: URL?, base: URL) -> SteuernTab? {
        guard let target = root(of: url, base: base) else { return nil }
        let atRoot = shown.flatMap { root(of: $0, base: base) }
        return target == tab && atRoot == target ? nil : target
    }
}

/// Preloads the tabs without a page one at a time, in tab order, once a page has rendered signed in (spec AB-3, ADR
/// 0003). The next one starts once the previous one has rendered or failed, so one broken page doesn't stall the rest.
/// Tabs are tracked by path: a tab renamed while it preloads is still the same tab.
public struct TabPreloader: Equatable, Sendable {
    /// A page has rendered signed in since this tab bar started.
    public private(set) var signedIn = false
    /// Steuern's login page rendered: the next tab would meet it too, so nothing starts until a page renders signed in.
    private var atLogin = false
    private var inFlight: String?

    public init() {}

    /// A page of the tab at `path` rendered (nil: no tab's page). `signedIn`: it is a Steuern page other than the login.
    public mutating func rendered(path: String?, signedIn: Bool) {
        if path != nil, path == inFlight { inFlight = nil }
        atLogin = !signedIn
        if signedIn { self.signedIn = true }
    }

    /// A visit of the tab at `path` failed: a preload there is done.
    public mutating func failed(path: String?) {
        if path != nil, path == inFlight { inFlight = nil }
    }

    /// The path of the tab to preload now, or nil: before a signed-in page, at the login page, while a preload runs (in
    /// a tab still listed), or when every tab has a page.
    public mutating func next(tabs: [SteuernTab], loaded: Set<String>) -> String? {
        guard signedIn, !atLogin else { return nil }
        if let inFlight, tabs.contains(where: { $0.path == inFlight }) { return nil }
        inFlight = tabs.first { !loaded.contains($0.path) }?.path
        return inFlight
    }
}

/// What a page the app landed on says about the sign-in (spec AB-1, AB-17). Only a Steuern page proves it: Steuern
/// answers a visit without its session with a redirect to its login page (Steuern ADR 0006), which renders like any page.
public enum Landing: Equatable, Sendable {
    /// A Steuern page: preloading and a held widget tap may go on.
    case signedIn
    /// Steuern's login page: the login screen takes over, and the page counts as no sign-in.
    case login
    /// Another site: no say.
    case other

    public init(_ url: URL, base: URL) {
        switch LinkPolicy.destination(of: url, base: base) {
        case .app: self = .signedIn
        case .login: self = .login
        case .external: self = .other
        }
    }
}
