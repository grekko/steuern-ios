import Foundation
import SteuernKit

/// Where the app points. Release builds always use steuern.grekko.de; Debug builds can be pointed at the local stub
/// (`bin/stub-server`) with `xcrun simctl spawn <udid> defaults write de.grekko.steuern-ios baseURL http://localhost:<port>`.
enum AppConfig {
    static let base: URL = debugBase ?? URL(string: "https://steuern.grekko.de")!
    static let access: URL = debugAccess ?? LinkPolicy.access

    static func destination(of url: URL) -> LinkPolicy.Destination {
        LinkPolicy.destination(of: url, base: base, access: access)
    }
}

extension SteuernTab {
    var title: String {
        switch self {
        case .uebersicht: String(localized: "tab.uebersicht", defaultValue: "Übersicht")
        case .jahre: String(localized: "tab.jahre", defaultValue: "Jahre")
        case .finanzamt: String(localized: "tab.finanzamt", defaultValue: "Finanzamt")
        }
    }

    /// SF Symbols of spec AB-3.
    var symbol: String {
        switch self {
        case .uebersicht: "list.bullet.rectangle"
        case .jahre: "calendar"
        case .finanzamt: "building.columns"
        }
    }
}
