# Checking on the simulator

How to run and check the App on a simulator. Logic in `Packages/SteuernKit` is checked with `swift test` instead.

## Setup

1. **Simulator:** only through `bin/simulator`.
   - `udid=$(bin/simulator create "iPhone 17")`, then `bin/simulator boot "$udid"`, with a Bash timeout of 600000 ms (AGENTS.md, Simulators).
   - `bin/simulator down` once you are done.
2. **Stub server:** `bin/stub-server`, started with `run_in_background` and stopped with TaskStop.
   - It plays steuern.grekko.de with Turbo, Cloudflare Access on 127.0.0.1 and Steuern's own login (any password but „falsch").
   - Give it no port. It binds a free one and prints it on its first line (`Stub Steuern on http://localhost:<port> …`).
   - Its docstring lists every page and switch.
3. **Build and install:**
   ```sh
   xcodebuild -quiet -project Steuern.xcodeproj -scheme Steuern -configuration Debug \
     -destination "id=$udid" -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages \
     -IDEPackageSupportDisableManifestSandbox=YES 'OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox' \
     STEUERN_BASE_URL=http://localhost:<port> build
   xcrun simctl install "$udid" build/Build/Products/Debug-iphonesimulator/Steuern.app
   ```
   - `STEUERN_BASE_URL` points the Fällig-Widget at the stub. Use `localhost`, never `127.0.0.1`, which is the fake Access.
4. **Point the app at the stub:** `xcrun simctl spawn "$udid" defaults write de.grekko.steuern-ios baseURL http://localhost:<port>`, then `xcrun simctl launch "$udid" de.grekko.steuern-ios`.
5. **Taps:** `MCP_DEVICE=$udid python3 bin/mcp.py tap '{"label": "Jahre"}'`. Name elements this way, never by position.
6. **Logs:** `xcrun simctl spawn "$udid" log show --info --last 5m --predicate 'subsystem == "de.grekko.steuern-ios"'`.
7. **Fresh sign-in:** `curl http://localhost:<port>/__logout` drops every Access token and session on the stub.

## The Widget-Zugang on the simulator

The stub takes the made-up widget token `stub`. Access doesn't guard `/api/v1/widget` (ADR 0002), so there is no service token.

1. Put it on the simulator's clipboard: `printf 'stub\n' | xcrun simctl pbcopy "$udid"`.
2. In the app, tap the Übersicht's 🔑 button (`Widget-Zugang`), then the paste button (`Einsetzen`).
3. `printf 'a\nb\n'` and the old three-line paste `printf 'stub\nstub-id\nstub-secret\n'` check FW-11.

## The Fällig-Widget

1. Long-press an empty spot of the Home Screen with `"duration": 2000` to enter edit mode.
2. Add the widget: Bearbeiten › Widget hinzufügen › Steuern.
   - The gallery's search result for Steuern is missing from `bin/mcp.py`'s element listing. Tap it by its position, read from a screenshot.
   - The gallery can come up empty. Then long-press the app's icon and pick a widget size (`Small widget`, `Medium-sized widget`).
   - An app that was never launched offers no widget sizes: launch it once first.
3. Which state to check:
   - `STUB_WIDGET=down` when starting the stub shows FW-12.
   - No Zugang shows FW-7.
4. The stub moves the fixture's dates so that its first Buchung is overdue (FW-3), with an Erstattung among the next ones (FW-4).

## Checks

Run against the stub. Spec IDs: `docs/spec/browse.md` and `docs/spec/widget.md`.

