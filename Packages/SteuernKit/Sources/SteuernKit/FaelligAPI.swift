import Foundation

/// The Fällig-Widget's request to `GET /api/v1/widget` and how it reads the answer (spec FW-7, FW-12; contract
/// section 4). Cloudflare Access bypasses this one path (ADR 0002): the widget sends only Steuern's widget token.
/// Its `URLSession` follows no redirect (`Shared/NoRedirects.swift`), so a 3xx reaches `outcome`.
public struct FaelligAPI: Sendable {
    public enum Outcome: Equatable, Sendable {
        case faellig(Faellig)
        /// 401 (the widget token), 403 or any 3xx (Access answering because its bypass is missing), or no Zugang:
        /// „Widget-Zugang fehlt".
        case needsZugang
        /// 429, 5xx, offline, or something other than Steuern's `application/json`: keep showing the last good entry.
        case keepLast
    }

    public let base: URL

    public init(base: URL) { self.base = base }

    /// Nil without a token: nothing to send.
    public func request(_ zugang: WidgetZugang?) -> URLRequest? {
        guard let zugang, zugang.isComplete, let token = zugang.apiToken else { return nil }
        var request = URLRequest(url: URL(string: "/api/v1/widget", relativeTo: base)!.absoluteURL, timeoutInterval: 15)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Only an answer from the base URL's host and port counts.
    public func outcome(data: Data?, response: URLResponse?) -> Outcome {
        guard let http = response as? HTTPURLResponse, http.url?.host() == base.host(), http.url?.port == base.port
        else { return .keepLast }
        if http.statusCode == 401 || http.statusCode == 403 || (300..<400).contains(http.statusCode) { return .needsZugang }
        // `mimeType` leaves out "; charset=utf-8", which Rails adds. An HTML error page never reaches the decoder.
        guard http.statusCode == 200, http.mimeType?.lowercased() == "application/json", let data, let faellig = try? Faellig.decode(data) else { return .keepLast }
        return .faellig(faellig)
    }
}
