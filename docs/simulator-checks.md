# Checking on the simulator

How to run and check the App on a simulator. Logic in `Packages/SteuernKit` is checked with `swift test` instead.

## Setup

1. **Simulator:** only through `bin/simulator`.
   - `udid=$(bin/simulator create "iPhone 17")`, then `bin/simulator boot "$udid"`, with a Bash timeout of 600000 ms (docs/blueprint-rules.md, Simulators).
   - `bin/simulator down` once you are done.
2. **Stub server:** `bin/stub-server`, started with `run_in_background` and stopped with TaskStop.
   - It plays steuern.grekko.de with Turbo and Steuern's own login (any password but „falsch").
   - Give it no port. It binds a free one and prints it on its first line (`Stub Steuern on http://127.0.0.1:<port> …`).
   - Its docstring lists every page and switch; `--help` prints it.
   - A sign-in survives a restart of the stub (`tmp/stub-tokens`); only `/__logout` ends it. A taken port gives „port <n> is taken".
3. **Build and install:**
   ```sh
   xcodebuild -quiet -project Steuern.xcodeproj -scheme Steuern -configuration Debug \
     -destination "id=$udid" -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages \
     -IDEPackageSupportDisableManifestSandbox=YES 'OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox' \
     STEUERN_BASE_URL=http://127.0.0.1:<port> build
   xcrun simctl install "$udid" build/Build/Products/Debug-iphonesimulator/Steuern.app
   ```
   - `STEUERN_BASE_URL` points the Fällig-Widget at the stub.
4. **Point the app at the stub:** `xcrun simctl spawn "$udid" defaults write de.grekko.steuern-ios baseURL http://127.0.0.1:<port>`, then `xcrun simctl launch "$udid" de.grekko.steuern-ios`.
5. **Taps:** `MCP_DEVICE=$udid python3 bin/mcp.py tap '{"label": "Jahre"}'`. Name elements this way, never by position.
   - Pull to refresh: `MCP_DEVICE=$udid python3 bin/mcp.py refresh '{"log": "<stub log file>", "path": "/"}'` (start the stub with its output in that file). It fits the pull to the screen and passes only when the log shows a new GET of `path`; on an iPad Pro 13-inch held upright a swipe or drag of 400 points, or a swipe without `distance`, missed from every start point tried, while a swipe of 600 points refreshed (QA, 2026-12-25): the length of the pull decides, not its start.
