@preconcurrency import HotwireNative
import SafariServices
import SteuernKit
import SwiftUI
import UIKit
import WebKit
import WidgetKit

/// Owns the window's root: the tab bar with one Hotwire Navigator per tab, read from Steuern's top navigation (spec
/// AB-3, ADR 0003), or the Anmeldung before it (AB-1, ADR 0005). Sends a link to another tab's page to that tab (AB-4), forms
/// to sheets through the path configuration (AB-6), other sites to a Safari sheet (AB-10), and opens the Widget-Zugang
/// sheet (AB-15, FW-8).
@MainActor
final class AppRouter: NSObject, @preconcurrency NavigatorDelegate {
    static let shared = AppRouter()

    private var window: UIWindow?
    private var tabBar: TabBarController?
    private var submitting: Visitable?
    /// Starts the other tabs one at a time once a page has rendered signed in (AB-3); new with every tab bar.
    private var preloader = TabPreloader()
    private var pathConfigurationReloaded = false
    /// A widget tap that arrived during the login screen: opened once a signed-in page has rendered.
    private var pendingUebersicht = false
    /// A Widget-Zugang tap that arrived before a signed-in page rendered (FW-7 on a cold start): presented once one has,
    /// because the selected tab's first visit dismisses whatever the tab bar presents.
    private var pendingWidgetZugang = false
    /// The tab root `switchTo` is routing: its proposal is taken as is, not switched again (the page it replaces
    /// is still the one shown).
    private var routingRoot: URL?

    func attach(_ window: UIWindow) {
        self.window = window
        startTabs()
    }

    // MARK: Tabs

    /// Every tab starts fresh: at launch and after the login screen, from the list the last page had (ADR 0003). Only
    /// the selected tab loads; the others once a signed-in page has rendered (`pageRendered`), so a cold start meets
    /// the logins once.
    private func startTabs(at path: String? = nil) {
        preloader = TabPreloader()
        let tabBar = TabBarController(SteuernTab.stored(in: .standard, initial: SteuernTab.initial), navigatorDelegate: self)
        self.tabBar = tabBar
        window?.rootViewController = tabBar
        tabBar.steuernTabs.selection(keeping: path).map(tabBar.select)
        tabBar.start(tabBar.current)
    }

    /// The page script's `nav.main` links (ADR 0003). A different list is stored and rebuilds the tab bar; the tabs
    /// that stay keep their pages.
    func tabsArrived(_ body: Any) {
        guard let tabBar, let tabs = SteuernTab.list(message: body, base: AppConfig.base), tabs != tabBar.steuernTabs else { return }
        SteuernTab.store(tabs, in: .standard)
        let selected = tabBar.current.path
        tabBar.update(tabs)
        if tabBar.current.path != selected { tabBar.open(tabBar.current) }
        preloadNext()
    }

    /// The page script's form events (AB-3): the other tabs load their page again when they are opened next.
    func formArrived(_ body: Any, from webView: WKWebView?) {
        guard let webView, let event = (body as? String).flatMap(StaleTabs.Event.init) else { return }
        tabBar?.form(event, in: webView)
    }

    /// Starts the next tab without a page in the background, if `TabPreloader` says so.
    private func preloadNext() {
        guard let tabBar, let path = preloader.next(tabs: tabBar.steuernTabs, loaded: tabBar.loadedPaths) else { return }
        tabBar.steuernTabs.first { $0.path == path }.map(tabBar.start)
    }

    /// The Übersicht, or the first tab if Steuern ever drops it.
    private var uebersicht: SteuernTab? {
        tabBar.flatMap { $0.steuernTabs.first { $0.path == "/" } ?? $0.steuernTabs.first }
    }

    /// Selects `tab` and shows its own page, reloaded; closes the sheet `closing` may show first (AB-4). `response` is
    /// the page a form's redirect already fetched: shown as is, since fetching it used up its flash message.
    func switchTo(_ tab: SteuernTab, closing from: Navigator? = nil, response: VisitResponse? = nil) {
        guard let tabBar, let navigator = tabBar.navigator(tab) else { return }
        if let from, from.rootViewController.presentedViewController != nil {
            from.rootViewController.dismiss(animated: true) { [weak self] in self?.switchTo(tab, response: response) }
            return
        }
        tabBar.loadedAnew(tab)
        tabBar.select(tab)
        if navigator.rootViewController.viewControllers.isEmpty {
            navigator.start()
        } else {
            navigator.rootViewController.popToRootViewController(animated: false)
            routingRoot = tab.url(base: AppConfig.base)
            navigator.route(tab.url(base: AppConfig.base), options: VisitOptions(action: .replace, response: response))
        }
    }

