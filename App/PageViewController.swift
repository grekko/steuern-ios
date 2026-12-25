@preconcurrency import HotwireNative
import UIKit
import WebKit

/// Every Steuern page. Keeps the bar's title on the page's `<title>`, which Hotwire reads once at the render, when
/// WebKit may not have it yet (G-HUI-1); fits itself to the stack it lands in (`AppRouter.fit`).
final class PageViewController: HotwireWebViewController {
    /// Shows the page a form's redirect fetched, until it has rendered (`AppRouter.pageRendered`, AB-18).
    var isFormResult = false
    private var titleObservation: NSKeyValueObservation?

    override init(url: URL) {
        super.init(url: url)
        // iPad's top tab bar takes the bar's centre, so the title moves to the leading edge (ADR 0004).
        if UIDevice.current.userInterfaceIdiom == .pad { navigationItem.style = .editor }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        guard let parent else { return }
        AppRouter.shared.fit(self, into: parent)
    }

    override func visitableDidActivateWebView(_ webView: WKWebView) {
        super.visitableDidActivateWebView(webView)
        titleObservation = webView.observe(\.title) { [weak self] webView, _ in
            MainActor.assumeIsolated {
                guard let title = webView.title, !title.isEmpty else { return }
                self?.navigationItem.title = title
            }
        }
    }

    override func visitableWillDeactivateWebView() {
        titleObservation = nil
        super.visitableWillDeactivateWebView()
    }

    override func visitableDidRender() {
        super.visitableDidRender()
        if let landed = visitableView.webView?.url { AppRouter.shared.pageRendered(self, landed: landed) }
    }
}
