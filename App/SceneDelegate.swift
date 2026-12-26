@preconcurrency import HotwireNative
import UIKit
import WebKit
import WidgetKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        Self.configureHotwire()
        let window = UIWindow(windowScene: windowScene)
        self.window = window
        window.makeKeyAndVisible()  // before routing: a sheet routed while the window is hidden never appears
        AppRouter.shared.attach(window)
        connectionOptions.urlContexts.forEach { AppRouter.shared.open($0.url) }
    }

    /// A widget tap while the app runs (spec widget.md, decision 8).
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        contexts.forEach { AppRouter.shared.open($0.url) }
    }

    /// A Buchung changed in the app shows in the widget soon after (spec AB-16).
    func sceneDidEnterBackground(_ scene: UIScene) {
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func configureHotwire() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        // Steuern hides its nav links for this user agent (spec AB-13, contract section 2).
        Hotwire.config.applicationUserAgentPrefix = "Steuern-App; app-version: \(version);"
        Hotwire.config.pathConfiguration.matchQueryStrings = false
        Hotwire.config.makeCustomWebView = { configuration in
            configuration.userContentController.addUserScript(TabsScript.script)
            configuration.userContentController.addUserScript(FormsScript.script)
            let messages = PageMessages()
            configuration.userContentController.add(messages, name: TabsScript.name)
            configuration.userContentController.add(messages, name: FormsScript.name)
            let webView = WKWebView(frame: .zero, configuration: configuration)
            #if DEBUG
            webView.isInspectable = true
            #endif
            return webView
        }
        Hotwire.config.defaultNavigationController = { MainActor.assumeIsolated { TabNavigationController() } }
        Hotwire.config.defaultViewController = { url in MainActor.assumeIsolated { PageViewController(url: url) } }
        Hotwire.registerRouteDecisionHandlers([LinkPolicyRouteHandler()])
        loadPathConfiguration()
    }

    /// The bundled copy first, then Steuern's own (contract section 3).
    static func loadPathConfiguration() {
        Hotwire.loadPathConfiguration(from: [
            .file(Bundle.main.url(forResource: "path-configuration", withExtension: "json")!),
            .server(AppConfig.base.appending(path: "native/path_configuration/ios_v1.json")),
        ])
    }
}
