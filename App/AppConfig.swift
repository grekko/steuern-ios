import Foundation
import SteuernKit

/// Where the app points. Release builds always use steuern.grekko.de; Debug builds can be pointed at the local stub
/// (`bin/stub-server`) with `xcrun simctl spawn <udid> defaults write de.grekko.steuern-ios baseURL http://localhost:<port>`.
enum AppConfig {
    static let base: URL = debugBase ?? URL(string: "https://steuern.grekko.de")!
    static let loginURL = base.appending(path: LinkPolicy.loginPath)

    static func destination(of url: URL) -> LinkPolicy.Destination {
        LinkPolicy.destination(of: url, base: base)
    }

    static func landing(of url: URL) -> Landing {
        Landing(url, base: base)
    }
}
