import SteuernKit
import UIKit
import WebKit

/// Steuern's own login page (`/session/new`, Steuern ADR 0006) in a plain web view on the default data store, so the
/// session cookie it sets is the one the Hotwire web views use (spec AB-1, ADR 0005). Done at the first Steuern page
/// that isn't the login page: a wrong password lands on `/session/new` again and stays. Turbo submits the form with a
/// fetch and moves the URL itself, so the URL is watched, not only the navigations.
final class LoginViewController: UIViewController, WKNavigationDelegate {
    private let done: (URL) -> Void
    private var finished = false
    private var urlObservation: NSKeyValueObservation?
    private lazy var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())

    init(done: @escaping (URL) -> Void) {
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        webView.navigationDelegate = self
        #if DEBUG
        webView.isInspectable = true
        #endif
        urlObservation = webView.observe(\.url) { [weak self] webView, _ in
            MainActor.assumeIsolated { self?.check(webView.url) }
        }
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        webView.load(URLRequest(url: AppConfig.loginURL))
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
        check(webView.url)
    }

    /// A non-2xx answer (a 502 while the NAS is down) is no login page: the error view with the retry covers it.
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let status = (response.response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            showConnectionError()
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showConnectionError()
    }

    private func showConnectionError() {
        guard !finished else { return }
        ConnectionErrorView.present(on: self) { [weak self] in
            self?.webView.load(URLRequest(url: AppConfig.loginURL))
        }
    }

    private func check(_ landed: URL?) {
        guard !finished, let landed, AppConfig.landing(of: landed) == .signedIn else { return }
        finished = true
        log.info("Login done at \(landed.path(), privacy: .public)")
        done(landed)
    }
}
