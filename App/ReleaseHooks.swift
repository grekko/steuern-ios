#if !DEBUG
import Foundation

// The Release counterparts of App/Debug: no overrides.
extension AppConfig {
    static var debugBase: URL? { nil }
    static var debugAccess: URL? { nil }
}

enum DebugHooks {
    static func start() {}
}
#endif
