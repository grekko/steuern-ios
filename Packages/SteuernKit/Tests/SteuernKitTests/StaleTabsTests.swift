import Testing
@testable import SteuernKit

/// Which tabs load their page again when opened after a form was sent in another (spec AB-3).
final class StaleTabsTests {
    private var tabs = StaleTabs()
    private let loaded: Set<String> = ["/", "/jahre", "/finanzamt"]

    /// Opens the tab: whether it loads its page again.
    private func reloads(_ path: String) -> Bool { tabs.open(path) }

    @Test func aFormReloadsEachOtherTabOnce() {
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/finanzamt") == false)
        #expect(reloads("/") == true)
        #expect(reloads("/") == false)
        #expect(reloads("/jahre") == true)
    }

    @Test func noFormReloadsNothing() {
        tabs.form(.newDocument, in: "/finanzamt", loaded: loaded)  // the launch, a preload, a pull to refresh
        #expect(reloads("/") == false)
    }

    @Test func aTabWithoutAPageJustLoads() {
        tabs.form(.ended, in: "/", loaded: ["/", "/jahre"])
        #expect(reloads("/finanzamt") == false)
    }

    @Test func aTabOpenedWhileTheFormRunsReloadsAgainOnceItIsDone() {
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/") == true)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/") == true)
    }

    @Test func twoFormsAtOnceReloadBothTabs() {
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        tabs.form(.started, in: "/", loaded: loaded)
        tabs.form(.ended, in: "/", loaded: loaded)
        // A reload would drop the form still running there, with its result: it waits for the next time.
        #expect(reloads("/finanzamt") == false)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/finanzamt") == true)
        #expect(reloads("/") == true)
    }

    @Test func aPageReloadedWhileItsFormRunsEndsTheForm() {
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/") == true)
        tabs.form(.newDocument, in: "/finanzamt", loaded: loaded)
        #expect(reloads("/") == true)
        tabs.form(.ended, in: "/", loaded: loaded)
        #expect(reloads("/finanzamt") == true)
    }

    @Test func aTabWhosePageWasLoadedAnewNeedsNoReload() {
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        tabs.loadedAnew("/")
        #expect(reloads("/") == false)
    }
}
