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
   - Pull to refresh: `MCP_DEVICE=$udid python3 bin/mcp.py refresh '{"log": "<stub log file>", "path": "/"}'` (start the stub with its output in that file). It fits the pull to the screen and passes only when the log shows a new GET of `path`; on an iPad a hand-made swipe (`swipe_on_screen`, `mobile_drag_on_screen`) from a fixed y can miss.
6. **Logs:** `bin/simulator log "$udid"`; add `--start "<YYYY-MM-DD HH:MM:SS>"` for the lines of one step (without a range it also shows earlier launches).
7. **The stored tab list:** `xcrun simctl spawn "$udid" defaults read de.grekko.steuern-ios` doesn't show it (QA, 2026-12-16). Check it by launching with the stub stopped (row AB-3 (stored)).
8. **Fresh sign-in:** `curl http://127.0.0.1:<port>/__logout` drops every session on the stub.
9. **iPad:** `bin/simulator create "iPad Pro 13-inch (M5)"`. Set Settings › Multitasking & Gestures › Full Screen Apps first, or the app opens at its remembered window size and taps miss in a windowed app (G-SIM-6). Rotate with `mobile_set_orientation` (`portrait`, `landscape`). Split View and Slide Over: switch to Windowed Apps (the Simulator's default), shrink the window by its bottom-right corner handle (`mobile_drag_on_screen`; the window controls show only once it is smaller than the screen), then long-press the green window control (`mobile_long_press_on_screen_at_coordinates`, `duration` 1500). Its menu offers Fill & Arrange (the second icon is the half tile) and Enter Slide Over. The window controls and their menu are SpringBoard's, not in the element list: tap them by position. In any window smaller than the screen the app's accessibility frames are offset from where it is drawn (G-SIM-6): `bin/mcp.py tap` by label misses, so tap the app's controls by position too. Rotating drops a tile back to a floating window: tile it again. If the status bar shows "◀ DockFolderViewService" after boot, relaunch the app (a long-press at the top left opens that service's panel).

## Against a local Steuern

The real Rails login, for the Done-when of ADR 0005. Made-up user only.

1. Copy the app, never edit the original, and leave out the key so no real seed users load:
   `rsync -a --exclude config/master.key --exclude .git --exclude log --exclude tmp --exclude storage ~/scm/grekko.steuern/ tmp/steuern/` (`tmp/` is git-ignored).
2. A fresh development SQLite with one made-up user, from inside the copy (`mise exec -C tmp/steuern --`):
   `SEED_USERS="main@example.com:made-up-pass" bin/rails db:setup`.
3. `bin/rails server -p <port>` in the copy. Point the app at it: `STEUERN_BASE_URL=http://localhost:<port>` for the build, `defaults write de.grekko.steuern-ios baseURL http://localhost:<port>` for the app.
4. End a session by deleting its row (`bin/rails runner 'Session.delete_all'`), then use the app (AB-17).

## The Tabellen-Import files (AB-9)

1. Launch the Files app once (`xcrun simctl launch "$udid" com.apple.DocumentsApp`) so „On My iPhone" exists.
2. Its folder is the app group whose `MCMMetadataIdentifier` (`plutil -extract MCMMetadataIdentifier raw <group>/.com.apple.mobile_container_manager.metadata.plist`) is `group.com.apple.FileProvider.LocalStorage`, under `~/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Shared/AppGroup/`. Write two made-up CSVs into its `File Provider Storage` folder.
3. A „Choose File" tap opens a menu (Fotomediathek, Datei auswählen); the picker starts in Recents, so tap Browse.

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

Run against the stub. Spec IDs: `docs/spec/browse.md` and `docs/spec/widget.md`.

| Check | Steps | Expect |
|---|---|---|
| AB-1 | `curl http://127.0.0.1:<port>/__logout`, then a fresh install, launch (QA saw the App still signed in after an uninstall and a new install on a simulator that had signed in before; the cause is unknown) | The login screen alone (no tab bar), Steuern's login page; Anmelden; the tab bar with the Übersicht, no `/session/new` in any tab (stub log), the other tabs preloaded signed in |
| AB-2 | Terminate, launch | Übersicht, no login |
| AB-17 | Signed in: `curl http://127.0.0.1:<port>/__logout`, then pull to refresh (or switch tabs and reload) | The login screen replaces the tab bar once; the stub's log shows no `/session/new` request from a tab after it. Wrong password („falsch") stays on the login page. Sign in: every tab starts fresh and signed in |
| AB-3 | Tap Jahre, Finanzamt, Übersicht | Three tabs, each keeps its page |
| AB-3 (read) | Signed in, open Jahre; `curl 'http://127.0.0.1:<port>/__tabs?belege=1'`; pull to refresh | A fourth tab „Belege" (`doc.text`); Jahre still selected on its page |
| AB-3 (stored) | With Belege read: terminate, stop the stub (TaskStop), launch | Four tabs and „Keine Verbindung": the list came from the store, not a page. Then restart the stub on the build's port (`bin/stub-server <port>`): „Erneut versuchen" opens the Übersicht, still signed in (the stub keeps its sign-ins) |
| AB-3 (gone) | Jahre › „Notiz"; `curl 'http://127.0.0.1:<port>/__tabs?belege=0'`; tap Übersicht, pull to refresh; tap Jahre | Three tabs; Jahre still shows „Notiz" with its back button |
| AB-3 (Duo) | `bin/simulator create "iPhone Duo"`; it starts folded (outer display, 466x678 points, side bar too). Unfold: `python3 bin/mcp.py mobile_fold_device '{"posture":"open"}'` (inner display 669x951 points held upright; it opens held sideways, drawn 951x669. While it is open `mobile_set_orientation`'s names are swapped: `'{"orientation":"landscape"}'` holds it upright, `portrait` sideways). Signed in; `curl 'http://127.0.0.1:<port>/__tabs?order=/neu,/,/jahre'`; pull to refresh. Screenshot: `xcrun simctl io <udid> screenshot --display=1 --type=png <file>` folded, `--display=3` unfolded (each is black in the other state; mobile-mcp's comes back blank after `mobile_set_orientation`). Unfolded, tap each tab by name: `python3 bin/mcp.py tap '{"label": "Jahre"}'` | Neu, Übersicht, Jahre, each in its own place, Übersicht highlighted; tapping each opens its page. `mobile_list_elements_on_screen` alone shows the bug: without the fix (iOS 27.3, no `isTabBarHidden` in `update`) two of the three tabs have the same `at=` position, and two icons are drawn on top of each other with the third place empty. Also `__tabs?order=/archiv,/neu,/jahre` (one tab gone, a new one in front): every tab in its own place, the new one selected. On an iPhone only a side bar is hidden during the change, so a page scrolled to its end stays where it is. Then `__tabs?belege=0` |
| AB-4 | Übersicht › „Zum Finanzamt" | Finanzamt tab selected; no page pushed on the Übersicht |
| AB-6 | Finanzamt › „Neue Buchung" › Speichern | Sheet opens; it closes, Finanzamt shows „Gespeichert." |
| AB-6 (422) | „Neue Buchung", fill „fehler", Speichern | Sheet stays with „Fehler: bitte prüfen." |
| iPad (ADR 0004) | iPad, portrait and landscape: sign in, Jahre › Notiz, then Jahre › 2026 and Widget-Zugang | Tabs at the top, title at the leading edge, a pushed page's back button next to it, the Jahr sheet and Widget-Zugang as centred panels, a sheet's first line below its bar |
| AB-7 | Finanzamt › „Gebucht" | Same page, „Als gebucht markiert." |
| AB-8 | „Bearbeiten" › „Löschen" | Native alert „Wirklich löschen?" |
| AB-9 | Put two made-up CSVs into the simulator's „On My iPhone" („The Tabellen-Import files (AB-9)"). Jahre › „Tabellen-Import", `tap '{"label": "Choose File", "nth": 1}'` (both fields are called „Choose File"; the second is `"nth": 2`) › „Datei auswählen" › Browse, pick one file per field, „Hochladen" | The document picker opens from each file field and the field shows the file name; the sheet closes and „Import-Ergebnis" shows on the Jahre tab (stub log: `POST /import` 303, `GET /import`). The stub ignores the uploaded files (it redirects whatever is sent) and doesn't play the Probelauf |
| AB-10 | Jahre › „Notiz" › „Andere Seite" (https), then „E-Mail" and „Anrufen" | https: a Safari sheet inside the app (Close, address bar `example.com`). `mailto:` and `tel:`: the simulator has no Mail or Phone app, so nothing opens; the log shows `Failed to open URL mailto:…` (LaunchServices 115), i.e. the app did call `open`: `xcrun simctl spawn "$udid" log show --info --last 5m --predicate 'process == "Steuern" AND eventMessage CONTAINS "Failed to open URL"'` (Setup step 6's `bin/simulator log` doesn't show it: it comes from `com.apple.launchservices`) |
| AB-11 | Open `/kaputt` through a link (or stop the stub) | „Keine Verbindung", „Erneut versuchen" reloads |
| AB-12 | On the Übersicht, `bin/mcp.py mobile_swipe_on_screen` with direction `down` | The page reloads: one more `GET /` in the stub's log |
| AB-13 | Any page | No web nav links; „Abmelden" at the bottom |
| AB-15, FW-8, FW-9, FW-11 | 🔑 on the Übersicht | As „The Widget-Zugang" above |
| FW-1 to FW-6 | Small and medium widget | As `widget.md`; orange „überfällig", cyan Erstattung |
| FW-7 | Widget without a Zugang (`xcrun simctl keychain "$udid" reset`); tap it with the app running, after `simctl terminate`, and on a fresh install | „Widget-Zugang fehlt"; each tap opens the Widget-Zugang sheet, on a cold start after any login. A fresh install offers no widget yet, so open `steuern-app://widget-zugang` with `xcrun simctl openurl` instead |
| FW-7 (3xx) | Stub restarted with `STUB_WIDGET=redirect`; launch the app, press Home | „Widget-Zugang fehlt"; the stub's log shows one `GET /api/v1/widget` 302 |
| FW-13 | Not on the simulator | The simulator has no passcode lock. The Main Operator's device test, `widget.md`, "Device test": a locked iPhone shows the placeholder, not the figures |
| FW-14 | With an answer cached, Home Screen › Edit › Add Widget › search „Steuern" | The gallery's widget shows the made-up sample („1.234,50 €", „3 offen"), not the cached answer |
| FW-12 | Stub restarted with `STUB_WIDGET=down`, or `STUB_WIDGET=html` | Last answer, yellow „… · nicht aktualisiert" |
| FW-2 wide | Stub with `STUB_WIDGET_PAYLOAD` holding six-digit Beträge | The date column stays in place; a wide Betrag shrinks |

## Last run

2026-12-25, iPhone 17 and iPhone Duo, iOS 27.3, Debug build on `bin/stub-server` (the Blueprint's `stub_base.py`), Hotwire Native iOS 1.3.2, with the main-frame check in `TabsMessages` and the side-bar-only `isTabBarHidden`:

- **iPhone 17, scrolled page** (Jahre made 1,500 pt taller by a throwaway copy of the stub, not committed; it refreshed the page by a Turbo morph when the stub's tabs changed, so the scroll position was kept; a swipe to the end, then `__tabs?belege=1`): before the fix the last line moved from y=731 to y=780 (49 pt down, „Abmelden" under the tab bar at y=791); after it, it stayed at y=731.
- **iPhone 17, AB-3 (read, stored, gone) passed** against the new stub. With the main-frame check in, „Belege" still arrived from the page (read). Stored: four tabs and „Keine Verbindung"; after the stub restarted on the same port „Erneut versuchen" opened the Übersicht still signed in. Gone: Jahre kept „Notiz" and its back button.
- **Sign-in:** a restart of the stub on the same port kept the App signed in. After `/__logout` the login screen showed, and again after another restart; one sign-in then opened the Übersicht (stub log: one `POST /session`).
- **iPhone Duo, AB-3 (Duo), folded:** `__tabs?order=/neu,/,/jahre` (Neu, Übersicht, Jahre) and `__tabs?order=/archiv,/neu,/jahre` (Übersicht removed, Archiv in front, selected): every tab at its own `at=` position.
- **iPhone Duo unfolded, held sideways (951x669):** the same two changes passed; tapping Neu, Jahre and Übersicht by name (`bin/mcp.py tap`) opened each.
- **iPad Pro 13-inch (M5), Full Screen Apps, portrait and landscape** (`mobile_set_orientation`, normal names on an iPad): the branch no longer hides the bar there during a tab change (main did). The stub's tab bar changes were triggered by a page load (a link tap); that run's hand-made swipe did not reach the stub, but `bin/mcp.py refresh` does (next bullet). A removal with a new tab in front (portrait: Finanzamt out, Neu in front, the first tab selected since the selected one was gone; landscape: Neu out, Archiv in front, Jahre kept its selection and its „Notiz" page) and a reorder of three (portrait Jahre, Neu, Übersicht; landscape Übersicht, Archiv, Jahre): every tab in its own place, and tapping each by name opened its page.
- **iPhone Duo unfolded, held upright (669x951), QA's run of 2026-12-25** (not mine; I had not found `landscape` holds it upright): open upright, both tab changes and a reorder put every tab in its own place, a tap by name opened all three tabs, and a page scrolled to its end stayed put.
- **Not run:** the Rails check.

Earlier run:

2026-12-24, iPhone Duo (folded, outer display, side bar) and iPhone 17, iOS 27.3, `bin/stub-server`, Debug build, after the `isTabBarHidden` fix in `TabBarController.update`:

- **AB-3 (Duo), folded, three tabs to three** (`__tabs?order=/neu,/,/jahre`, pull to refresh): before the fix two icons were drawn in the first place and the third place stayed empty. After it Neu, Übersicht, Jahre each sit in their own place, Übersicht is highlighted, and tapping Neu opens its page. A launch after the fix shows the bar with Übersicht selected.
- **Unfolded, and four and five tabs:** not run by the Worker. QA's run of 2026-12-24 did them on the unfolded Duo (`bin/cc report qa-iphone-duo-tabs-527a-86e8`): without the fix the overlap shows unfolded; with it 3 reordered, 3 to 4, 4 reordered, 4 to 5 and 5 to 5 with a new one in front draw every tab in its own place, the selected tab kept.
- **AB-3 (read, stored, gone) on the iPhone 17** passed: the ordinary bottom bar still works.

2026-12-23, iPhone 17, iOS 27.3, `bin/stub-server`, Debug build, no app change. AB-9 and AB-10 (https) passed (the first run of either):

- **AB-9:** the picker opened from both file fields and showed the two made-up CSVs; both fields took their file; „Hochladen" closed the sheet and „Import-Ergebnis" showed on the Jahre tab. The stub only redirects, so the Probelauf itself was not run against a local Steuern.
- **AB-10:** https opened in a Safari sheet inside the app. `mailto:` and `tel:` are not checkable here: no Mail or Phone app on the simulator, the app's `open` call failed with LaunchServices 115.

Not checked on the simulator: `mailto:` and `tel:` of AB-10 (they need an iPhone with Mail and Phone).

Earlier runs:

2026-12-21, iPad Pro 13-inch (M5), iOS 27.3, `bin/stub-server`, Debug build after the iPad layout of ADR 0004 (no app change in this run, the previous commit). All passed.

- **Fällig-Widget on an iPad Home Screen** (Windowed Apps; the extension offers `.systemSmall` and `.systemMedium`, `FaelligWidget.swift`):
  - The gallery lists „Fällig" in both sizes with the made-up sample („1.234,50 €", „USt-VA 2026/11") before any answer (FW-14).
  - Both added with the stub's answer: small „2.150,50 €", „4 offen · 1 ohne Betrag", orange „überfällig"; medium three rows, date column in place, orange „überfällig", cyan „–250,00 €" (FW-1 to FW-5).
- **Slide Over and Fill & Arrange half tile beside Safari**, Windowed Apps, each in portrait and landscape; in each the tab bar and the Widget-Zugang sheet (🔑):
  - Slide Over, portrait and landscape (about 375 pt wide): compact layout, tab bar at the bottom with icons, the sheet fills the window below its bar.
  - Half tile, landscape (about 680 pt): top tab bar, title at the leading edge, the sheet a centred panel inside the window.
  - Half tile, portrait (about 510 pt): compact layout, tab bar at the bottom, the sheet fills the window below its bar.
- Full Screen Apps was used only to look for a Dock drag, which mobile-mcp can't make (no press-and-hold).

2026-12-19, iPad Pro 13-inch (M5) and iPhone 17, iOS 27, `bin/stub-server`, after ADR 0004 and the sheet-inset fix. Passed: the iPad row above in portrait and landscape; the Jahr sheet's H1 clear of the sheet's bar on iPad and iPhone (without `contentInsetAdjustmentBehavior = .never`).

2026-12-14 (later), iPhone 17, iOS 27.0, `bin/stub-server`, after the widget was aligned with the Blueprint's pattern (3xx, Content-Type, sample, Keychain group from Info.plist, data-protection entitlement). Passed:
- FW-9 on a fresh install: the paste saved the token with the group read from Info.plist (both built Info.plists hold `G42DG8HWAK.de.grekko.steuern-ios.shared`), and the small widget then showed the stub's answer through the no-redirect session (FW-1, small);
- FW-7 (3xx): `STUB_WIDGET=access` (since renamed `redirect`) after launching the app and pressing Home (AB-16's reload): „Widget-Zugang fehlt". The stub's log shows one `GET /api/v1/widget` 302 and no request to the fake Access host;
- FW-12 with `STUB_WIDGET=html` (a 200 that is not `application/json`): the earlier answer with the yellow „15:58 · nicht aktualisiert";
- FW-14: with the stub's answer cached (2.150,50 €), the widget gallery showed the sample („1.234,50 €", „3 offen", „USt-VA 2030/01", nothing overdue).

Not checked on the simulator: FW-13 (it has no passcode lock; the Main Operator's device test, `widget.md`), and the signed widget's entitlement (the Simulator build drops entitlements; the first device build checks it with `codesign -d --entitlements :- <the .appex>`).

Earlier run, 2026-12-14, after the QA fixes. QA ran AB-4, AB-7, FW-2 and FW-5 (medium) itself on 3c8024f, and they passed.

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
  - FW-13: a locked iPhone, see the table.
- **iPad Pro 13-inch (M5), pull to refresh** (Full Screen Apps, Debug build of `main`, signed in, stub log in a file): `bin/mcp.py refresh` passed on the Übersicht (`/`) and on Jahre (`/jahre`), in portrait and in landscape; each time the stub logged a new `GET` of the page (status 200). The App refreshes on an iPad; the earlier miss was the hand-made swipe. The iPhone 17 and the slow drag weren't needed.
