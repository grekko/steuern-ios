import Foundation
import SteuernKit
import Testing

/// The repo root, four folders above this file.
let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

/// docs/spec/payloads/widget.json, the same file bin/stub-server serves at /api/v1/widget.
func widgetFixture() throws -> Data {
    try Data(contentsOf: repo.appending(path: "docs/spec/payloads/widget.json"))
}

let berlin = TimeZone(identifier: "Europe/Berlin")!

func day(_ text: String, _ time: String = "12:00") -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = berlin
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: "\(text) \(time)")!
}

@Suite("Fällig-Widget: payload and text (FW-1 to FW-6)")
struct FaelligTests {
    let faellig: Faellig

    init() throws { faellig = try Faellig.decode(widgetFixture()) }

    @Test func decodesTheFixture() {
        #expect(faellig.anzahl == 4)
        #expect(faellig.ohneBetrag == 1)
        #expect(faellig.naechste.count == 4)
        #expect(faellig.naechste[1].betrag == nil)
        #expect(faellig.naechste[0].artLabel == "USt-VA")
    }

    @Test func headerAndTotal() {
        let now = day("2030-01-15")
        #expect(faellig.faelligBis(now: now, in: berlin) == "15.04.")
        #expect(faellig.summeText == "2.150,50 €")
        #expect(faellig.counts == "4 offen · 1 ohne Betrag")
    }

    @Test func countsLeaveOutOhneBetragAtZero() throws {
        let json = #"{"generated_at":"2030-01-15T17:04:00+01:00","bis":"2030-04-15","summe":"0","anzahl":1,"ohne_betrag":0,"naechste":[]}"#
        let one = try Faellig.decode(Data(json.utf8))
        #expect(one.counts == "1 offen")
    }

    /// FW-5: nothing due. No rows, no footer; the widget shows „Nichts fällig bis 15.04.".
    @Test func emptyPayload() throws {
        let json = #"{"generated_at":"2030-01-15T17:04:00+01:00","bis":"2030-04-15","summe":"0","anzahl":0,"ohne_betrag":0,"naechste":[]}"#
        let none = try Faellig.decode(Data(json.utf8))
        #expect(none.rows(limit: 3, now: day("2030-01-15"), in: berlin).isEmpty)
        #expect(none.footer(shown: 3) == "")
        #expect(none.faelligBis(now: day("2030-01-15"), in: berlin) == "15.04.")
    }