    /// A page put into `parent`'s stack: the Übersicht's stack gets the Widget-Zugang button (AB-15); a sheet keeps
    /// its first line clear of its bar (web safe-area padding, G-HSHEET-4) and doesn't let a scroll grow it.
    func fit(_ page: PageViewController, into parent: UIViewController) {
        if let uebersicht, parent === tabBar?.navigator(uebersicht)?.rootViewController {
            let item = UIBarButtonItem(image: UIImage(systemName: "key"), primaryAction: UIAction { [weak self] _ in
                self?.showWidgetZugang()
            })
            item.accessibilityLabel = String(localized: "widgetzugang.button", defaultValue: "Widget-Zugang")
            page.navigationItem.rightBarButtonItem = item
        } else if tabBar?.isSheetStack(parent) == true {
            page.additionalSafeAreaInsets.top = 16
            page.sheetPresentationController?.prefersScrollingExpandsWhenScrolledToEdge = false
        }
    }

    /// `page` rendered, `landed` as its web view ended up. Steuern's login page brings the Anmeldung back and counts
    /// as no sign-in (AB-17); the first signed-in page starts preloading the other tabs, reloads the path configuration
    /// (its first load ran before any login, G-HNAV-9) and opens a held widget tap.
    func pageRendered(_ page: UIViewController, landed: URL) {
        // Only a page of the current tab bar (a tab's or its sheet's): a late render from a tab bar the login screen
        // replaced, or from a closed sheet, must not bring the login screen up over a signed-in app.
        guard let tabBar, let tab = tabBar.tab(holding: page) else { return }
        // Going back after a form loads the page behind anew (AB-18). Turbo drops its snapshots at the submit, but
        // Hotwire stores the page left behind once more when the form's result is pushed over it (its `VisitOptions`
        // lose Turbo's `shouldCacheSnapshot: false`). So mark them stale only now, after that: a mark set when the
        // form is done is used up by the push itself.
        if let page = page as? PageViewController, page.isFormResult {
            page.isFormResult = false  // once: a later render of the page (back, pull to refresh) follows no form
            tabBar.navigator(tab)?.session.markSnapshotCacheAsStale()
        }
        switch AppConfig.landing(of: landed) {
        case .login: showLogin(); return
        case .other: return
        case .signedIn: break
        }
        preloader.rendered(path: tab.path)
        if !pathConfigurationReloaded {
            pathConfigurationReloaded = true
            SceneDelegate.loadPathConfiguration()
        }
        preloadNext()
        if pendingUebersicht, let uebersicht {
            pendingUebersicht = false
            switchTo(uebersicht)
        }
        if pendingWidgetZugang {
            pendingWidgetZugang = false
            showWidgetZugang()
        }
    }

    // MARK: Logins, other sites, the Widget-Zugang

    /// The Anmeldung takes over: Steuern sent a page to its login page (first launch, or the session is gone).
    func showLogin() {
        guard !(window?.rootViewController is LoginViewController) else { return }
        log.info("login screen")
        let selected = tabBar?.current.path
        tabBar = nil
        window?.rootViewController = LoginViewController { [weak self] landed in
            let tabs = SteuernTab.stored(in: .standard, initial: SteuernTab.initial)
            self?.startTabs(at: tabs.root(of: landed, base: AppConfig.base)?.path ?? selected)
        }
    }

    /// Another site in a Safari sheet over the current page (AB-10).
    func openExternal(_ url: URL) {
        let safari = SFSafariViewController(url: url)
        safari.modalPresentationStyle = .pageSheet
        topController()?.present(safari, animated: true)
    }

