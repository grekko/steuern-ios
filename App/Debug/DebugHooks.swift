#if DEBUG
import Foundation
@preconcurrency import HotwireNative

// Debug-only (excluded from Release by EXCLUDED_SOURCE_FILE_NAMES "Debug*.swift"). Read from UserDefaults, so
// `defaults write` survives a launch by URL, which drops launch arguments.
extension AppConfig {
    /// `baseURL http://localhost:<port>`: the stub server instead of steuern.grekko.de (spec AB-14).
    static var debugBase: URL? { UserDefaults.standard.string(forKey: "baseURL").flatMap(URL.init(string:)) }
}

enum DebugHooks {
    static func start() {
        Hotwire.config.debugLoggingEnabled = true
        // The Release gate's sentinel (bin/release-gate-list.txt): an archive is stripped, so this text guards it.
        log.notice("Steuern Debug hooks active: baseURL override")
    }
}
#endif
