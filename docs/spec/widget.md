# Journey: The Fällig-Widget and its Widget-Zugang

Persona: the Main Operator. Screens: the iOS Home Screen with the Fällig-Widget (small or medium) and the app's native Widget-Zugang sheet.

## Data

The widget sends `GET https://steuern.grekko.de/api/v1/widget` with one header, `Authorization: Bearer <widget token>`. Cloudflare Access bypasses this one path, so no service token goes along (ADR 0002, the Main Operator's decision of 2026-12-14).

The answer and its rules are in `README.md`, "Contract with Steuern", section 4. Fixture: `payloads/widget.json`, made up, used by the Kit tests and `bin/stub-server`.

## Decisions

1. **The token in the shared Keychain:** the Blueprint's design (`rails-companion-ios/reference/native-api.md`, "Where the tokens live").
   - Keychain access group `$(AppIdentifierPrefix)de.grekko.steuern-ios.shared` in the app and the extension.
   - Service `de.grekko.steuern-ios.widget`, account `api-token`.
   - Stored `AfterFirstUnlockThisDeviceOnly`.
   - The app writes it; the extension only reads it. No App Group, no widget configuration parameter, nothing in the binary.
   - At every launch the app deletes the accounts `cf-access-client-id` and `cf-access-client-secret`, which builds before ADR 0002 wrote, so no service token stays on the iPhone.
2. **One widget kind, two sizes**, small and medium. iPhone only.
3. **Text as the web's:**
   - Amounts as Steuern's `euro` helper shows them, with cents: „1.234,56 €", „−250,00 €", „Betrag offen" when there is no Betrag.
   - Dates as „10.03.", with the year only when it isn't the current one („10.03.2031").
   - „USt-VA 2029/12": Art label and Zeitraum, as the Finanzamt list shows them.
   - Tabular digits; no figure below 10 pt.
4. **Colours** (AGENTS.md, Colour): a black background with light text in every Home Screen mode, as depot-ios's Positionen-Widget has.
   - An overdue Buchung is orange and says „überfällig".
   - An Erstattung (negative Betrag) is cyan with its „−".
   - A stale answer's footer is yellow and says „nicht aktualisiert".
   - Colour is never the only signal.
5. **Amounts are `.privacySensitive()`:** iOS hides them on a locked iPhone (StandBy). Labels and dates stay visible.
6. **The last good answer** is kept in the extension's own defaults, so an offline refresh still shows the Buchungen.
7. **Refresh:**
   - one request per timeline, the next one asked for after 30 minutes (iOS decides the real interval);
   - a second entry at the next local midnight, so „überfällig" and dates roll over without a request;
   - the app reloads the timelines when it goes to the background (`browse.md`, AB-16).
8. **A tap opens the app on the Übersicht tab** (`widgetURL` `steuern-app://uebersicht`). In the „Widget-Zugang fehlt" state, a tap opens the Widget-Zugang sheet instead (`steuern-app://widget-zugang`).

## Acceptance criteria

