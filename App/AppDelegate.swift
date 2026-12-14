import OSLog
import UIKit

let log = Logger(subsystem: "de.grekko.steuern-ios", category: "app")

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        DebugHooks.start()
        WidgetZugangStore.removeServiceToken()  // ADR 0002
        return true
    }
}
