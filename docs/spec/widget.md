# Journey: The Fällig-Widget and its Widget-Zugang

Persona: the Main Operator. Screens: the iOS Home Screen with the Fällig-Widget (small or medium) and the app's native Widget-Zugang sheet.

## Data

The widget sends `GET https://steuern.grekko.de/api/v1/widget` with one header, `Authorization: Bearer <widget token>`. No service token goes along (ADR 0002, the Main Operator's decision of 2026-12-14; Cloudflare Access itself is gone since Steuern ADR 0006).

The widget's `URLSession` follows no redirect (`Shared/NoRedirects.swift`), and only an `application/json` answer counts as Steuern's.

The answer and its rules are in `README.md`, "Contract with Steuern", section 4. Fixture: `payloads/widget.json`, made up, used by the Kit tests and `bin/stub-server`.

## Decisions

1. **The token in the shared Keychain:** the Blueprint's design (`rails-companion-ios/reference/native-api.md`, "The widget pattern").
   - Keychain access group `$(AppIdentifierPrefix)de.grekko.steuern-ios.shared` in the app and the extension. Both read its name from the Info.plist key `KeychainAccessGroup`, so no team ID stands in the code.
   - Service `de.grekko.steuern-ios.widget`, account `api-token`.
   - Stored `AfterFirstUnlockThisDeviceOnly`.
   - The app writes it; the extension only reads it. No App Group, no widget configuration parameter, nothing in the binary.
   - At every launch the app deletes the accounts `cf-access-client-id` and `cf-access-client-secret`, which builds before ADR 0002 wrote, so no service token stays on the iPhone.
2. **One widget kind, two sizes**, small and medium. iPhone and iPad (ADR 0004).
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
5. **A locked iPhone shows the placeholder, not the figures.** The widget extension carries the entitlement `com.apple.developer.default-data-protection` = `NSFileProtectionComplete`. While the iPhone is locked (Lock Screen, StandBy, Always On), WidgetKit draws the placeholder instead of the widget, whatever the Face ID & Passcode settings say, and the figures return after unlock, like a notification preview set to "When Unlocked". Apple also doesn't offer the widget as an iPhone widget on the Mac.
   - `.privacySensitive()` on the amounts stays as a second layer. Alone it hides nothing by default: Apple ties it to the setting Settings › Face ID & Passcode › Allow Access When Locked › Lock Screen Widgets, and it redacts only with that setting off. The entitlement is what hides the figures.
   - The cost: the extension's own files can't be read while the iPhone is locked, so a reload while locked may find no cache. The Keychain item stays readable after the first unlock, so such a reload never turns into „Widget-Zugang fehlt". The next refresh after unlock is the fallback.
   - Not hidden: whoever knows the passcode, or is enrolled as Face ID's alternate appearance, is a full unlock and sees the widget. Once unlocked, the Home Screen shows it to anyone looking over the shoulder.
   - Only a device shows this; what was seen on one is in "Device test" below.
6. **The last good answer** is kept in the extension's own defaults, so an offline refresh still shows the Buchungen.
7. **Refresh:**
   - one request per timeline, the next one asked for after 30 minutes (iOS decides the real interval);
   - a second entry at the next local midnight, so „überfällig" and dates roll over without a request;
   - the app reloads the timelines when it goes to the background (`browse.md`, AB-16). Kept deliberately, unlike the Blueprint's default: the native screens change what the widget shows (`docs/blueprint-deviations.md`).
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
- **FW-7** Given no Widget-Zugang in the Keychain, or an answer of 401, 403 or any 3xx, then the widget shows `widget.zugang_fehlt` and `widget.zugang_einrichten`, and no Buchungen.
  - Without a Zugang it sends no request.
  - 401 is a wrong widget token. A 3xx is no API answer (a redirect to a login page). The widget's session follows no redirect, so the 3xx reaches `FaelligAPI.outcome`, which maps it to this state. No header, the token included, travels to the redirect target.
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
- **FW-12** Given Steuern can't be reached, then the widget keeps the last good answer and its footer reads `widget.nicht_aktualisiert` with the time (FW-6), in yellow. This covers being offline, 429, 5xx, and an answer that is not Steuern's own: a response from another host, or one whose Content-Type is not `application/json` (an HTML error page). Only `application/json`, with or without a charset, counts.
  - Without any earlier answer, it shows `widget.nicht_erreichbar`.
- **FW-13** Given a locked iPhone (Lock Screen, StandBy, Always On), then the widget shows its placeholder (FW-14) and none of its figures, whatever the setting "Allow Access When Locked" says. After unlock the widget shows its content. This is the entitlement of decision 5, and it holds on a device only.
- **FW-14** Given the placeholder or the widget gallery, then the widget draws a made-up sample that looks like the widget: „Fällig bis" a few months ahead, one total, three offene Buchungen, none overdue, no error text. It never draws the cached answer, so no real figure shows there.

## Kit tests

`Packages/SteuernKit/Tests/SteuernKitTests/`:
- FW-1 to FW-7 and FW-12: formatting, overdue, tones, the time, request building, and answer classification against `payloads/widget.json` and single Buchungen;
- FW-7 and FW-12: a 3xx from Steuern's host is no API answer (a redirect to a login page), from another host it keeps the last answer; only `application/json` (with a charset or not) is Steuern's answer, whatever the body holds;
- FW-9 and FW-11: parsing the pasted line into a Widget-Zugang, or refusing it;
- FW-14: the sample has three rows, none overdue, on any day.

## Setting the Widget-Zugang (the Main Operator, once per iPhone)

The values never pass through a chat, a transcript or the repo; a Session never reads them. This is `rails-companion-ios/reference/native-api.md`, "Putting the token on the iPhone", for steuern.

1. Steuern holds the widget token in its credentials, and the Mac keeps it as the login `steuern-widget-api-token`.
2. On the Mac, in Terminal.app, copy the token:

   ```bash
   ~/.claude/skills/access/login read steuern-widget-api-token | pbcopy
   ```
3. On the iPhone: Steuern-App › Übersicht › 🔑 › Einsetzen. Universal Clipboard carries the copy over.
4. Back on the Mac: `pbcopy </dev/null`.

Rotating the token: put the new value into Steuern's credentials and into the login, deploy Steuern, then repeat steps 2 to 4.

## Device test: what was seen

No further check by hand is asked for. The simulator has no real passcode lock, so FW-13 rests on the evidence below. "Documented by Apple" means [Creating a widget extension](https://developer.apple.com/documentation/widgetkit/creating-a-widget-extension).

| State | Result | Source |
|---|---|---|
| The widget after the token was pasted; locked iPhone | Works. Locked, it shows the made-up sample and no real figures. The Main Operator did not say whether that was the Today View or StandBy, nor how "Lock Screen Widgets" was set. | Seen here: Main Operator, build 48, reported 2026-12-22. Build 151 has the same widget: the widget's code is the same apart from a comment in `WidgetZugang.swift`: `git diff 738db07 ae9f2b0` over `FaelligWidget/`, `Shared/`, `Faellig.swift`, and `FaelligAPI.swift` and `WidgetZugang.swift` in SteuernKit shows only that comment. `project.yml` differs only in the Hotwire Native version and a comment. |
| Locked, and StandBy | Placeholder, no real figures. The source doesn't name the Today View. | Seen in another app: invoicing-ios build 32 (2026-12-14), same entitlement, also draws a made-up sample as its placeholder (Blueprint `rails-companion-ios`, `reference/native-api.md`, "Device test, to be done once") |
| "Lock Screen Widgets" on and off | Not tested. Apple describes the entitlement as an alternative to marking views as privacy sensitive, which is what that setting controls, and says the placeholder shows until the device is unlocked. | Documented by Apple |
| After unlock | The real figures were back, and its "unreachable" text never showed. Not reported for Steuern, whose cache is `UserDefaults`, not a file. | Seen in another app: invoicing-ios build 32 (2026-12-14) |
| After a long lock (overnight) | Not tested on its own. A fault would show in daily use; the next refresh after about 30 minutes is the fallback. | – |
| Locked, a reload whose fetch fails | Not tested. Both outcomes (the last answer, or „Steuern nicht erreichbar") are acceptable. FW-12 covers the unlocked case on the simulator. | – |
| Always On, locked | Not tested. Apple documents that WidgetKit hides the content while the device is locked. | Documented by Apple |
| Mac: iPhone widgets | Not tested. Apple documents that the widget is not offered. | Documented by Apple |

Test on an iPhone again when the entitlement, the placeholder or the cache changes: one look at the locked widget.
