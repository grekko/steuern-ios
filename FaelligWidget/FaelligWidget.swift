import os
import SteuernKit
import SwiftUI
import WidgetKit

/// The Fällig-Widget (spec widget.md): what the Übersicht shows, small and medium, on a black background.
@main
struct FaelligWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Faellig", provider: FaelligProvider()) { entry in
            FaelligView(entry: entry)
                .containerBackground(Color.black, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName(String(localized: "widget.name", defaultValue: "Fällig"))
        .description(String(localized: "widget.beschreibung", defaultValue: "Was beim Finanzamt als Nächstes fällig ist."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FaelligEntry: TimelineEntry {
    enum State {
        case faellig(Faellig, stale: Bool)
        case needsZugang
        case unreachable
    }

    let date: Date
    let state: State
}

struct FaelligProvider: TimelineProvider {
    static let cacheKey = "lastFaellig"

    static var sampleEntry: FaelligEntry {
        FaelligEntry(date: .now, state: .faellig(Faellig.sample(now: .now), stale: false))
    }

    var api: FaelligAPI {
        #if DEBUG
        // Debug-only: the stub server's URL from the build setting STEUERN_BASE_URL. The log line is the Release
        // gate's sentinel for this hook (bin/release-gate-list.txt).
        if let text = Bundle.main.object(forInfoDictionaryKey: "SteuernBaseURL") as? String, let url = URL(string: text) {
            Logger(subsystem: "de.grekko.steuern-ios", category: "widget").notice("FaelligWidget Debug base URL override")
            return FaelligAPI(base: url)
        }
        #endif
        return FaelligAPI(base: URL(string: "https://steuern.grekko.de")!)
    }

    /// The placeholder is what a locked iPhone shows (the widget's `default-data-protection` entitlement), and the
    /// gallery draws the same sample: a made-up answer that looks like the widget, never the cache, never an error
    /// (spec FW-14).
    func placeholder(in context: Context) -> FaelligEntry { Self.sampleEntry }

    func getSnapshot(in context: Context, completion: @escaping (FaelligEntry) -> Void) {
        if context.isPreview {
            completion(Self.sampleEntry)
            return
        }
        // WidgetKit's handler isn't marked Sendable, but may be called from any thread.
        nonisolated(unsafe) let completion = completion
        Task { completion(await entry()) }
    }

    /// One request; the next asked for after 30 minutes, plus an entry at the next local midnight, so „überfällig" and
    /// dates roll over without a request (spec widget.md, decision 7).
    func getTimeline(in context: Context, completion: @escaping (Timeline<FaelligEntry>) -> Void) {
        nonisolated(unsafe) let completion = completion  // as in getSnapshot
        Task {
            let now = Date.now
            let first = await entry(now)
            let midnight = FaelligEntry(date: Faellig.nextMidnight(after: now), state: first.state)
            completion(Timeline(entries: [first, midnight], policy: .after(now.addingTimeInterval(30 * 60))))
        }
    }

    private func entry(_ now: Date = .now) async -> FaelligEntry {
        guard let request = api.request(WidgetZugangStore.read()) else {
            return FaelligEntry(date: now, state: .needsZugang)  // FW-7: no request without a Zugang
        }
        let answer = try? await URLSession.shared.data(for: request, delegate: NoRedirects())  // FW-7: a 3xx is not followed
        switch api.outcome(data: answer?.0, response: answer?.1) {
        case .faellig(let faellig):
            UserDefaults.standard.set(answer?.0, forKey: Self.cacheKey)  // Steuern's own JSON, decoded again by last()
            return FaelligEntry(date: now, state: .faellig(faellig, stale: false))
        case .needsZugang:
            return FaelligEntry(date: now, state: .needsZugang)
        case .keepLast:
            guard let last = Self.last() else { return FaelligEntry(date: now, state: .unreachable) }
            return FaelligEntry(date: now, state: .faellig(last, stale: true))  // FW-12
        }
    }

    static func last() -> Faellig? {
        UserDefaults.standard.data(forKey: cacheKey).flatMap { try? Faellig.decode($0) }
    }
}

// MARK: Views

/// Colours of AGENTS.md "Colour": never green or red, never colour alone.
private enum Palette {
    static let muted = Color(white: 0.68)
    static let overdue = Color.orange  // with „überfällig"
    static let erstattung = Color.cyan  // with its „−"
    static let stale = Color.yellow  // with „nicht aktualisiert"
}

struct FaelligView: View {
    let entry: FaelligEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch entry.state {
            case let .faellig(faellig, stale):
                if family == .systemSmall {
                    SmallView(faellig: faellig, stale: stale, now: entry.date)
                } else {
                    MediumView(faellig: faellig, stale: stale, now: entry.date)
                }
            case .needsZugang:
                Message(title: String(localized: "widget.zugang_fehlt", defaultValue: "Widget-Zugang fehlt"),
                        detail: String(localized: "widget.zugang_einrichten", defaultValue: "In der App einrichten"))
            case .unreachable:
                Message(title: String(localized: "widget.nicht_erreichbar", defaultValue: "Steuern nicht erreichbar"), detail: nil)
            }
        }
        .foregroundStyle(.white)
        .widgetURL(URL(string: {
            if case .needsZugang = entry.state { return "steuern-app://widget-zugang" }
            return "steuern-app://uebersicht"
        }())!)
    }
}

private struct Message: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 14, weight: .semibold))
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// FW-6, FW-12: the time, yellow with „nicht aktualisiert" when stale.
private struct Footer: View {
    let faellig: Faellig
    let stale: Bool
    let now: Date