| Check | Steps | Expect |
|---|---|---|
| AB-1 | Fresh install, launch | Fake Access login in the app; any PIN; Steuern's login; Anmelden; Übersicht |
| AB-2 | Terminate, launch | Übersicht, no login |
| AB-3 | Tap Jahre, Finanzamt, Übersicht | Three tabs, each keeps its page |
| AB-4 | Übersicht › „Zum Finanzamt" | Finanzamt tab selected; no page pushed on the Übersicht |
| AB-6 | Finanzamt › „Neue Buchung" › Speichern | Sheet opens; it closes, Finanzamt shows „Gespeichert." |
| AB-6 (422) | „Neue Buchung", fill „fehler", Speichern | Sheet stays with „Fehler: bitte prüfen." |
| AB-7 | Finanzamt › „Gebucht" | Same page, „Als gebucht markiert." |
| AB-8 | „Bearbeiten" › „Löschen" | Native alert „Wirklich löschen?" |
| AB-11 | Open `/kaputt` through a link (or stop the stub) | „Keine Verbindung", „Erneut versuchen" reloads |
| AB-12 | On the Übersicht, `bin/mcp.py mobile_swipe_on_screen` with direction `down` | The page reloads: one more `GET /` in the stub's log |
| AB-13 | Any page | No web nav links; „Abmelden" at the bottom |
| AB-15, FW-8, FW-9, FW-11 | 🔑 on the Übersicht | As „The Widget-Zugang" above |
| FW-1 to FW-6 | Small and medium widget | As `widget.md`; orange „überfällig", cyan Erstattung |
| FW-7 | Widget without a Zugang (`xcrun simctl keychain "$udid" reset`); tap it with the app running, after `simctl terminate`, and on a fresh install | „Widget-Zugang fehlt"; each tap opens the Widget-Zugang sheet, on a cold start after any login. A fresh install offers no widget yet, so open `steuern-app://widget-zugang` with `xcrun simctl openurl` instead |
| FW-13 | Not on the simulator | StandBy needs a charging iPhone on its side, which the simulator can't do. Check it on the iPhone: amounts redacted, labels and dates kept |
| FW-12 | Stub restarted with `STUB_WIDGET=down` | Last answer, yellow „… · nicht aktualisiert" |
| FW-2 wide | Stub with `STUB_WIDGET_PAYLOAD` holding six-digit Beträge | The date column stays in place; a wide Betrag shrinks |

## Last run

2026-12-14, iPhone 17, iOS 27.0, `bin/stub-server`, after the QA fixes. QA ran AB-4, AB-7, FW-2 and FW-5 (medium) itself on 3c8024f, and they passed.

- **Passed:**
  - AB-1, from a fresh install with an empty keychain;
  - AB-2;
  - AB-3;
  - AB-6: the sheet, saving with „Gespeichert.", and the 422 that keeps the sheet with „Fehler: bitte prüfen.";
  - AB-8: the native alert, then „Gelöscht.";
  - AB-11: stub stopped, then „Erneut versuchen";
  - AB-13;
  - AB-15 and FW-8 to FW-11, before ADR 0002;
  - FW-1, small;
  - FW-2, medium, also with wide Beträge;
  - FW-3, FW-4, FW-5, FW-6 and FW-12;
  - AB-12, on 2026-12-14 afternoon: a drag down on the Übersicht reloaded it, with one more `GET /` in the stub's log;
  - FW-7, cold, warm and on a fresh install.
- **Re-run on 2026-12-14 afternoon, after ADR 0002 made the widget send only its bearer token, all passed:**
  - FW-7: „Widget-Zugang fehlt" with an empty keychain, and a tap opens the Widget-Zugang sheet, warm and cold;
  - FW-8: the new `widgetzugang.hint`;
  - FW-9: one line saves, empties the clipboard, and the widget then loads from the stub with no CF headers;
  - FW-10: dropped;
  - FW-11: two lines and the old three-line paste are refused with the new `widgetzugang.ungueltig`, and the clipboard stays;
  - FW-12.
- **Not checked on the simulator:** the launch-time deletion of the old `cf-access-client-*` Keychain accounts. `simctl` can't read the Keychain, and this run started from a reset one.
- **Not run on the simulator:**
  - AB-9: needs CSV files in the simulator's Files app;
  - AB-10: needs a link to another site;
  - FW-13: StandBy, see the table.