    /// A null or malformed Fälligkeit is never „überfällig" and shows „–"; a null art_label shows „–"; a Betrag that
    /// isn't a number shows „Betrag offen".
    @Test func oddFields() throws {
        let json = #"""
        {"generated_at":null,"bis":"2030-04-15","summe":null,"anzahl":3,"ohne_betrag":0,"naechste":[
          {"id":1,"art":null,"art_label":null,"zeitraum":"2029","faelligkeit":null,"betrag":"abc"},
          {"id":2,"art":"x","art_label":"X","zeitraum":null,"faelligkeit":"1","betrag":"1"},
          {"id":3,"art":"x","art_label":"X","zeitraum":null,"faelligkeit":"2030/01/01","betrag":"1"}]}
        """#
        let rows = try Faellig.decode(Data(json.utf8)).rows(limit: 3, now: day("2030-01-15"), in: berlin)
        #expect(rows[0].label == "– 2029")
        #expect(rows[0].date == "–")
        #expect(!rows[0].overdue)
        #expect(rows[0].betrag == "Betrag offen")
        #expect(rows[1].date == "–")
        #expect(!rows[1].overdue)
        #expect(rows[2].date == "–")
        #expect(!rows[2].overdue)
    }

    /// FW-1, FW-3: label, then the date, or „überfällig" before today.
    @Test func rowsWithOverdue() {
        let rows = faellig.rows(limit: 3, now: day("2030-01-15"), in: berlin)
        #expect(rows.count == 3)
        #expect(rows[0].label == "USt-VA 2029/11")
        #expect(rows[0].date == "überfällig")
        #expect(rows[0].overdue)
        #expect(rows[1].date == "10.02.")
        #expect(!rows[1].overdue)
        #expect(rows[1].betrag == "Betrag offen")
        #expect(rows[0].betrag == "410,00 €")
    }

    /// Due today is not overdue.
    @Test func dueTodayIsNotOverdue() {
        let rows = faellig.rows(limit: 1, now: day("2030-01-10", "23:59"), in: berlin)
        #expect(!rows[0].overdue)
        #expect(rows[0].date == "10.01.")
    }

    /// FW-4: an Erstattung in cyan with a real minus; a positive Betrag plain.
    @Test func erstattungTone() {
        let rows = faellig.rows(limit: 4, now: day("2030-01-15"), in: berlin)
        #expect(rows[2].betrag == "\u{2212}250,00 €")
        #expect(rows[2].tone == .erstattung)
        #expect(rows[3].tone == .plain)
        #expect(rows[3].betrag == "1.990,50 €")
        #expect(rows[1].tone == .plain)
    }

    @Test func dateWithYearWhenNotTheCurrentOne() {
        let rows = faellig.rows(limit: 4, now: day("2029-12-01"), in: berlin)
        #expect(rows[3].date == "10.03.2030")
    }

    /// FW-14: the made-up sample looks like a live answer: three rows, nothing overdue, a time, whatever today is.
    @Test func sampleLooksLikeTheWidget() {
        for now in [day("2030-01-15"), day("2031-12-31", "23:59")] {
            let sample = Faellig.sample(now: now, in: berlin)
            let rows = sample.rows(limit: 3, now: now, in: berlin)
            #expect(rows.count == 3)
            #expect(rows.allSatisfy { !$0.overdue && $0.date != "–" && $0.betrag != "Betrag offen" })
            #expect(sample.anzahl == 3 && sample.ohneBetrag == 0)
            #expect(sample.time(now: now, in: berlin) != nil)
        }
    }

    /// The sample's Zeitraum is the month before its Fälligkeit, also across a year change in either direction.
    @Test func sampleZeitraumFitsItsFaelligkeit() {
        func pairs(_ now: Date) -> [String] {
            Faellig.sample(now: now, in: berlin).naechste.map { "\($0.zeitraum!) · \($0.faelligkeit!)" }
        }
        #expect(pairs(day("2026-12-16")) == [
            "2026/11 · 2026-12-26", "2026/12 · 2027-01-25", "2027/01 · 2027-02-24"])
        #expect(pairs(day("2027-01-03")) == [
            "2026/12 · 2027-01-13", "2027/01 · 2027-02-12", "2027/02 · 2027-03-14"])
    }

    /// FW-2: "+1 weitere" beyond the rows shown.
    @Test func footer() {
        #expect(faellig.footer(shown: 3) == "+1 weitere · 1 ohne Betrag")
        #expect(faellig.footer(shown: 4) == "1 ohne Betrag")
    }

    /// FW-6: the time of generated_at, with the date when not today.
    @Test func time() {
        #expect(faellig.time(now: day("2030-01-15", "18:00"), in: berlin) == "17:04")
        #expect(faellig.time(now: day("2030-01-16", "00:01"), in: berlin) == "15.01. 17:04")
    }

    @Test func nextMidnight() {
        #expect(Faellig.nextMidnight(after: day("2030-01-15", "17:04"), in: berlin) == day("2030-01-16", "00:00"))
        // DST starts on 31 March 2030: that day has 23 hours.
        #expect(Faellig.nextMidnight(after: day("2030-03-31", "12:00"), in: berlin) == day("2030-04-01", "00:00"))
    }

    @Test func euroFormatting() {
        #expect(Faellig.euro(Decimal(string: "1000.5")) == "1.000,50 €")
        #expect(Faellig.euro(Decimal(string: "-0.4")) == "\u{2212}0,40 €")
        #expect(Faellig.euro(Decimal(string: "0")) == "0,00 €")
        #expect(Faellig.euro(Decimal(string: "1234567.005")) == "1.234.567,01 €")
        #expect(Faellig.euro(nil) == "Betrag offen")
        #expect(Faellig.euro(Decimal(string: "-0.005")) == "\u{2212}0,01 €")
        #expect(Faellig.euro(Decimal(string: "-0.004")) == "0,00 €")
    }
}

@Suite("Fällig-Widget: request and answer (FW-7, FW-12)")
struct FaelligAPITests {
    let api = FaelligAPI(base: URL(string: "https://steuern.grekko.de")!)
    let zugang = WidgetZugang(apiToken: "t0ken")

    func response(_ status: Int, host: String = "steuern.grekko.de", type: String = "application/json") -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://\(host)/api/v1/widget")!, statusCode: status, httpVersion: nil,
                        headerFields: ["Content-Type": type])!
    }

    @Test func requestCarriesTheThreeHeaders() throws {
        let request = try #require(api.request(zugang))
        #expect(request.url?.absoluteString == "https://steuern.grekko.de/api/v1/widget")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t0ken")
        // ADR 0002: the widget path bypasses Access, so no service token goes along.
        #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Id") == nil)
        #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Secret") == nil)
    }

    @Test func noRequestWithoutAZugang() {
        #expect(api.request(nil) == nil)
        #expect(api.request(WidgetZugang(apiToken: "")) == nil)
        #expect(api.request(WidgetZugang(apiToken: nil)) == nil)
    }

    @Test func classifiesAnswers() throws {
        let data = try widgetFixture()
        guard case .faellig = api.outcome(data: data, response: response(200)) else { Issue.record("200"); return }
        #expect(api.outcome(data: nil, response: response(401)) == .needsZugang)
        #expect(api.outcome(data: nil, response: response(403)) == .needsZugang)
        #expect(api.outcome(data: nil, response: response(429)) == .keepLast)
        #expect(api.outcome(data: nil, response: response(503)) == .keepLast)
        #expect(api.outcome(data: data, response: response(200, host: "grekko.cloudflareaccess.com")) == .keepLast)
        #expect(api.outcome(data: nil, response: nil) == .keepLast)
        #expect(api.outcome(data: data, response: response(200, host: "steuern.grekko.de:8443")) == .keepLast)
    }

    /// Item 3: the widget's session follows no redirect, so a 3xx from Steuern's own host is Access's login: the
    /// Bypass is gone.
    @Test func anyRedirectMeansAccessIsMissing() throws {
        for status in [301, 302, 303, 307, 308] {
            #expect(api.outcome(data: nil, response: response(status)) == .needsZugang, "\(status)")
        }
        #expect(api.outcome(data: nil, response: response(302, host: "grekko.cloudflareaccess.com")) == .keepLast)
    }

    /// Item 4: only `application/json` is Steuern's answer. The real fixture with another type must not decode.
    @Test func onlyJSONIsSteuernsAnswer() throws {
        let data = try widgetFixture()
        for type in ["text/html", "text/plain", "application/xml", "application/jsonp", "application/problem+json"] {
            #expect(api.outcome(data: data, response: response(200, type: type)) == .keepLast, "\(type)")
        }
        let bare = HTTPURLResponse(url: URL(string: "https://steuern.grekko.de/api/v1/widget")!, statusCode: 200,
                                   httpVersion: nil, headerFields: [:])!
        #expect(api.outcome(data: data, response: bare) == .keepLast)  // no Content-Type
        for type in ["application/json; charset=utf-8", "Application/JSON"] {  // Rails adds the charset
            guard case .faellig = api.outcome(data: data, response: response(200, type: type)) else {
                Issue.record(Comment(rawValue: type))
                continue
            }
        }
    }
}

@Suite("Widget-Zugang: what a paste writes (FW-9, FW-11)")
struct WidgetZugangTests {
    @Test func oneLineWritesTheToken() {
        #expect(WidgetZugang.paste("tok\n") == .token("tok"))
        #expect(WidgetZugang.paste("  tok \r\n") == .token("tok"))
    }

    @Test func anythingElseIsRefused() {
        #expect(WidgetZugang.paste("") == .invalid)
        #expect(WidgetZugang.paste(nil) == .invalid)
        #expect(WidgetZugang.paste("a\nb") == .invalid)
        #expect(WidgetZugang.paste("tok\nid.access\nsec") == .invalid)  // the old three-line paste
        #expect(WidgetZugang.paste("a\nb\nc\nd") == .invalid)
        #expect(WidgetZugang.paste("a\n\nb\nc") == .invalid)
    }
}

@Suite("Tabs: read from the page, and which links switch tabs (AB-3, AB-4, ADR 0003)")
struct SteuernTabTests {
    let base = URL(string: "https://steuern.grekko.de")!
    let tabs = [SteuernTab(path: "/", title: "Übersicht"), SteuernTab(path: "/jahre", title: "Jahre"),
                SteuernTab(path: "/finanzamt", title: "Finanzamt")]
    var uebersicht: SteuernTab { tabs[0] }
    var jahre: SteuernTab { tabs[1] }
    var finanzamt: SteuernTab { tabs[2] }

    @Test func tabRoots() {
        #expect(tabs.root(of: URL(string: "https://steuern.grekko.de/")!, base: base) == uebersicht)
        #expect(tabs.root(of: URL(string: "https://steuern.grekko.de")!, base: base) == uebersicht)
        #expect(tabs.root(of: URL(string: "https://steuern.grekko.de/jahre")!, base: base) == jahre)
        #expect(tabs.root(of: URL(string: "https://steuern.grekko.de/finanzamt?x=1")!, base: base) == finanzamt)
        #expect(tabs.root(of: URL(string: "https://steuern.grekko.de/finanzamt/new")!, base: base) == nil)
        #expect(tabs.root(of: URL(string: "https://example.com/jahre")!, base: base) == nil)
    }

    @Test func url() {
        #expect(jahre.url(base: base).absoluteString == "https://steuern.grekko.de/jahre")
        #expect(uebersicht.url(base: base).absoluteString == "https://steuern.grekko.de/")
    }

    /// A link to a tab's own page shows that tab at its root: from another tab, from a sheet or a pushed page of the
    /// same tab, and from the login page (AB-4). Only a reload of the root page on screen stays (pull to refresh).
    @Test func switching() {
        let finanzamtURL = URL(string: "https://steuern.grekko.de/finanzamt")!
        let root = URL(string: "https://steuern.grekko.de/")!
        #expect(tabs.switchTarget(for: finanzamtURL, from: uebersicht, shown: root, base: base) == finanzamt)
        #expect(tabs.switchTarget(for: finanzamtURL, from: finanzamt, shown: finanzamtURL, base: base) == nil)
        // the import sheet over Jahre, or a pushed page: nothing is the single page shown
        #expect(tabs.switchTarget(for: URL(string: "https://steuern.grekko.de/jahre")!, from: jahre, shown: nil, base: base) == jahre)
        // after Steuern's login, the redirect to the Übersicht replaces the login page
        #expect(tabs.switchTarget(for: root, from: uebersicht, shown: URL(string: "https://steuern.grekko.de/session/new")!, base: base) == uebersicht)
        #expect(tabs.switchTarget(for: URL(string: "https://steuern.grekko.de/jahre/2030/edit")!, from: uebersicht, shown: root, base: base) == nil)
    }

    @Test func signedInPage() {
        #expect(SteuernTab.isSignedInPage(URL(string: "https://steuern.grekko.de/jahre")!, base: base))
        #expect(!SteuernTab.isSignedInPage(URL(string: "https://steuern.grekko.de/session/new")!, base: base))
        #expect(!SteuernTab.isSignedInPage(URL(string: "https://grekko.cloudflareaccess.com/")!, base: base))
    }

    /// The page script's `nav.main > a` links, in the page's order: one tab per path, the web's text as the title.
    @Test func readFromThePage() {
        let message: [String: Any] = ["tabs": [
            ["title": " Übersicht\n", "href": "https://steuern.grekko.de/"],
            ["title": "Jahre", "href": "https://steuern.grekko.de/jahre?year=2030"],
            ["title": "Jahre doppelt", "href": "https://steuern.grekko.de/jahre"],
            ["title": "Finanzamt", "href": "https://steuern.grekko.de/finanzamt"],
            ["title": "Belege", "href": "https://steuern.grekko.de/belege"],
            ["title": "", "href": "https://steuern.grekko.de/leer"],
            ["title": "Elster", "href": "https://www.elster.de/"],
            ["title": "Kaputt", "href": 7],
        ]]
        #expect(SteuernTab.list(message: message, base: base) == tabs + [SteuernTab(path: "/belege", title: "Belege")])
    }

    /// A page without Steuern's nav (the login page, an error page) changes nothing.
    @Test func pageWithoutNav() {
        #expect(SteuernTab.list(message: ["tabs": []], base: base) == nil)
        #expect(SteuernTab.list(message: ["tabs": [["title": "Elster", "href": "https://www.elster.de/"]]], base: base) == nil)
        #expect(SteuernTab.list(message: "nonsense", base: base) == nil)
    }

    /// The last list read is stored, so the tab bar is complete before the first page; else the app's initial one.
    @Test func stored() throws {
        let defaults = try #require(UserDefaults(suiteName: "SteuernTabTests"))
        defaults.removePersistentDomain(forName: "SteuernTabTests")
        let initial = Array(tabs.prefix(1))
        #expect(SteuernTab.stored(in: defaults, initial: initial) == initial)
        SteuernTab.store(tabs, in: defaults)
        #expect(SteuernTab.stored(in: defaults, initial: initial) == tabs)
        defaults.removePersistentDomain(forName: "SteuernTabTests")
    }
}

@Suite("Tabs: preloading one at a time, and the selection kept (AB-3, ADR 0003)")
struct TabPreloaderTests {
    let tabs = [SteuernTab(path: "/", title: "Übersicht"), SteuernTab(path: "/jahre", title: "Jahre"),
                SteuernTab(path: "/finanzamt", title: "Finanzamt")]

    @Test func nothingBeforeASignedInRender() {
        var preloader = TabPreloader()
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == nil)
        preloader.failed(path: "/")
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == nil)
        #expect(!preloader.signedIn)
    }

    @Test func oneAtATimeSkippingLoadedTabs() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.signedIn)
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == "/jahre")
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == nil)  // Jahre still loading
        preloader.rendered(path: "/jahre", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == "/finanzamt")
        preloader.rendered(path: "/finanzamt", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre", "/finanzamt"]) == nil)
    }

    /// A tab tapped early has a page already: it is skipped.
    @Test func tappedTabIsSkipped() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == "/finanzamt")
    }

    /// One broken page doesn't stall the rest.
    @Test func failedPreloadMovesOn() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == "/jahre")
        preloader.failed(path: "/jahre")
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == "/finanzamt")
    }

    /// Steuern's login page in the preloading tab: the next tab would meet it too, so nothing starts until a page
    /// renders signed in again.
    @Test func loginPageHolds() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == "/jahre")
        preloader.rendered(path: "/jahre", signedIn: false)
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == nil)
        preloader.failed(path: "/")
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == nil)
        #expect(preloader.signedIn)  // the app was signed in once: a held Widget-Zugang tap isn't held again
        preloader.rendered(path: "/jahre", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/", "/jahre"]) == "/finanzamt")
    }

    /// A tab renamed while it preloads is the same tab: still in flight (b71ab11).
    @Test func renamedTabStaysInFlight() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == "/jahre")
        let renamed = [tabs[0], SteuernTab(path: "/jahre", title: "Steuerjahre"), tabs[2]]
        #expect(preloader.next(tabs: renamed, loaded: ["/", "/jahre"]) == nil)
    }

    /// The preloading tab left the navigation: the next one starts.
    @Test func droppedInFlightTabMovesOn() {
        var preloader = TabPreloader()
        preloader.rendered(path: "/", signedIn: true)
        #expect(preloader.next(tabs: tabs, loaded: ["/"]) == "/jahre")
        #expect(preloader.next(tabs: [tabs[0], tabs[2]], loaded: ["/"]) == "/finanzamt")
    }

    /// A rebuilt tab bar keeps the selected tab while its path stays, else selects the first.
    @Test func selectionKept() {
        #expect(tabs.selection(keeping: "/jahre") == tabs[1])
        #expect(tabs.selection(keeping: "/belege") == tabs[0])
        #expect(tabs.selection(keeping: nil) == tabs[0])
        #expect([SteuernTab]().selection(keeping: "/") == nil)
    }
}

@Suite("Link policy and the Access cookie (AB-1, AB-2, AB-10)")
struct LinkPolicyTests {
    let base = URL(string: "https://steuern.grekko.de")!

    @Test func destinations() {
        #expect(LinkPolicy.destination(of: URL(string: "https://steuern.grekko.de/jahre")!, base: base) == .app)
        #expect(LinkPolicy.destination(of: URL(string: "https://grekko.cloudflareaccess.com/cdn-cgi/access/login")!, base: base) == .accessLogin)
        #expect(LinkPolicy.destination(of: URL(string: "https://steuern.grekko.de/cdn-cgi/access/authorized")!, base: base) == .accessLogin)
        #expect(LinkPolicy.destination(of: URL(string: "https://depot.grekko.de/cdn-cgi/access/authorized")!, base: base) == .accessLogin)
        #expect(LinkPolicy.destination(of: URL(string: "https://www.elster.de/")!, base: base) == .external)
        #expect(LinkPolicy.destination(of: URL(string: "mailto:a@b.de")!, base: base) == .external)
        #expect(LinkPolicy.destination(of: URL(string: "https://depot.grekko.de/jahre")!, base: base) == .external)
        #expect(LinkPolicy.destination(of: URL(string: "http://steuern.grekko.de/jahre")!, base: base) == .external)
        #expect(LinkPolicy.destination(of: URL(string: "http://depot.grekko.de/cdn-cgi/access/authorized")!, base: base) == .external)
    }

    @Test func jwtExpiry() {
        // {"exp": 1900000000}
        let token = "eyJhbGciOiJSUzI1NiJ9.eyJleHAiOjE5MDAwMDAwMDB9.c2ln"
        #expect(LinkPolicy.jwtExpiry(token) == Date(timeIntervalSince1970: 1_900_000_000))
        #expect(LinkPolicy.jwtExpiry("nope") == nil)
    }
}
