import Foundation

/// A URLSession delegate that never follows a redirect, so the widget sees the 3xx itself: Access answers with a 302 to
/// its login when the Bypass is gone (spec FW-7, ADR 0002). It also keeps the bearer token from travelling to a redirect
/// target.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