    var body: some View {
        let time = faellig.time(now: now) ?? ""
        Text(stale ? String(format: String(localized: "widget.nicht_aktualisiert", defaultValue: "%@ · nicht aktualisiert"), time) : time)
            .font(.system(size: 10).monospacedDigit())
            .foregroundStyle(stale ? Palette.stale : Palette.muted)
            .lineLimit(1)
    }
}

private func faelligBis(_ faellig: Faellig, now: Date) -> String {
    String(format: String(localized: "widget.faellig_bis", defaultValue: "Fällig bis %@"), faellig.faelligBis(now: now))
}

private func nichtsFaellig(_ faellig: Faellig, now: Date) -> String {
    String(format: String(localized: "widget.nichts_faellig", defaultValue: "Nichts fällig bis %@"), faellig.faelligBis(now: now))
}

/// FW-1: „Fällig bis", the total, the counts, the first Buchung; FW-5 when nothing is due.
private struct SmallView: View {
    let faellig: Faellig
    let stale: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if faellig.anzahl == 0 {
                Text(nichtsFaellig(faellig, now: now)).font(.system(size: 13, weight: .semibold))
            } else {
                Text(faelligBis(faellig, now: now)).font(.system(size: 11)).foregroundStyle(Palette.muted)
                Text(faellig.summeText)
                    .font(.system(size: 20, weight: .semibold).monospacedDigit())
                    .minimumScaleFactor(0.7).lineLimit(1)
                    .privacySensitive()
                Text(faellig.counts).font(.system(size: 11)).lineLimit(1)
                // The label may be cut, the date or „überfällig" never: it is the second signal next to the orange.
                if let first = faellig.rows(limit: 1, now: now).first {
                    Text(first.label).font(.system(size: 11)).lineLimit(1).truncationMode(.tail)
                    Text(first.date)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(first.overdue ? Palette.overdue : .white)
                        .lineLimit(1).fixedSize()
                }
            }
            Spacer(minLength: 0)
            Footer(faellig: faellig, stale: stale, now: now)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// FW-2: the header, up to three rows, the footer; FW-3, FW-4 in the rows; FW-5 when nothing is due.
private struct MediumView: View {
    let faellig: Faellig
    let stale: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if faellig.anzahl == 0 {
                Text(nichtsFaellig(faellig, now: now)).font(.system(size: 15, weight: .semibold))
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(faelligBis(faellig, now: now)).font(.system(size: 13)).foregroundStyle(Palette.muted)
                    Spacer()
                    Text(faellig.summeText)
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .privacySensitive()
                }
                ForEach(faellig.rows(limit: 3, now: now), id: \.id) { row in
                    HStack(spacing: 6) {
                        Text(row.label).font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 4)
                        // Fixed widths keep the date column in place whatever the Betrag's width; a wide Betrag shrinks.
                        Text(row.date)
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(row.overdue ? Palette.overdue : Palette.muted)
                            .lineLimit(1).fixedSize()
                            .frame(width: 66, alignment: .trailing)
                        Text(row.betrag)
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(row.tone == .erstattung ? Palette.erstattung : .white)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: 90, alignment: .trailing)
                            .privacySensitive()
                    }
                }
            }
            Spacer(minLength: 0)
            HStack {
                Text(faellig.footer(shown: 3))
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                Spacer()
                Footer(faellig: faellig, stale: stale, now: now)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
