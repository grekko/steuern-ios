@preconcurrency import HotwireNative
import SteuernKit
import UIKit
import WebKit

/// The tab bar (spec AB-3, ADR 0003): one tab per link of Steuern's top navigation, each with its own Navigator, so a
/// tab keeps its page while another shows. Not Hotwire's `HotwireTabBarController`: its `load` makes every Navigator
/// anew, and the tabs here are rebuilt from the page, keeping the pages of the tabs that stay.
@MainActor
final class TabBarController: UITabBarController, UITabBarControllerDelegate {
    private(set) var steuernTabs: [SteuernTab] = []  // `tabs` is UIKit's
    private var navigators: [String: Navigator] = [:]  // by the tab's path; reach one through `navigator(_:)`
    private unowned let navigatorDelegate: NavigatorDelegate
    private var staleTabs = StaleTabs()

    init(_ steuernTabs: [SteuernTab], navigatorDelegate: NavigatorDelegate) {
        self.navigatorDelegate = navigatorDelegate
        super.init(nibName: nil, bundle: nil)
        mode = .tabBar
        update(steuernTabs)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `read` is the page's top navigation. A path that stays keeps its tab, Navigator and page, and stays selected if
    /// it was; when the selected one is gone the first tab is selected. The caller starts the selected tab.
    /// ponytail: five tabs fit the iPhone before iOS's "Mehr" list, which doesn't show a Navigator's page. Handle more
    /// when Steuern gets a sixth top link (ADR 0003).
    func update(_ read: [SteuernTab]) {
        let selected = selectedTab?.identifier
        // UIKit reports a selection while the tabs change: that must not start a tab before the router has routed.
        delegate = nil
        defer { delegate = self }
        steuernTabs = read
        navigators = Dictionary(uniqueKeysWithValues: read.map { tab in
            (tab.path, navigators[tab.path] ?? Navigator(
                configuration: .init(name: tab.path, startLocation: tab.url(base: AppConfig.base)), delegate: navigatorDelegate))
        })
        // Workaround for an iOS bug (27.3, iPhone Duo's side bar): a shown bar keeps the kept tabs' old places, so two tabs
        // are drawn on top of each other until a tap. `setTabs(_:animated:)` and `performBatchUpdates` do the same; a bar
        // hidden during the change is laid out anew. Nothing is drawn in between, so it doesn't flicker. Only where the
        // bar stands upright (a side bar): hiding the bottom bar of an iPhone moves a page scrolled to its end 49 pt down,
        // under the bar, until the next swipe, and the bug isn't there.
        let sideBar = tabBar.bounds.height > tabBar.bounds.width
        isTabBarHidden = sideBar
        defer { isTabBarHidden = false }
        tabs = read.map { tab in
            let navigator = navigators[tab.path]!
            let item = tabs.first { $0.identifier == tab.path }
                ?? UITab(title: tab.title, image: UIImage(systemName: tab.symbol), identifier: tab.path) { _ in
                    navigator.rootViewController
                }
            item.title = tab.title
            return item
        }
        read.selection(keeping: selected).map(select)
    }

    /// The selected tab, or the first.
    var current: SteuernTab { steuernTabs.selection(keeping: selectedTab?.identifier)! }

    func navigator(_ tab: SteuernTab) -> Navigator? { navigators[tab.path] }

    func tab(of navigator: Navigator) -> SteuernTab? {
        steuernTabs.first { self.navigator($0) === navigator }
    }

    /// The tab whose stack, or sheet stack, holds `controller`.
    func tab(holding controller: UIViewController) -> SteuernTab? {
        steuernTabs.first { tab in
            let navigator = navigator(tab)!
            return controller.navigationController.map {
                $0 === navigator.rootViewController || $0 === navigator.modalRootViewController
            } ?? false
        }
    }

    /// Whether `controller` is a tab's sheet stack.
    func isSheetStack(_ controller: UIViewController) -> Bool {
        navigators.values.contains { $0.modalRootViewController === controller }
    }

    /// The paths of the tabs that have a page (shown, routed or preloading).
    var loadedPaths: Set<String> {
        Set(steuernTabs.map(\.path).filter { !(navigators[$0]?.rootViewController.viewControllers.isEmpty ?? true) })
    }

    func select(_ tab: SteuernTab) {
        selectedTab = self.tab(forIdentifier: tab.path) ?? selectedTab
    }

    /// Starts `tab` at its own page if it has no page yet.
    func start(_ tab: SteuernTab) {
        guard !loadedPaths.contains(tab.path) else { return }
        navigator(tab)?.start()
    }

    /// `tab` comes on screen: starts it, or loads the page it shows again if another tab sent a form since (AB-3).
    /// Hotwire's `markContentAsStale` doesn't do it: a page ignores its appearing when only the tab changes. Nor does
    /// `Session.reload`: it skips a preloaded page that was never on screen, and takes the page below one that was
    /// pushed while another tab showed. The full load also empties Turbo's snapshots, so going back loads anew too.
    func open(_ tab: SteuernTab) {
        let reload = staleTabs.open(tab.path)
        guard loadedPaths.contains(tab.path) else { return start(tab) }
        guard reload, let navigator = navigator(tab),
              let page = navigator.rootViewController.topViewController as? Visitable else { return }
        ConnectionErrorView.dismiss(from: page.visitableViewController)  // an earlier failed load's
        navigator.session.visit(page, reload: true)
    }

    /// `tab`'s page is being loaded anyway: opening it needs no reload.
    func loadedAnew(_ tab: SteuernTab) {
        staleTabs.loadedAnew(tab.path)
    }

    /// A page in `webView`, a tab's or its sheet's, reports a form (`FormsScript`).
    func form(_ event: StaleTabs.Event, in webView: WKWebView) {
        guard let tab = steuernTabs.first(where: { tab in
            let navigator = navigator(tab)!
            return navigator.session.webView === webView || navigator.modalSession.webView === webView
        }) else { return }
        staleTabs.form(event, in: tab.path, loaded: loadedPaths)
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
        guard selectedTab !== previousTab else { return }  // a second tap on the tab on screen only goes back to its first page
        open(current)
    }
}

/// Every Navigator's stack. Hotwire calls `dismiss` on a stack at every visit, to close the sheet it may have
/// presented, and UIKit hands the call to whoever presents: a background tab's preload (ADR 0003) would close a form
/// sheet or the Widget-Zugang sheet over the tab on screen. So a stack that isn't on screen closes nothing.
final class TabNavigationController: HotwireNavigationController {
    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        guard viewIfLoaded?.window != nil else {
            completion?()
            return
        }
        super.dismiss(animated: flag, completion: completion)
    }
}

