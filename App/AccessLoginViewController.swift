import SteuernKit
import UIKit
import WebKit

/// The Cloudflare Access login (email one-time PIN) in a plain web view on the default data store, so the cookie it
/// sets is the one the Hotwire web views use (spec AB-1, G-HAUTH-1). Done when Access hands back to a Steuern page.
final class AccessLoginViewController: UIViewController, WKNavigationDelegate {
    private let url: URL
    private let done: (URL) -> Void
    private var finished = false
    private lazy var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())

    init(url: URL, done: @escaping (URL) -> Void) {
        self.url = url
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        webView.navigationDelegate = self
        #if DEBUG
        webView.isInspectable = true
        #endif
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        webView.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url, action.targetFrame?.isMainFrame ?? false else { return .allow }
        if AppConfig.destination(of: target) == .external {
            await UIApplication.shared.open(target)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let landed = webView.url, AppConfig.destination(of: landed) == .app else { return }
        finish(at: landed)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard !finished else { return }
        ConnectionErrorView.present(on: self) { [weak self] in
            guard let self else { return }
            webView.load(URLRequest(url: url))
        }
    }

    private func finish(at landed: URL) {
        guard !finished else { return }
        finished = true
        log.info("Access login done at \(landed.path(), privacy: .public)")
        Task { await Self.keepAccessCookie() }
        done(landed)
    }

    /// `CF_Authorization` can arrive without an expiry, which WebKit drops when the app quits: store it again with the
    /// `exp` of its JWT (spec AB-2, G-HAUTH-3).
    static func keepAccessCookie() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        for cookie in await store.allCookies() where cookie.name == "CF_Authorization" && cookie.expiresDate == nil {
            guard let expiry = LinkPolicy.jwtExpiry(cookie.value), var properties = cookie.properties else { continue }
            properties[.expires] = expiry
            properties.removeValue(forKey: .discard)
            if let persistent = HTTPCookie(properties: properties) {
                await store.setCookie(persistent)
                log.info("CF_Authorization kept until \(expiry, privacy: .public)")
            }
        }
    }
}
