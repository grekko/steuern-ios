/// The tabs whose page may be out of date because another tab sent a form: each loads its page again the next time it
/// is opened (spec AB-3). Tabs are tracked by path. Forms can run in several tabs at once.
public struct StaleTabs: Equatable, Sendable {
    /// What a tab's web views (its own and its sheet's) report; the raw values are the page script's (`FormsScript`).
    public enum Event: String, Sendable {
        case started, ended
        /// A new page load. It drops a form still running in that tab, whose `ended` then never comes.
        case newDocument
    }

    private var stale: Set<String> = []
    private var submitting: Set<String> = []

    public init() {}

    /// Marks at the start too: a tab opened while a slow form runs may already see its change. A form Steuern refused
    /// marks as well; the reload it causes is harmless. `loaded`: the tabs that have a page.
    public mutating func form(_ event: Event, in path: String, loaded: Set<String>) {
        if event == .newDocument, !submitting.contains(path) { return }
        if event == .started { submitting.insert(path) } else { submitting.remove(path) }
        stale.formUnion(loaded.subtracting([path]))
    }

    /// Whether the tab being opened must load its page again; asking uses the mark up. Not while its own form runs: the
    /// reload would drop that form's result, so the mark stays for the next time.
    public mutating func open(_ path: String) -> Bool {
        !submitting.contains(path) && stale.remove(path) != nil
    }

    /// The tab's page is being loaded anyway (a link or a widget tap to it).
    public mutating func loadedAnew(_ path: String) {
        stale.remove(path)
    }
}
