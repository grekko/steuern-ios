import Foundation

/// A URLSession delegate that never follows a redirect, so the widget sees the 3xx itself: a 3xx is no API answer (a
/// redirect to a login page, spec FW-7). It also keeps the bearer token from travelling to a redirect
/// target.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