extension SteuernTab {
    /// Steuern's three before any page has been read (AB-3); the web's text replaces the titles once read.
    static let initial = [
        SteuernTab(path: "/", title: String(localized: "tab.uebersicht", defaultValue: "Übersicht")),
        SteuernTab(path: "/jahre", title: String(localized: "tab.jahre", defaultValue: "Jahre")),
        SteuernTab(path: "/finanzamt", title: String(localized: "tab.finanzamt", defaultValue: "Finanzamt")),
    ]

    /// The page has no symbol: the app's own for Steuern's known tabs (AB-3), one neutral symbol for any other.
    var symbol: String {
        switch path {
        case "/": "list.bullet.rectangle"
        case "/jahre": "calendar"
        case "/finanzamt": "building.columns"
        default: "doc.text"
        }
    }
}

/// The page script that reads Steuern's top navigation (AB-3, ADR 0003): posts `nav.main > a` (title and `href`, in
/// the page's order) to `steuernTabs` after every Turbo render: `turbo:load` (a visit) and `turbo:morph` (a page refresh).
/// `textContent`, since Steuern hides `nav.main` in the app. A page without it posts an empty list, which changes
/// nothing.
@MainActor
enum TabsScript {
    static let name = "steuernTabs"
    static let script = WKUserScript(source: """
        (() => {
          const post = () => {
            const links = document.querySelectorAll("nav.main > a")
            window.webkit.messageHandlers.\(name).postMessage({ tabs: [...links].map(a => ({ title: a.textContent, href: a.href })) })
          }
          document.addEventListener("turbo:load", post)
          document.addEventListener("turbo:morph", post)
        })()
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true)
}

/// The page script that reports every form Turbo sends, and every new page load, to `steuernForms` (AB-3). Not Hotwire's
/// `formSubmissionDidStart` and `DidFinish`: they don't say which Navigator sent the form, and two can run at once.
@MainActor
enum FormsScript {
    static let name = "steuernForms"
    static let script = WKUserScript(source: """
        (() => {
          const post = event => window.webkit.messageHandlers.\(name).postMessage(event)
          post("\(StaleTabs.Event.newDocument.rawValue)")
          document.addEventListener("turbo:submit-start", () => post("\(StaleTabs.Event.started.rawValue)"))
          document.addEventListener("turbo:submit-end", () => post("\(StaleTabs.Event.ended.rawValue)"))
        })()
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true)
}

/// The page scripts' messages, handed to the router.
final class PageMessages: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }  // iOS delivers an embedded frame's messages too
        MainActor.assumeIsolated {
            switch message.name {
            case TabsScript.name: AppRouter.shared.tabsArrived(message.body)
            case FormsScript.name: AppRouter.shared.formArrived(message.body, from: message.webView)
            default: break
            }
        }
    }
}
