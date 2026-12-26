import Testing
@testable import SteuernKit

/// Which tabs load their page again when opened after a form was sent in another (spec AB-3). `#expect` can't call a
/// mutating method, so each `open` stands on its own line.
struct StaleTabsTests {
    private let loaded: Set<String> = ["/", "/jahre", "/finanzamt"]

    @Test func aFormReloadsEachOtherTabOnce() {
        var tabs = StaleTabs()
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        let first = tabs.open("/finanzamt")
        #expect(!first)
        let second = tabs.open("/")
        #expect(second)
        let third = tabs.open("/")
        #expect(!third)
        let fourth = tabs.open("/jahre")
        #expect(fourth)
    }

    @Test func noFormReloadsNothing() {
        var tabs = StaleTabs()
        tabs.form(.newDocument, in: "/finanzamt", loaded: loaded)  // the launch, a preload, a pull to refresh
        let first = tabs.open("/")
        #expect(!first)
    }

    @Test func aTabWithoutAPageJustLoads() {
        var tabs = StaleTabs()
        tabs.form(.ended, in: "/", loaded: ["/", "/jahre"])
        let first = tabs.open("/finanzamt")
        #expect(!first)
    }

    @Test func aTabOpenedWhileTheFormRunsReloadsAgainOnceItIsDone() {
        var tabs = StaleTabs()
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        let first = tabs.open("/")
        #expect(first)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        let second = tabs.open("/")
        #expect(second)
    }

    @Test func twoFormsAtOnceReloadBothTabs() {
        var tabs = StaleTabs()
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        tabs.form(.started, in: "/", loaded: loaded)
        tabs.form(.ended, in: "/", loaded: loaded)
        // A reload would drop the form still running there, with its result: it waits for the next time.
        let first = tabs.open("/finanzamt")
        #expect(!first)
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        let second = tabs.open("/finanzamt")
        #expect(second)
        let third = tabs.open("/")
        #expect(third)
    }

    @Test func aPageReloadedWhileItsFormRunsEndsTheForm() {
        var tabs = StaleTabs()
        tabs.form(.started, in: "/finanzamt", loaded: loaded)
        let first = tabs.open("/")
        #expect(first)
        tabs.form(.newDocument, in: "/finanzamt", loaded: loaded)
        let second = tabs.open("/")
        #expect(second)
        tabs.form(.ended, in: "/", loaded: loaded)
        let third = tabs.open("/finanzamt")
        #expect(third)
    }

    @Test func aTabWhosePageWasLoadedAnewNeedsNoReload() {
        var tabs = StaleTabs()
        tabs.form(.ended, in: "/finanzamt", loaded: loaded)
        tabs.loadedAnew("/")
        let first = tabs.open("/")
        #expect(!first)
    }
}
