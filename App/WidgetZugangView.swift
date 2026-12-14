import SteuernKit
import SwiftUI
import UIKit
import WidgetKit

/// The Widget-Zugang sheet (spec FW-8 to FW-11): a paste of one or three lines from the Mac's clipboard goes into the
/// shared Keychain. Shows whether a Zugang is stored, never a value.
struct WidgetZugangView: View {
    let done: () -> Void
    @State private var stored = WidgetZugangStore.read().isComplete
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(String(localized: "widgetzugang.hint",
                                defaultValue: "Kopiere auf dem Mac den Widget-Token, beim ersten Mal mit Client ID und Client Secret, und setze ihn hier ein."))
                    Label(stored
                          ? String(localized: "widgetzugang.stand.da", defaultValue: "Zugang ist gespeichert.")
                          : String(localized: "widgetzugang.stand.fehlt", defaultValue: "Noch kein Zugang gespeichert."),
                          systemImage: stored ? "checkmark.circle" : "xmark.circle")
                        .accessibilityIdentifier("widgetzugang.stand")
                }
                Section {
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in save(strings.first) }
                    }
                    if let message {
                        Text(message).accessibilityIdentifier("widgetzugang.message")
                    }
                }
            }
            .navigationTitle(String(localized: "widgetzugang.title", defaultValue: "Widget-Zugang"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "widgetzugang.fertig", defaultValue: "Fertig"), action: done)
                }
            }
        }
    }

    /// FW-9, FW-10: write, empty the clipboard, reload the widget. FW-11: anything else writes nothing and keeps the
    /// clipboard.
    private func save(_ text: String?) {
        switch WidgetZugangStore.write(WidgetZugang.paste(text)) {
        case .invalid:
            message = String(localized: "widgetzugang.ungueltig", defaultValue: "Erwartet: eine Zeile oder drei Zeilen. Nichts gespeichert.")
            return
        case .keychainFailed:
            // The paste was right; the Keychain refused it. Keep the clipboard for another try.
            message = String(localized: "widgetzugang.keychain", defaultValue: "Nicht gespeichert, der Schlüsselbund hat abgelehnt. Bitte noch einmal einsetzen.")
            return
        case .saved:
            break
        }
        UIPasteboard.general.items = []
        WidgetCenter.shared.reloadAllTimelines()
        stored = WidgetZugangStore.read().isComplete
        message = String(localized: "widgetzugang.gespeichert", defaultValue: "Gespeichert.")
    }
}
