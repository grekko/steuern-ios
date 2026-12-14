@preconcurrency import HotwireNative
import SafariServices
import SteuernKit
import SwiftUI
import UIKit
import WidgetKit

/// Owns the window's root: the tab bar with one Hotwire Navigator per tab (spec AB-3), or the Access login before
/// it (AB-1). Sends a link to another tab's page to that tab (AB-4), forms to sheets through the path configuration
/// (AB-6), other sites to a Safari sheet (AB-10), and opens the Widget-Zugang sheet (AB-15, FW-8).
@MainActor
final class AppRouter: NSObject, @preconcurrency NavigatorDelegate {
    static let shared = AppRouter()

    private var window: UIWindow?
    private var tabBar: HotwireTabBarController?
    private var hotwireTabs: [SteuernTab: HotwireTab] = [:]
    private var submitting: Visitable?
    /// The other tabs started once a signed-in page rendered (AB-3); reset with every new tab bar.
    private var othersStarted = false
    private var pathConfigurationReloaded = false
    /// A widget tap that arrived before the tab bar or the sign-in: opened once a signed-in page has rendered.
    private var pendingTab: SteuernTab?
    /// A Widget-Zugang tap that arrived before a signed-in page rendered (FW-7 on a cold start): presented once the
    /// other tabs have started, because a navigator's first visit dismisses whatever the tab bar presents.
    private var pendingWidgetZugang = false
    /// The tab root `switchTo` is routing: its proposal is taken as is, not switched again (the login page it
    /// replaces is still the one shown).
    private var routingRoot: URL?

    func attach(_ window: UIWindow) {
        self.window = window
        startTabs()
    }

    // MARK: Tabs

    /// Every tab starts fresh: at launch and after the Access login. Only the selected tab loads; the others once its
    /// signed-in page has rendered (`pageRendered`), so a cold start meets the logins once.
    private func startTabs(at tab: SteuernTab = .uebersicht) {
        othersStarted = false
        let tabBar = HotwireTabBarController(navigatorDelegate: self, lazyLoadTabs: true)
        hotwireTabs = Dictionary(uniqueKeysWithValues: SteuernTab.allCases.map { tab in
            (tab, HotwireTab(id: tab.path, title: tab.title, image: UIImage(systemName: tab.symbol), url: tab.url(base: AppConfig.base)))
        })
        tabBar.mode = .tabBar
        self.tabBar = tabBar
        window?.rootViewController = tabBar
        tabBar.load(SteuernTab.allCases.compactMap { hotwireTabs[$0] })  // selects and starts the first tab
        if tab != .uebersicht {
            select(tab, in: tabBar)
            navigator(tab)?.start()
        }
    }

    private func select(_ tab: SteuernTab, in tabBar: HotwireTabBarController) {
        tabBar.selectedTab = tabBar.tabs.first { $0.identifier == tab.path } ?? tabBar.selectedTab
    }

    private func navigator(_ tab: SteuernTab) -> Navigator? {
        hotwireTabs[tab].flatMap { tabBar?.navigator(for: $0) }
    }

    private func tab(of navigator: Navigator) -> SteuernTab? {
        SteuernTab.allCases.first { self.navigator($0) === navigator }
    }

    /// Selects `tab` and shows its own page, reloaded; closes the sheet `closing` may show first (AB-4).
    func switchTo(_ tab: SteuernTab, closing from: Navigator? = nil) {
        guard let tabBar, let navigator = navigator(tab) else {
            pendingTab = tab
            return
        }
        if let from, from.rootViewController.presentedViewController != nil {
            from.rootViewController.dismiss(animated: true) { [weak self] in self?.switchTo(tab) }
            return
        }
        select(tab, in: tabBar)
        if navigator.rootViewController.viewControllers.isEmpty {
            navigator.start()
        } else {
            navigator.rootViewController.popToRootViewController(animated: false)
            routingRoot = tab.url(base: AppConfig.base)
            navigator.route(tab.url(base: AppConfig.base), options: VisitOptions(action: .replace))
        }
    }

