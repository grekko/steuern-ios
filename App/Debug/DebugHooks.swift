#if DEBUG
import Foundation
@preconcurrency import HotwireNative

// Debug-only (excluded from Release by EXCLUDED_SOURCE_FILE_NAMES "Debug*.swift"). Read from UserDefaults, so
// `defaults write` survives a launch by URL, which drops launch arguments.
extension AppConfig {
    /// `baseURL http://localhost:<port>`: the stub server instead of steuern.grekko.de (spec AB-14).
    static var debugBase: URL? { UserDefaults.standard.string(forKey: "baseURL").flatMap(URL.init(string:)) }

    /// The stub plays Cloudflare Access on 127.0.0.1 at the same port (`bin/stub-server`).
    static var debugAccess: URL? {
        guard let base = debugBase, base.host() == "localhost" else { return nil }
        return URL(string: "http://127.0.0.1:\(base.port ?? 80)")
    }
}

enum DebugHooks {
    static func start() {
        Hotwire.config.debugLoggingEnabled = true
        // The Release gate's sentinel (bin/release-gate-list.txt): an archive is stripped, so this text guards it.
        log.notice("Steuern Debug hooks active: baseURL override")
    }
}
#endif
