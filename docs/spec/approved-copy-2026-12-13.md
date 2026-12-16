# Approved copy, 2026-12-13

Part of `docs/spec/README.md`. Approved with the Specification on 2026-12-13. German, in the app's String Catalog. Strings the web UI already uses (Übersicht, Jahre, Finanzamt, Betrag offen) keep the web's wording.

| Where | Key | Text |
|---|---|---|
| Tab | `tab.uebersicht` | Übersicht |
| Tab | `tab.jahre` | Jahre |
| Tab | `tab.finanzamt` | Finanzamt |
| Offline screen | `error.offline.title` | Keine Verbindung |
| Offline screen | `error.offline.body` | Steuern ist gerade nicht erreichbar. |
| Offline screen | `error.retry` | Erneut versuchen |
| Übersicht bar button (VoiceOver) | `widgetzugang.button` | Widget-Zugang |
| Widget-Zugang sheet | `widgetzugang.title` | Widget-Zugang |
| Widget-Zugang sheet | `widgetzugang.hint` | Kopiere auf dem Mac den Widget-Token und setze ihn hier ein. |
| Widget-Zugang sheet | `widgetzugang.stand.da` | Zugang ist gespeichert. |
| Widget-Zugang sheet | `widgetzugang.stand.fehlt` | Noch kein Zugang gespeichert. |
| Widget-Zugang sheet | `widgetzugang.gespeichert` | Gespeichert. |
| Widget-Zugang sheet | `widgetzugang.ungueltig` | Erwartet: eine Zeile, der Widget-Token. Nichts gespeichert. |
| Widget-Zugang sheet | `widgetzugang.fertig` | Fertig |
| Widget gallery | `widget.name` | Fällig |
| Widget gallery | `widget.beschreibung` | Was beim Finanzamt als Nächstes fällig ist. |
| Widget | `widget.faellig_bis` | Fällig bis %@ |
| Widget | `widget.offen` | %d offen |
| Widget | `widget.ohne_betrag` | %d ohne Betrag |
| Widget | `widget.weitere` | +%d weitere |
| Widget | `widget.betrag_offen` | Betrag offen |
| Widget | `widget.ueberfaellig` | überfällig |
| Widget | `widget.nichts_faellig` | Nichts fällig bis %@ |
| Widget | `widget.nicht_aktualisiert` | %@ · nicht aktualisiert |
| Widget | `widget.zugang_fehlt` | Widget-Zugang fehlt |
| Widget | `widget.zugang_einrichten` | In der App einrichten |
| Widget | `widget.nicht_erreichbar` | Steuern nicht erreichbar |

`widgetzugang.hint` and `widgetzugang.ungueltig` were changed by ADR 0002 (the Widget-Zugang is one line, the token, without Client ID or Client Secret). The Main Operator approved their new texts, as shown above, on 2026-12-13.

Approved later, on 2026-12-14:

| Where | Key | Text |
|---|---|---|
| Widget-Zugang sheet, when the paste was right but the Keychain refused to save it; nothing is saved and the clipboard stays | `widgetzugang.keychain` | Nicht gespeichert, der Schlüsselbund hat abgelehnt. Bitte noch einmal einsetzen. |