6. **Logs:** `bin/simulator log "$udid"`; add `--start "<YYYY-MM-DD HH:MM:SS>"` for the lines of one step (without a range it also shows earlier launches).
7. **The stored tab list:** `xcrun simctl spawn "$udid" defaults read de.grekko.steuern-ios` doesn't show it (QA, 2026-12-16). Check it by launching with the stub stopped (row AB-3 (stored)).
8. **Fresh sign-in:** `curl http://127.0.0.1:<port>/__logout` drops every session on the stub.
9. **iPad:** `bin/simulator create "iPad Pro 13-inch (M5)"`. Set Settings › Multitasking & Gestures › Full Screen Apps first, or the app opens at its remembered window size and taps miss in a windowed app (G-SIM-6). Rotate with `mobile_set_orientation` (`portrait`, `landscape`). Split View and Slide Over: switch to Windowed Apps (the Simulator's default), shrink the window by its bottom-right corner handle (`mobile_drag_on_screen`; the window controls show only once it is smaller than the screen), then long-press the green window control (`mobile_long_press_on_screen_at_coordinates`, `duration` 1500). Its menu offers Fill & Arrange (the second icon is the half tile) and Enter Slide Over. The window controls and their menu are SpringBoard's, not in the element list: tap them by position. In any window smaller than the screen the app's accessibility frames are offset from where it is drawn (G-SIM-6): `bin/mcp.py tap` by label misses, so tap the app's controls by position too. Rotating drops a tile back to a floating window: tile it again. If the status bar shows "◀ DockFolderViewService" after boot, relaunch the app (a long-press at the top left opens that service's panel).

## Against a local Steuern

The real Rails pages with made-up data: the sign-in (ADR 0005), Sync, Gebucht, the Tabellen-Import, the Projektion.

1. Copy the app, never edit the original. Leave out the key, so no real seed users load, and `.claude`, which holds worktrees:
   `rsync -a --exclude config/master.key --exclude .git --exclude .claude --exclude '.env*' --exclude log --exclude tmp --exclude storage ~/scm/grekko.steuern/ tmp/steuern/` (`tmp/` is git-ignored).
2. A fresh development SQLite, from inside the copy (`mise exec -C tmp/steuern --`):
   `SEED_USERS="main@example.com:made-up-pass" bin/rails db:setup`. The seeds also make `test@example.com` (`passwort123`), Jahre and Buchungen, all made up.
3. Money and Invoicing: `config/environments/development.rb` fixes both addresses to `http://127.0.0.1:4999` with made-up tokens. Check that before opening a page (`bin/rails runner 'puts Rails.application.config.x.money_api.url, Rails.application.config.x.invoicing_api.url'`; the Übersicht and Jahre ask Invoicing by themselves), then run a second stub there: `bin/stub-server 4999`. Its payments fit the seeds: „Sync" fills in one Buchung, links one and leaves two Vorschläge and two payments without a Buchung. `curl '127.0.0.1:4999/__money?down=1'` makes Money fail, `down=0` heals it.
4. `bin/rails server -b 127.0.0.1 -p <port>` in the copy. Point the app at it: `STEUERN_BASE_URL=http://localhost:<port>` for the build, `defaults write de.grekko.steuern-ios baseURL http://localhost:<port>` for the app.
5. End a session by deleting its row (`sqlite3 tmp/steuern/storage/development.sqlite3 'delete from sessions'`), then use the app (AB-17). Ten sign-ins within 3 minutes are the limit.
6. Between runs: `sqlite3 <the database> ".backup <file>"` once after the seeds, `".restore <file>"` to start over; the server can keep running.
7. `bin/mcp.py refresh` doesn't read the Rails log: swipe down and look for `Started GET` in `tmp/steuern/log/development.log`.

## The Tabellen-Import files (AB-9)

1. Launch the Files app once (`xcrun simctl launch "$udid" com.apple.DocumentsApp`) so „On My iPhone" exists.
2. Its folder is the app group whose `MCMMetadataIdentifier` (`plutil -extract MCMMetadataIdentifier raw <group>/.com.apple.mobile_container_manager.metadata.plist`) is `group.com.apple.FileProvider.LocalStorage`, under `~/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Shared/AppGroup/`. Put two made-up CSVs into its `File Provider Storage` folder: Steuern's own `test/fixtures/files/buchungen.csv` and `einkommensteuer.csv`.
3. Against Rails the fields are called „Einkommensteuer (CSV)" and „Buchungen (CSV)" (`"type": "Button"`), and a tap opens the picker at once, because they accept only CSV. On the stub both are „Choose File" (`"nth": 1` and `2`), and a tap opens a menu first (Fotomediathek, Datei auswählen).
4. The picker starts in Recents the first time: tap Browse. Tap a file by its cell (`{"label": "buchungen, csv"}`); a tap on the name below it chose nothing. Sometimes the picker lists no elements at all: then tap the file's picture by position.

## The other tabs after a form (AB-3)

Against the local Steuern. Read the `Started` lines of the Rails log after each step. All steps passed on 2026-12-26; steps 1 to 9 ran before the fix that steps 10 and 11 check, and step 2 again after it.

1. Launch, let the tabs preload, Übersicht › „Gebucht" › Finanzamt, opened for the first time.
   - iPhone 17: one new `GET /finanzamt`; the Buchung stands under „Gebucht".
2. Finanzamt › „Gebucht" › Übersicht › Jahre › Übersicht.
   - iPhone 17: one new `GET /`, the Buchung is no longer open; the second time no request.
3. Finanzamt › „Sync" › Übersicht › Finanzamt.
   - iPhone 17: no new `GET /finanzamt/sync`; „Sync fertig: …" is still there.
4. With Sync open: Übersicht › „Gebucht" › Finanzamt › back.
   - iPhone 17: Sync reloads without its notice and keeps its back button; back sends a `GET /finanzamt` and shows the current page.
5. Sync › „Neue Buchung" › Speichern, then the other tabs. The same after Jahre › „Tabellen-Import" with a file.
   - iPhone 17: one new GET for each other tab.
   - An import result older than 10 minutes (or after a restart of the Rails server, which empties its cache) turns into the import form with „Das Ergebnis ist abgelaufen. …" in the tab; back leads to Jahre.
6. Two forms at once, the GETs under `/finanzamt` slowed by about 14 s as in AB-18 (back): „Sync", meanwhile Übersicht › „Gebucht". Open Finanzamt once after Sync is done, and in a second run while it still runs.
   - iPhone 17: after Sync is done, as step 4, and the Übersicht reloads too. Opened while it runs, Sync's result and notice still arrive.
7. Übersicht › „Gebucht" › „Zum Finanzamt".
   - iPhone 17: one `GET /finanzamt`, not two.
8. No form sent: scroll the Übersicht, change tabs, come back.
   - iPhone 17: no request, same position.
9. iPad: step 2, and a tap on a tab while a sheet is open.
   - iPad Pro 13-inch, portrait: as step 2; the tap only closes the sheet.
10. A tab that failed to load earlier. The page answers 503 through a throwaway middleware in the copy, as an HTML answer: a plain text one takes Hotwire's slower retry.
    - `/jahre` fails while it preloads, then works again: Übersicht › „Gebucht" › Jahre. iPhone 17: the page, no „Keine Verbindung" over it.
    - `/` fails: Finanzamt › „Gebucht" › Übersicht, twice. iPhone 17: „Keine Verbindung" both times, and „Erneut versuchen" shows it again. `/` works again: „Erneut versuchen" shows the page, and so does another form on Finanzamt followed by the Übersicht.
11. No form, a cached picture: Übersicht › „Zum Finanzamt" twice, then a third time with `/finanzamt` on 503.
    - iPhone 17: „Keine Verbindung" stays. It vanished 3 of 3 times when the app removed it as a page rendered, because Hotwire reports the cached picture as rendered after the failure.
12. A form Steuern refuses: Finanzamt › „Neue Buchung" with the Zeitraum „xx" › „Zurück" › Übersicht.
    - iPhone 17: the sheet stays with the error; the Übersicht reloads once (`decisions.md`, correction 7).
13. Finanzamt › „Gebucht", then `xcrun simctl openurl <udid> steuern-app://uebersicht` (what a tap on the widget opens). Übersicht is selected, one `GET /`, current; Jahre and back: no further `GET /`.
14. Sync open, Übersicht › „Gebucht" › Finanzamt (Sync reloads), then swipe back from the left edge. One `GET /finanzamt`, current, no back button left; changing tabs afterwards sends no request.

## The Projektion and the Einnahmen (AB-19)

Against the local Steuern. A page counts as current only when the Rails log shows the GET of the page and then of its estimate (`/projektionen/<year>` for the Übersicht, `/projektionen` for Jahre) and the figure on the screen is the new one.

1. Launch, let the tabs preload: the log shows `GET /projektionen` before Jahre was opened. Tap Jahre: figures, not „…", and no request. Pull to refresh on both pages: the page and its estimate again.
2. Übersicht › „Einnahmen eintragen": the list with a back button. Back without a form: the Übersicht at once, no request. „Neue Einnahme" and „Bearbeiten" open as sheets.
3. „Neue Einnahme" with the Betrag 99999999999: `POST` 422, the sheet stays with the error (an empty Betrag sends nothing, WebKit stops it). „Zurück" closes the sheet; the list is there once. Again with 200000: the list shows it and „Einnahme angelegt.".
   - Use 200000, not a small Betrag: Steuern scales up only the complete months, so an Einnahme dated today changes the estimate only once the income so far is higher than that (`Projektion#hochrechnen`). 5000 does it only from about 10 December; 200000 did on all nine dates QA tried from February to December.
   - In January the Übersicht shows last year's Projektion: date the Einnahme in last year (QA: 5000 dated 20 January 2026 changed it on 5 January 2027).
4. Jahre › „Einnahmen eintragen" › „Bearbeiten" › „Einnahme löschen": the alert „Einnahme löschen?". „Cancel" sends nothing and the sheet stays; „OK" sends the `DELETE`, the sheet closes, „Einnahme gelöscht.".
5. After step 3 and after step 4: back (button, and a swipe from the left edge), then the other tab. Also „Bearbeiten" with a changed Betrag › „Speichern" › „Zu den Jahren", then the Übersicht tab › back. One new GET of each page and its estimate, with the new figure.
6. Jahre, once the estimate is there: swipe the table left (`swipe_on_screen` with `"direction": "left", "x": 330, "y": 450, "distance": 150`), tap 2025: the sheet „Jahr 2025". „Speichern": „Jahr 2025 gespeichert." and the estimate again.
7. Stop the stub on 4999, pull to refresh on both pages: they open, with „Noch keine Schätzung" and „Invoicing ist gerade nicht erreichbar.".

## The Widget-Zugang on the simulator

The stub takes the made-up widget token `stub`. The widget sends only that bearer token (ADR 0002).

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
   - `STUB_WIDGET=html` (a 200 that is not `application/json`) shows FW-12 too.
   - `STUB_WIDGET=redirect` (a 302 to the login page) shows FW-7: „Widget-Zugang fehlt".
   - No Zugang shows FW-7.
   - Start the stub with its port (`bin/stub-server <port>`) to restart it on the port the build was made for. The widget reloads when the app goes to the background (AB-16): launch the app, press Home.
4. The stub moves the fixture's dates so that its first Buchung is overdue (FW-3), with an Erstattung among the next ones (FW-4).

## Checks

Run against the stub, and the rows marked Rails also against a local Steuern. Spec IDs: `docs/spec/browse.md` and `docs/spec/widget.md`.

| Check | Steps | Expect |
|---|---|---|
| AB-1 (Rails) | `curl http://127.0.0.1:<port>/__logout`, then a fresh install, launch (QA saw the App still signed in after an uninstall and a new install on a simulator that had signed in before; the cause is unknown) | The login screen alone (no tab bar), Steuern's login page; Anmelden; the tab bar with the Übersicht, no `/session/new` in any tab (stub log), the other tabs preloaded signed in |
| AB-2 | Terminate, launch | Übersicht, no login |
| AB-17 (Rails) | Signed in: `curl http://127.0.0.1:<port>/__logout`, then pull to refresh (or switch tabs and reload) | The login screen replaces the tab bar once; the stub's log shows no `/session/new` request from a tab after it. Wrong password („falsch") stays on the login page with „E-Mail-Adresse oder Passwort stimmt nicht.". Sign in: every tab starts fresh and signed in |
| AB-3 | Tap Jahre, Finanzamt, Übersicht | Three tabs, each keeps its page |
| AB-3 (after a form, Rails) | „The other tabs after a form" above | One new GET of the page a tab shows when it is first opened after the form, none the next time |
| AB-3 (read) | Signed in, open Jahre; `curl 'http://127.0.0.1:<port>/__tabs?belege=1'`; pull to refresh | A fourth tab „Belege" (`doc.text`); Jahre still selected on its page |
| AB-3 (stored) | With Belege read: terminate, stop the stub (TaskStop), launch | Four tabs and „Keine Verbindung": the list came from the store, not a page. Then restart the stub on the build's port (`bin/stub-server <port>`): „Erneut versuchen" opens the Übersicht, still signed in (the stub keeps its sign-ins) |
| AB-3 (gone) | Jahre › „Notiz"; `curl 'http://127.0.0.1:<port>/__tabs?belege=0'`; tap Übersicht, pull to refresh; tap Jahre | Three tabs; Jahre still shows „Notiz" with its back button |
| AB-3 (Duo) | `bin/simulator create "iPhone Duo"`; it starts folded (outer display, 466x678 points, side bar too). Unfold: `python3 bin/mcp.py mobile_fold_device '{"posture":"open"}'` (inner display 669x951 points held upright; it opens held sideways, drawn 951x669. `python3 bin/mcp.py set_orientation '{"orientation":"portrait"}'` holds it upright, `landscape` sideways; it exits 1 when the screen doesn't turn). Signed in; `curl 'http://127.0.0.1:<port>/__tabs?order=/neu,/,/jahre'`; pull to refresh. Screenshot: `xcrun simctl io <udid> screenshot --display=1 --type=png <file>` folded, `--display=3` unfolded (each is black in the other state; mobile-mcp's comes back blank after `mobile_set_orientation`). Unfolded, tap each tab by name: `python3 bin/mcp.py tap '{"label": "Jahre"}'` | Neu, Übersicht, Jahre, each in its own place, Übersicht highlighted; tapping each opens its page. `mobile_list_elements_on_screen` alone shows the bug: without the fix (iOS 27.3, no `isTabBarHidden` in `update`) two of the three tabs have the same `at=` position, and two icons are drawn on top of each other with the third place empty. Also `__tabs?order=/archiv,/neu,/jahre` (one tab gone, a new one in front): every tab in its own place, the new one selected. On an iPhone only a side bar is hidden during the change, so a page scrolled to its end stays where it is. Then `__tabs?belege=0` |
| AB-4 | Übersicht › „Zum Finanzamt" | Finanzamt tab selected; no page pushed on the Übersicht |
| AB-4 (message) | Finanzamt › „Sync"; `curl 'http://127.0.0.1:<port>/__money?down=1'`; „Übernehmen"; then `down=0`. Rails: the same on the Money stub | Finanzamt with no back button and the alert („Money …. Es wurde nichts geändert."); the log shows one `GET /finanzamt` after the POST, not two |
| AB-6 | Finanzamt › „Neue Buchung" › Speichern | Sheet opens; it closes, Finanzamt shows „Gespeichert." |
| AB-6 (422) | „Neue Buchung", fill „fehler", Speichern | Sheet stays with „Fehler: bitte prüfen." |
| iPad (ADR 0004) | iPad, portrait and landscape: sign in, Jahre › Notiz, then Jahre › 2026 and Widget-Zugang | Tabs at the top, title at the leading edge, a pushed page's back button next to it, the Jahr sheet and Widget-Zugang as centred panels, a sheet's first line below its bar. In a window (Windowed Apps): Slide Over (about 375 pt wide) and the half tile in portrait (about 510 pt) are compact, with the tab bar at the bottom and the sheet filling the window; the half tile in landscape (about 680 pt) keeps the top tab bar and the centred sheet. mobile-mcp can't drag from the Dock |
| AB-7 (Rails) | „Gebucht" on Finanzamt and on the Übersicht (both have the form): once with today's date, once after picking another date (tap the date, a day, „Fertig"); also the Buchung forms (Neue Buchung, Bearbeiten): „Fälligkeit" and „Gebucht am" | The iOS date picker opens; same page, same tab, „Als gebucht markiert (<date>)." The date fields end where the other fields end |
| AB-7 (refused) | Rails: load Finanzamt, set the Buchung's `gebucht_am` with `sqlite3`, tap its „Gebucht". A refused date: in the copy set `Buchung::FRUEHESTES_GEBUCHT_AM` to the 10th of this month and pick the 5th, once as is and once with the form's `min` hard-coded to `2000-01-01`. The picker offers days before `min`; it can't send an empty date („Zurücksetzen" goes back to today) | Gebucht already: same page with the alert „Schon gebucht am <date>.". Before `min`: WebKit's bubble at the field (in the app's language, English on this simulator) and no request; without the form's `min`: same page with „Gebucht am: bitte ein gültiges Datum angeben." |
| AB-18 (Rails) | Finanzamt › „Sync"; „Übernehmen"; back. „Sync" with Money down | Sync is pushed with a back button and its notice; „Übernehmen" stays there with its own; one back leads to Finanzamt. With Money down: Finanzamt with the alert. Also with Money down, the Sync page refreshed and „Neue Buchung" opened from a payment both show Steuern's alert in place (seen by QA, 2026-12-25) |
| AB-18 (sheet, Rails) | Sync › „Neue Buchung": Zeitraum „xx" (stub: fill „fehler"), typed with `"submit": true`, because the keyboard covers „Speichern"; then a valid one. Rails: „Neue Buchung" opened from a Sync payment has its Zeitraum filled in, and `bin/mcp.py` can't clear a field: typed text is appended to it and Steuern refuses the form, so save it as it is for the valid case. Once the error shows, swipe up before tapping „Zurück"; on the iPad always swipe up inside the sheet first, or `bin/mcp.py tap` lands outside the sheet and only closes it | The sheet stays with the error; then it closes and Sync shows „Buchung angelegt." (stub: „Gespeichert."). Rails: „Bearbeiten" under „Gerade eingetragen" (`?von=sync`) works the same way, also saved after an error. „Zurück" (Steuern: `/finanzamt/sync` when opened from Sync, else `/finanzamt`) closes the sheet and shows Sync on the Finanzamt tab, in „Neue Buchung" and „Bearbeiten", each also after a validation error; then one tap on the back button leads to Finanzamt (no second Sync). Opened from Finanzamt itself, „Zurück" leads to Finanzamt |
| AB-18 (back, Rails) | Fresh seeds. Finanzamt › „Sync" › back, by the button and by a swipe from the left edge (`mobile_drag_on_screen` from x 2 to 380); „Sync" › „Übernehmen" › back; the same after a sheet from Sync („Neue Buchung", „Bearbeiten": saved, and „Zurück"). A swipe cancelled halfway (x 2 to 90). Jahre › „Tabellen-Import" with a file › back. Two forms at once (QA): in the throwaway copy, slow the GETs under `/finanzamt` by about 14 s (a middleware that sleeps); Finanzamt › „Sync", while it runs Übersicht › „Gebucht", and once Sync is done the Finanzamt tab › back. Stub, no form sent: Jahre › „Notiz" › back | Finanzamt lists the Buchung under „Gebucht" („Nachzahlung 2022" after „Sync"), with a new `GET /finanzamt` in the log and no back button left. The cancelled swipe stays on Sync with its notice (its `GET /finanzamt` may come already then; the next back shows that page). After the import: a new `GET /jahre`, with the imported years. „Notiz" › back: no new `GET /jahre`, same scroll position (a Jahre taller than the screen needs a throwaway copy of the stub). After a swipe back the element list places the page up to 44 pt too far left, though it is drawn right (also before the fix): a tap by name can miss there |
| AB-8 | „Bearbeiten" › „Löschen" | Native alert „Wirklich löschen?" |
| AB-9 (Rails) | „The Tabellen-Import files" above. Jahre › „Tabellen-Import", one file per field, tick „Probelauf" (it starts unticked), „Hochladen"; then „Noch einmal" without it; then from Finanzamt's „Tabellen-Import". Also „Hochladen" with no file | Each field shows its file's name; the sheet closes and the result is pushed onto the tab the sheet was opened from: „Probelauf: nichts gespeichert", then „Tabellen-Import" with „Angelegt: …". No file: the sheet stays with „Bitte mindestens eine CSV-Datei auswählen." and a ticked „Probelauf" stays ticked (Steuern keeps it since 99b6f1b). The stub ignores the files' content |
| AB-19 (Rails) | „The Projektion and the Einnahmen" above | The estimate loads after the page, also preloaded, and is current after every form; without Invoicing the page says why there is none |
| AB-10 | Jahre › „Notiz" › „Andere Seite" (https), then „E-Mail" and „Anrufen" | https: a Safari sheet inside the app (Close, address bar `example.com`). `mailto:` and `tel:`: the simulator has no Mail or Phone app, so nothing opens; the log shows `Failed to open URL mailto:…` (LaunchServices 115), i.e. the app did call `open`: `xcrun simctl spawn "$udid" log show --info --last 5m --predicate 'process == "Steuern" AND eventMessage CONTAINS "Failed to open URL"'` (Setup step 6's `bin/simulator log` doesn't show it: it comes from `com.apple.launchservices`) |
| AB-11 | Open `/kaputt` through a link (or stop the stub) | „Keine Verbindung", „Erneut versuchen" reloads |
| AB-12 | On the Übersicht, pull to refresh with `bin/mcp.py refresh` (Setup, step 5) | The page reloads: one more `GET /` in the stub's log |
| AB-13 | Any page | No web nav links; „Abmelden" at the bottom |
| AB-15, FW-8, FW-9, FW-11 | 🔑 on the Übersicht | As „The Widget-Zugang" above |
| FW-1 to FW-6 | Small and medium widget | As `widget.md`; orange „überfällig", cyan Erstattung |
| FW-7 | Widget without a Zugang (`xcrun simctl keychain "$udid" reset`); tap it with the app running, after `simctl terminate`, and on a fresh install | „Widget-Zugang fehlt"; each tap opens the Widget-Zugang sheet, on a cold start after any login. A fresh install offers no widget yet, so open `steuern-app://widget-zugang` with `xcrun simctl openurl` instead |
| FW-7 (3xx) | Stub restarted with `STUB_WIDGET=redirect`; launch the app, press Home | „Widget-Zugang fehlt"; the stub's log shows one `GET /api/v1/widget` 302 |
| Fällig-Widget on iPad | Windowed Apps; add both sizes from the gallery | As on the iPhone: „Fällig" in small and medium |
| Old Keychain accounts | Not on the simulator: `simctl` can't read the Keychain | The launch-time deletion of the `cf-access-client-*` accounts (ADR 0002) |
| FW-13 | Not on the simulator | The simulator has no passcode lock. Device evidence in `widget.md`, "Device test: what was seen" (build 48, invoicing-ios): a locked iPhone shows the placeholder, not the figures |
| FW-14 | With an answer cached, Home Screen › Edit › Add Widget › search „Steuern" | The gallery's widget shows the made-up sample („1.234,50 €", „3 offen"), not the cached answer |
| FW-12 | Stub restarted with `STUB_WIDGET=down`, or `STUB_WIDGET=html` | Last answer, yellow „… · nicht aktualisiert" |
| FW-2 wide | Stub with `STUB_WIDGET_PAYLOAD` holding six-digit Beträge | The date column stays in place; a wide Betrag shrinks |

## Latest results

One line per check: replace it when you run the check again, git keeps the older ones. A fact worth keeping (a workaround, a limit of the simulator) goes into the check's row or section above. All on iOS 27 simulators, Debug builds, all passed unless the line says otherwise.

| Check | Latest run |
|---|---|
| AB-1, AB-17 | 2026-12-25, iPhone 17, Rails: fresh simulator, wrong password, sign-in, session deleted on the server |
| AB-2 | 2026-12-25, iPhone 17, Rails |
| AB-3 | 2026-12-25, iPhone 17, stub: with „Notiz" open on Jahre, back from Finanzamt and Übersicht it still showed, without a new request |
| AB-3 (after a form) | 2026-12-26, Rails: iPhone 17 steps 1 to 8 and 10 to 12, iPad Pro 13-inch in portrait step 9; steps 13 and 14 on iPhone 17 against the local Steuern (e954ab9) by QA, both passed; details in „The other tabs after a form" |
| AB-3 (read, stored, gone) | 2026-12-26, iPhone 17, stub: read, and the selected tab gone (Belege open: the Übersicht is selected and shows its page). 2026-12-25, iPhone 17, stub: all three. A page scrolled to its end stayed in place when the tabs changed (last line at y=731 before and after; Jahre made 1,500 pt taller in a throwaway copy of the stub) |
| AB-3 (Duo) | 2026-12-25, iPhone Duo, stub: folded; unfolded sideways, and upright by QA. Four and five tabs unfolded: QA, 2026-12-24. The same tab changes on an iPad Pro 13-inch, both orientations: 2026-12-25 |
| AB-4 | 2026-12-25, iPhone 17, Rails: „Zum Finanzamt", and „Jahre" and „Finanzamt" on the import result |
| AB-4 (message) | 2026-12-25: failed on the iPhone 17 against Rails (Finanzamt loaded twice, no alert); passed after the fix (`decisions.md`, correction 5) on the iPhone 17 and, in landscape, the iPad Pro 13-inch against Rails, and on the iPad against the stub. Again on the iPhone 17 against Rails after correction 6, same day |
| AB-6, AB-6 (422) | 2026-12-14, iPhone 17, stub; on Sync's sheet see AB-18 (sheet) |
| iPad (ADR 0004) | 2026-12-19, iPad Pro 13-inch, stub, both orientations; Slide Over and half tile: 2026-12-21 |
| AB-7 | 2026-12-25, Rails: iPhone 17 (Übersicht and Finanzamt), iPad Pro 13-inch in portrait (Finanzamt). With 99b6f1b the date fields end before „Gebucht" and tapping one opens the iOS picker (iPhone 17); both Buchung forms have two (Fälligkeit, Gebucht am): they end where Art, Zeitraum and Betrag end, and tapping Fälligkeit opens the iOS picker (seen by QA, 2026-12-25) |
| AB-7 (refused) | 2026-12-25, iPhone 17, Rails: all three |
| AB-8 | 2026-12-14, iPhone 17, stub |
| AB-9 | 2026-12-25, iPhone 17, Rails: with and without Probelauf, from Jahre; from Finanzamt with the Einkommensteuer file only; and with no file. With Probelauf ticked and no file the sheet shows the error and the tick stays (99b6f1b) |
| AB-10 | 2026-12-23, iPhone 17, stub: https. `mailto:` and `tel:` still need an iPhone with Mail and Phone |
| AB-11, AB-13 | 2026-12-14, iPhone 17, stub |
| AB-12 | 2026-12-25, iPad Pro 13-inch, stub, both orientations; iPhone 17: 2026-12-25, Rails |
| AB-18 | 2026-12-25, Rails: iPhone 17, iPad Pro 13-inch in portrait („Übernehmen" in landscape) |
| AB-18 (sheet) | 2026-12-25, Rails, Steuern 99b6f1b: iPhone 17: „Zurück" from „Neue Buchung" and from „Bearbeiten", each plain and after an error, shows Sync on Finanzamt and one back leads to Finanzamt; saving both (also „Bearbeiten" after an error) shows Sync with „Buchung angelegt." / „Buchung gespeichert."; from Finanzamt „Zurück" leads to Finanzamt, tried in „Neue Buchung" and „Bearbeiten". iPad Pro 13-inch portrait: „Neue Buchung" „Zurück", then one back. iPad Pro 13-inch without the error (opened in portrait, saved in landscape): 2026-12-25 |
| AB-18 (back) | 2026-12-25, after the fix (`decisions.md`, correction 6), iPhone 17, Rails: „Sync" › back; „Übernehmen" › swipe back; a cancelled swipe, then the back button; „Bearbeiten" saved from Sync › back; two forms at once; Tabellen-Import › back to Jahre (Einkommensteuer file) and to Finanzamt (Buchungen file). Stub: „Notiz" (y=731 before and after). iPad Pro 13-inch in portrait, Rails: „Sync" and „Übernehmen", each with the back button. Before the fix „Sync" and the Tabellen-Import failed. Repeated by QA on the final fix the same day: iPhone 17: „Neue Buchung" saved, „Zurück" from „Neue Buchung" and „Bearbeiten", and pull to refresh on Sync, each followed by back; iPad Pro 13-inch in portrait: „Sync" › swipe back, and „Zurück" from „Neue Buchung" › back |
| AB-15, FW-8, FW-9, FW-11 | 2026-12-14, iPhone 17, stub |
| FW-1 to FW-6, FW-2 wide | 2026-12-14, iPhone 17, stub |
| Fällig-Widget on iPad | 2026-12-21, iPad Pro 13-inch, stub |
| FW-7, FW-7 (3xx), FW-12 | 2026-12-14, iPhone 17, stub |
| FW-14 | 2026-12-14, iPhone 17; 2026-12-21, iPad Pro 13-inch, stub |
| FW-13, old Keychain accounts | Not checkable on the simulator |
| AB-19, step 1 (the estimate) | 2026-12-30, Rails, Steuern dbab683: iPhone 17 and iPad Pro 13-inch in portrait: Übersicht and Jahre, Jahre preloaded (no request at the tap), pull to refresh on both |
| AB-19, step 2 (list and sheets, AB-6) | 2026-12-30, Rails: iPhone 17 („Bearbeiten" too); iPad Pro 13-inch in portrait: the list with its back button and „Neue Einnahme"; „Bearbeiten" there as a sheet too (seen by QA, same day) |
| AB-19, step 3 (saved and refused, AB-6 (422)) | 2026-12-30, Rails: iPhone 17 and iPad Pro 13-inch in portrait: 422 stays in the sheet, „Zurück" after it, then 5.000,00 € saved with its notice |
| AB-19, step 4 (delete, AB-8) | 2026-12-30, iPhone 17, Rails: „Cancel" sent nothing, „OK" deleted |
| AB-19, step 5 (current after a form, AB-3, AB-18) | 2026-12-30, Rails: iPhone 17: saved › back button › Jahre tab; deleted › swipe back › Übersicht tab; with an Einnahme of 5000 the estimate went from 1.587,00 € to 2.373,00 € and back. Edited (QA, same day): the January Einnahme changed from 3.000 to 83.000 €, then „Zu den Jahren" and Übersicht tab › back both showed 24.947,70 € instead of 1.587,00 €, each with one new GET of the page and its estimate. iPad Pro 13-inch in portrait: saved › back button › Jahre tab |
| AB-19, step 6 (a year from the table) | 2026-12-30, iPhone 17, Rails: 2025 opened as a sheet and saved |
| AB-19, step 7 (no Invoicing) | 2026-12-30, iPhone 17, Rails: both pages |
