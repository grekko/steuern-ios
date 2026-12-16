import Foundation

/// The answer of `GET /api/v1/widget` (contract section 4): what the Übersicht shows, as the Fällig-Widget's text
/// (spec FW-1 to FW-6). Amounts are exact decimal strings, `null` when unknown; dates ISO 8601.
public struct Faellig: Codable, Equatable, Sendable {
    public let generatedAt: Date?
    /// „Fällig bis": the Übersicht's window end, a plain date.
    public let bis: String
    public let summe: String?
    public let anzahl: Int
    public let ohneBetrag: Int
    public let naechste: [Buchung]

    public struct Buchung: Codable, Equatable, Sendable {
        public let id: Int
        public let art: String?
        public let artLabel: String?
        public let zeitraum: String?
        public let faelligkeit: String?
        public let betrag: String?
    }

    public static func decode(_ data: Data) throws -> Faellig {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Faellig.self, from: data)
    }

    /// A made-up answer for the placeholder and the widget gallery (FW-14), never the cache: a locked iPhone shows the
    /// placeholder (`default-data-protection`), so it holds no real figure. Dates run from `now`, so nothing is overdue.
    public static func sample(now: Date, in zone: TimeZone = .current) -> Faellig {
        let cal = calendar(zone)
        /// A row due `offset` days from `now`; its Zeitraum is the month before, as „YYYY/MM".
        func buchung(_ id: Int, _ offset: Int, _ betrag: String) -> Buchung {
            let due = cal.date(byAdding: .day, value: offset, to: now)!
            let c = cal.dateComponents([.year, .month], from: cal.date(byAdding: .month, value: -1, to: due)!)
            return Buchung(
                id: id, art: "ust_va", artLabel: "USt-VA", zeitraum: String(format: "%04d/%02d", c.year!, c.month!),
                faelligkeit: dayString(due, in: zone), betrag: betrag)
        }
        return Faellig(
            generatedAt: now, bis: dayString(cal.date(byAdding: .day, value: 90, to: now)!, in: zone),
            summe: "1234.5", anzahl: 3, ohneBetrag: 0,
            naechste: [buchung(1, 10, "500.0"), buchung(2, 40, "300.0"), buchung(3, 70, "434.5")])
    }

    /// How a Betrag is coloured (FW-4): an Erstattung cyan with its „−", everything else plain. Never green or red.
    public enum Tone: Sendable { case plain, erstattung }

    public struct Row: Equatable, Sendable {
        public let id: Int
        /// „USt-VA 2029/11", as the Finanzamt list shows it.
        public let label: String
        /// „10.03.", „10.03.2031", or „überfällig".
        public let date: String
        public let overdue: Bool
        /// „1.234,56 €", „−250,00 €", or „Betrag offen".
        public let betrag: String
        public let tone: Tone
    }

    /// „15.04." (with the year when not `now`'s).
    public func faelligBis(now: Date, in zone: TimeZone = .current) -> String {
        Self.date(bis, now: now, in: zone) ?? bis
    }

    public var summeText: String { Self.euro(summe.decimal) }

    /// „4 offen · 1 ohne Betrag"; the second part only when there is one.
    public var counts: String {
        let offen = "\(anzahl) offen"
        return ohneBetrag > 0 ? "\(offen) · \(ohneBetrag) ohne Betrag" : offen
    }

    /// The medium widget's footer text (FW-2): „+1 weitere · 1 ohne Betrag", each part only when there is one.
    public func footer(shown: Int) -> String {
        [anzahl > shown ? "+\(anzahl - shown) weitere" : nil, ohneBetrag > 0 ? "\(ohneBetrag) ohne Betrag" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// The first `limit` Buchungen in Steuern's order (by Fälligkeit, overdue first).
    public func rows(limit: Int, now: Date, in zone: TimeZone = .current) -> [Row] {
        let today = Self.dayString(now, in: zone)
        return naechste.prefix(limit).map { buchung in
            // Only a real „yyyy-MM-dd" counts: a malformed Fälligkeit is never „überfällig" and shows „–".
            let iso = buchung.faelligkeit.flatMap { $0.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil ? $0 : nil }
            let overdue = iso.map { $0 < today } ?? false
            let betrag = buchung.betrag.decimal
            return Row(
                id: buchung.id,
                label: [buchung.artLabel ?? "–", buchung.zeitraum].compactMap { $0 }.joined(separator: " "),
                date: overdue ? "überfällig" : iso.flatMap { Self.date($0, now: now, in: zone) } ?? "–",
                overdue: overdue,
                betrag: Self.euro(betrag),
                tone: (betrag ?? 0) < 0 ? .erstattung : .plain)
        }
    }

    /// When Steuern answered: „17:04" when that is `now`'s day in `zone`, else „14.01. 17:04" (FW-6).
    public func time(now: Date, in zone: TimeZone = .current) -> String? {
        guard let generatedAt else { return nil }
        let formatter = Self.formatter(zone)
        formatter.dateFormat = Self.calendar(zone).isDate(generatedAt, inSameDayAs: now) ? "HH:mm" : "dd.MM. HH:mm"
        return formatter.string(from: generatedAt)
    }

    /// The next local midnight after `date`, when „überfällig" and the footer's date roll over. Calendar days: a DST
    /// day has 23 or 25 hours.
    public static func nextMidnight(after date: Date, in zone: TimeZone = .current) -> Date {
        let calendar = calendar(zone)
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
    }

    /// As Steuern's `euro` helper, with cents and German separators, a real minus, „Betrag offen" for none.
    public static func euro(_ value: Decimal?) -> String {
        guard let value else { return "Betrag offen" }
        var exact = value, rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 2, .plain)  // half away from zero
        let number = rounded.magnitude.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "de_DE")))
        return "\(rounded < 0 ? "\u{2212}" : "")\(number) €"
    }

    /// „2030-03-10" as „10.03.", or „10.03.2031" in another year than `now`'s.
    static func date(_ iso: String, now: Date, in zone: TimeZone) -> String? {
        let parts = iso.split(separator: "-")
        guard parts.count == 3 else { return nil }
        let year = Self.calendar(zone).component(.year, from: now)
        return "\(parts[2]).\(parts[1]).\(String(parts[0]) == String(year) ? "" : String(parts[0]))"
    }

    static func dayString(_ date: Date, in zone: TimeZone) -> String {
        let formatter = formatter(zone)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    private static func formatter(_ zone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = zone
        return formatter
    }
}

extension Optional<String> {
    /// Steuern's exact decimal string („1000.5", „-250.0"); nil when null, empty or not a number.
    var decimal: Decimal? {
        guard let self, !self.isEmpty else { return nil }
        return Decimal(string: self, locale: Locale(identifier: "en_US_POSIX"))
    }
}