- **FW-1** Given the Widget-Zugang is right and an answer arrives, then the small widget shows five lines, in this order:
  1. `widget.faellig_bis` with `bis` („Fällig bis 15.04."), 11 pt, muted;
  2. `summe`, 20 pt semibold, shrinking to 70 % at most;
  3. „4 offen · 1 ohne Betrag" (`widget.offen`, plus `widget.ohne_betrag` only when `ohne_betrag` > 0), 11 pt;
  4. the first Buchung's label, „USt-VA 2029/11", 11 pt, cut with „…" when too long;
  5. its Fälligkeit („10.01.") or „überfällig", 11 pt, never cut.

  A footer shows the time of `generated_at` (FW-6).
- **FW-2** Given the same answer, then the medium widget shows:
  - a header: `widget.faellig_bis` on the left and `summe` on the right, 15 pt semibold;
  - up to three rows, one per Buchung: „USt-VA 2029/11" on the left; the Fälligkeit and the Betrag (or „Betrag offen") on the right, in right-aligned columns;
  - a footer: `widget.weitere` when `anzahl` > 3, and `widget.ohne_betrag` when > 0, on the left; the time (FW-6) on the right.
- **FW-3** Given a Buchung whose Fälligkeit is before today (device time zone), then its date shows „überfällig" in orange instead of the date, in both sizes. On the small widget its own line reads „überfällig".
- **FW-4** Given a Buchung with a negative Betrag (an Erstattung), then its Betrag is cyan with the „−" sign. A positive Betrag is in the plain text colour. Neither is ever green or red.
- **FW-5** Given an answer with `anzahl` 0, then both sizes show `widget.nichts_faellig` with `bis` („Nichts fällig bis 15.04.") and the time.
- **FW-6** Given an answer, then the footer's time is `generated_at` in the device's time zone: „17:04" when that is today, else „14.01. 17:04".
- **FW-7** Given no Widget-Zugang in the Keychain, or an answer of 401 or 403 (a wrong widget token), then the widget shows `widget.zugang_fehlt` and `widget.zugang_einrichten`, and no Buchungen.
  - Without a Zugang it sends no request.
  - A missing Access Bypass does not show this state. The widget sends no CF headers, so Access may answer with a 302 to its login host. `URLSession` follows it, and `FaelligAPI.outcome` returns `.keepLast` because the host differs. The widget then shows „nicht aktualisiert" (or "unreachable" with nothing cached). The Handoff's `curl` check catches a missing Bypass.
  - A tap opens the Widget-Zugang sheet (decision 8).
- **FW-8** Given the Widget-Zugang sheet (`browse.md`, AB-15), then it shows:
  - `widgetzugang.hint`;
  - `widgetzugang.stand.da` or `widgetzugang.stand.fehlt`, never a value;
  - a SwiftUI `PasteButton`;
  - `widgetzugang.fertig`, which closes the sheet.
- **FW-9** Given the clipboard holds one non-empty line (trimmed), the widget token, when they tap the `PasteButton`, then the app writes the Keychain item `api-token`.
  - The item is updated, or else added.
  - The app then empties `UIPasteboard.general`, reloads the widget's timelines and shows `widgetzugang.gespeichert`.
  - When the Keychain refuses, nothing is saved, the clipboard stays, and `widgetzugang.keychain` shows.
- **FW-10** Dropped on 2026-12-14 with ADR 0002: there is no service token left to keep while the token rotates.
- **FW-11** Given the clipboard holds anything else (two or more lines, nothing), when they paste, then nothing is written, the clipboard stays as it is, and `widgetzugang.ungueltig` shows.
- **FW-12** Given Steuern can't be reached, then the widget keeps the last good answer and its footer reads `widget.nicht_aktualisiert` with the time (FW-6), in yellow. This covers being offline, 429, 5xx, and an answer that is not Steuern's JSON from `steuern.grekko.de` (an HTML page, a redirect to another host).
  - Without any earlier answer, it shows `widget.nicht_erreichbar`.
- **FW-13** Given a locked iPhone showing the widget (StandBy), then the amounts are redacted, and labels and dates stay.

## Kit tests

`Packages/SteuernKit/Tests/SteuernKitTests/`:
- FW-1 to FW-7 and FW-12: formatting, overdue, tones, the time, request building, and answer classification against `payloads/widget.json` and single Buchungen;
- FW-9 and FW-11: parsing the pasted line into a Widget-Zugang, or refusing it.

## Setting the Widget-Zugang (the Main Operator, once per iPhone)

The values never pass through a chat, a transcript or the repo; a Session never reads them. This is `rails-companion-ios/reference/native-api.md`, "Putting the tokens on the iPhone", for steuern.

1. Steuern has `widget_api.token` in its credentials, and the Mac has the Keychain item `steuern-widget-api-token` (from the Handoff's Setup). Access bypasses `steuern.grekko.de/api/v1/widget` (the Handoff's Work).
2. On the Mac, in Terminal.app, copy the token:

   ```bash
   security find-generic-password -s steuern-widget-api-token -w | pbcopy
   ```
3. On the iPhone: Steuern-App › Übersicht › 🔑 › Einsetzen. Universal Clipboard carries the copy over.
4. Back on the Mac: `pbcopy </dev/null`.

Rotating the token is the same three steps.