    /// A page put into `parent`'s stack: the Übersicht's stack gets the Widget-Zugang button (AB-15); a sheet keeps
    /// its first line clear of its bar and doesn't let a scroll grow it (G-HSHEET-4).
    func fit(_ page: PageViewController, into parent: UIViewController) {
        if parent === navigator(.uebersicht)?.rootViewController {
            let item = UIBarButtonItem(image: UIImage(systemName: "key"), primaryAction: UIAction { [weak self] _ in
                self?.showWidgetZugang()
            })
            item.accessibilityLabel = String(localized: "widgetzugang.button", defaultValue: "Widget-Zugang")
            page.navigationItem.rightBarButtonItem = item
        } else if SteuernTab.allCases.contains(where: { navigator($0)?.modalRootViewController === parent }) {
            page.additionalSafeAreaInsets.top = 16
            page.sheetPresentationController?.prefersScrollingExpandsWhenScrolledToEdge = false
            page.visitableView.webView?.scrollView.contentInsetAdjustmentBehavior = .never
        }
    }

    /// A page rendered. The first signed-in one starts the other tabs, reloads the path configuration (its first load
    /// ran before any login, G-HNAV-9) and opens a held widget tap.
    func pageRendered(_ landed: URL) {
        guard tabBar != nil, SteuernTab.isSignedInPage(landed, base: AppConfig.base) else { return }
        if !pathConfigurationReloaded {
            pathConfigurationReloaded = true
            SceneDelegate.loadPathConfiguration()
        }
        if !othersStarted {
            othersStarted = true
            SteuernTab.allCases.forEach { navigator($0)?.start() }  // the selected one is running: start() skips it
        }
        if let tab = pendingTab {
            pendingTab = nil
            switchTo(tab)
        }
        if pendingWidgetZugang {
            pendingWidgetZugang = false
            showWidgetZugang()
        }
    }

    // MARK: Logins, other sites, the Widget-Zugang

    /// The Access login took over (first launch, or the Access session expired mid-use).
    func showLogin(_ url: URL) {
        guard !(window?.rootViewController is AccessLoginViewController) else { return }
        let selected = tabBar?.selectedTab.flatMap { tab in SteuernTab(rawValue: tab.identifier) } ?? .uebersicht
        tabBar = nil
        window?.rootViewController = AccessLoginViewController(url: url) { [weak self] landed in
            self?.startTabs(at: SteuernTab.root(of: landed, base: AppConfig.base) ?? selected)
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
            if othersStarted, tabBar != nil { showWidgetZugang() } else { pendingWidgetZugang = true }
        default: switchTo(.uebersicht)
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
           let target = SteuernTab.switchTarget(for: url, from: tab(of: navigator), shown: soleURL(of: navigator), base: AppConfig.base) {
            DispatchQueue.main.async { [weak self] in self?.switchTo(target, closing: navigator) }
            return .reject
        }
        // A sheet's form that saved refreshes the page behind: show its last picture meanwhile (G-HSHEET-3).
        if proposal.presentation == .refresh || proposal.presentation == .clearAll {
            (navigator.rootViewController.topViewController as? Visitable)?.visitableView.updateScreenshot()
        }
        return .acceptCustom(PageViewController(url: url))
    }

    /// The page `navigator` shows when it is the only one, with nothing presented over it; else nil.
    private func soleURL(of navigator: Navigator) -> URL? {
        let stack = navigator.rootViewController
        guard stack.viewControllers.count == 1, stack.presentedViewController == nil else { return nil }
        return (stack.topViewController as? Visitable)?.currentVisitableURL
    }

    /// Turbo's progress bar is the browser's; in the app a submit shows a native spinner (AB-7).
    func formSubmissionDidStart(to url: URL) {
        submitting = tabBar?.activeNavigator.activeNavigationController.topViewController as? Visitable
        submitting?.showVisitableActivityIndicator()
    }

    func formSubmissionDidFinish(at url: URL) {
        submitting?.hideVisitableActivityIndicator()
        submitting = nil
    }

    func visitableDidFailRequest(_ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        ConnectionErrorView.present(on: visitable.visitableViewController, retry: retryHandler)
    }
}

/// Decides every route with SteuernKit's LinkPolicy (spec AB-1, AB-10). Replaces Hotwire's default handlers: the Access
/// login would otherwise open in SFSafariViewController, which doesn't share the app's cookies (G-HAUTH-1).
struct LinkPolicyRouteHandler: RouteDecisionHandler {
    let name = "link-policy"

    func matches(proposal: VisitProposal, configuration: Navigator.Configuration) -> Bool { true }

    func handle(proposal: VisitProposal, configuration: Navigator.Configuration, navigator: Navigating) -> Router.Decision {
        let url = proposal.url
        switch AppConfig.destination(of: url) {
        case .app:
            return .navigate
        case .accessLogin:
            MainActor.assumeIsolated { AppRouter.shared.showLogin(url) }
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