    /// The widget's taps (spec widget.md, decision 8): `steuern-app://uebersicht`, `steuern-app://widget-zugang`.
    func open(_ url: URL) {
        guard url.scheme == "steuern-app" else { return }
        switch url.host() {
        case "widget-zugang":
            if preloader.signedIn, tabBar != nil { showWidgetZugang() } else { pendingWidgetZugang = true }
        default:
            if let uebersicht { switchTo(uebersicht) } else { pendingUebersicht = true }
        }
    }

    func showWidgetZugang() {
        // A widget tap at launch arrives as the window's root is set: UIKit refuses to present until its view is in
        // the window, so present on the next turn of the run loop.
        DispatchQueue.main.async { [weak self] in self?.presentWidgetZugang() }
    }

    private func presentWidgetZugang() {
        guard let presenter = topController(), !(presenter is UIHostingController<WidgetZugangView>) else { return }
        var sheet: UIHostingController<WidgetZugangView>?
        sheet = UIHostingController(rootView: WidgetZugangView { sheet?.dismiss(animated: true) })
        presenter.present(sheet!, animated: true)
    }

    private func topController() -> UIViewController? {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    // MARK: NavigatorDelegate

    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        let url = proposal.url
        let routedHere = routingRoot == url
        routingRoot = nil
        // An empty stack is the tab's own start (`Navigator.start`), never a switch.
        let starting = navigator.rootViewController.viewControllers.isEmpty
        if !routedHere, !starting, proposal.context == .default,
           let tabBar, let target = tabBar.steuernTabs.switchTarget(for: url, from: tabBar.tab(of: navigator), shown: soleURL(of: navigator), base: AppConfig.base) {
            DispatchQueue.main.async { [weak self] in self?.switchTo(target, closing: navigator, response: proposal.options.response) }
            return .reject
        }
        // A sheet's form that saved refreshes the page behind: show its last picture meanwhile (G-HSHEET-3).
        if proposal.presentation == .refresh || proposal.presentation == .clearAll {
            (navigator.rootViewController.topViewController as? Visitable)?.visitableView.updateScreenshot()
        }
        let page = PageViewController(url: url)
        page.isFormResult = proposal.options.response != nil
        return .acceptCustom(page)
    }

    /// The page `navigator` shows when it is the only one, with nothing presented over it; else nil.
    private func soleURL(of navigator: Navigator) -> URL? {
        let stack = navigator.rootViewController
        guard stack.viewControllers.count == 1, stack.presentedViewController == nil else { return nil }
        return (stack.topViewController as? Visitable)?.currentVisitableURL
    }

    /// Turbo's progress bar is the browser's; in the app a submit shows a native spinner (AB-7).
    func formSubmissionDidStart(to url: URL) {
        submitting = tabBar.flatMap { $0.navigator($0.current) }?.activeNavigationController.topViewController as? Visitable
        submitting?.showVisitableActivityIndicator()
    }

    func formSubmissionDidFinish(at url: URL) {
        submitting?.hideVisitableActivityIndicator()
        submitting = nil
    }

    func visitableDidFailRequest(_ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        ConnectionErrorView.present(on: visitable.visitableViewController, retry: retryHandler)
        preloader.failed(path: tabBar?.tab(holding: visitable.visitableViewController)?.path)
        preloadNext()  // one broken tab doesn't stall the rest
    }
}

/// Decides every route with SteuernKit's LinkPolicy (spec AB-1, AB-10). Replaces Hotwire's default handlers: the login
/// page is the login screen's, not a tab's, and other sites open in the app's own Safari sheet.
struct LinkPolicyRouteHandler: RouteDecisionHandler {
    let name = "link-policy"

    func matches(proposal: VisitProposal, configuration: Navigator.Configuration) -> Bool { true }

    func handle(proposal: VisitProposal, configuration: Navigator.Configuration, navigator: Navigating) -> Router.Decision {
        let url = proposal.url
        switch AppConfig.destination(of: url) {
        case .app:
            return .navigate
        case .login:
            MainActor.assumeIsolated { AppRouter.shared.showLogin() }
        case .external:
            switch url.scheme {
            case "https", "http": MainActor.assumeIsolated { AppRouter.shared.openExternal(url) }
            case "mailto", "tel": MainActor.assumeIsolated { UIApplication.shared.open(url) }
            default: break
            }
        }
        return .cancel
    }
}
