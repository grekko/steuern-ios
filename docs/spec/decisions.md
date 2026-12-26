# Specification decisions: Steuern-App v1

Part of `docs/spec/README.md`.

Specification approved by the Main Operator on 2026-12-13 as written, with its defaulted questions and copy. The approval also covers changing "No Hotwire Native app is planned" in Steuern's `CLAUDE.md` and `docs/spec.md`.

## Decisions

1. **Hotwire Native iOS, latest release via SPM**, pinned exactly. Checked at the start of Implementation on GitHub `hotwired/hotwire-native-ios`.
2. **Targets:**
   - the app `de.grekko.steuern-ios`, display name "Steuern", iPhone and iPad (`TARGETED_DEVICE_FAMILY 1,2`, ADR 0004);
   - one WidgetKit extension `de.grekko.steuern-ios.FaelligWidget`, folder `FaelligWidget/`.
3. **`Packages/SteuernKit`** holds everything that is not UIKit, WebKit or WidgetKit glue, test-first:
   - which tab a path belongs to;
   - the widget's request, answer classification, formatting and overdue rule;
   - parsing the pasted Widget-Zugang;
4. **Tabs:** ~~three fixed native tabs (`HotwireTabBarController`), not read from the page.~~ Superseded on 2026-12-16 by ADR 0003: the tabs are read from Steuern's top navigation, as in the Depot-App.
5. **Debug only:**
   - base URL from `defaults write de.grekko.steuern-ios baseURL …`;
   - the widget's base URL from the build setting `STEUERN_BASE_URL`;
   - `bin/stub-server` (Python stdlib), which plays steuern.grekko.de: Turbo pages with made-up figures, Steuern's login, the path configuration and `/api/v1/widget`.
6. **Build number** `git rev-list --count HEAD`, version 1.0. `ITSAppUsesNonExemptEncryption NO`.
7. **App icon:** a simple Icon Composer icon (`App/AppIcon.icon`): a white „§" on a dark blue gradient. The Main Operator may ask for another.
8. **No analytics and no crash reporting** beyond TestFlight's.
9. **No push entitlement** in v1 (open question 2): no `aps-environment`, and no APNs key for Steuern.

## Open questions, defaulted to the recommendation

1. **Does `/api/v1/widget` plan the coming USt-VA Buchungen, as the Übersicht does?** Default: yes. It uses the same `Uebersicht` model, so the widget and the Übersicht always agree.
   - The planning only creates the empty USt-VA rows the next page visit would create anyway, so the widget token changes nothing the Main Operator entered.
   - The alternative is a pure read that skips the planning. Its cost: until a page is opened, the widget can miss a USt-VA due in the window.
2. **Push (a reminder some days before a Fälligkeit, or for a USt-VA still without a Betrag)?** Not in v1. Steuern's own spec has "No reminders or e-mails: the Finanzamt debits by direct debit; the Übersicht shows what is coming". The widget covers that.
3. **Live Activities?** None. Nothing in Steuern runs over minutes or hours.
4. **Lock Screen widget (`accessoryRectangular`: the next Fälligkeit) or Lock Screen actions?** Not in v1. The amounts would sit on the Lock Screen, and there is no action worth a Face ID prompt there. Adding it later is a small change to the same widget.
5. **iPad?** ~~Not in v1.~~ Added on 2026-12-19 by ADR 0004.

## Corrections during Implementation

1. **Path configuration: the `^/session` rule is back** (2026-12-13). The approved contract's section 3 had only the `.*` and the `/new$`/`/edit$` rules. Under them, `/session/new` matched `/new$`, so Steuern's login would have opened as a sheet. That contradicts `browse.md` AB-1 and AB-13, which the Main Operator approved. The last rule now keeps every `/session` page in its tab. This restores the approved behaviour and changes nothing else.
2. **AB-4 also covers a link to the tab the page is in.** Take „Jahre" on the import result when the import sheet was opened from Jahre. Before this correction, the Kit kept the link in the tab, so the Jahre page was pushed onto the sheet's stack. Now any link to a tab's own page shows that tab at its root page, reloaded: the sheet closes, a pushed page goes, and a login page is replaced. That is what AB-4 says. The same rule takes the Übersicht's place after Steuern's login, instead of pushing it over the login page.
3. **Forms in a sheet answer with `refresh_or_redirect_to`** (2026-12-13, contract section 3). On the simulator, a saved form's sheet closed and its page reloaded, but „Gespeichert." was missing. The sheet's web view had fetched the redirect target, which used up the flash. `browse.md` AB-6 asks for the notice. turbo-rails' `refresh_or_redirect_to` sends the app to `/refresh_historical_location`, whose action never reads the flash, so the page behind shows the notice. This is the `rails-hotwire-native` Blueprint's default for sheets. The spec's earlier line „they should need no change" was wrong.
4. **The small widget gives the first Buchung's date its own line** (2026-12-13, FW-1, FW-3). On the simulator, the single line „USt-VA 2029/11 · überfällig" was cut to „… · übe…". „überfällig" is the second signal next to the orange (AGENTS.md, Colour), so it may never be cut. The small widget had room for a fifth line, so the label may still be cut and the date line never is.

5. **A form's redirect to a tab's own page keeps its message** (2026-12-25, AB-4, AB-18). When Money failed during „Übernehmen", the redirect from the pushed Sync page to `/finanzamt` switched to the tab's page by loading it again (correction 2), and the redirect had already used up the alert. The app now shows the page the redirect fetched. A link still reloads the tab's page. This is a bug fix that restores Steuern's message, decided by the Orchestrator on 2026-12-25; the Main Operator's approval of corrections 1–4 below doesn't cover it.
6. **Going back after a form shows the page as it is now** (2026-12-25, AB-18). After „Sync", going back showed Finanzamt from before it: a Buchung Sync had just marked as paid still stood under „Offen". Turbo drops its page snapshots when a form is sent, but Hotwire Native's `VisitOptions` lose Turbo's `shouldCacheSnapshot: false`, so the page left behind was stored again as the form's result was pushed over it. A Tabellen-Import's result did the same to Jahre and Finanzamt. The page that shows a form's result (its visit carries the response the redirect fetched) now marks its own tab's snapshots stale (Hotwire's `markSnapshotCacheAsStale`), once, after it has rendered; marked when the form finishes, the push itself would use the mark up. The mark belongs to the page, not to the app's last form, so a form sent in another tab meanwhile changes nothing. The other tabs kept their old page until correction 7. This is a bug fix, decided by the Orchestrator on 2026-12-25; the Main Operator hasn't approved it, and their approval of corrections 1–4 below doesn't cover it.
7. **After a form in one tab, each other tab loads its page again when it is next opened** (AB-3). Decided by the Main Operator on 2026-12-26 (Needs you entry y957), over keeping it as it was: after „Gebucht" on Finanzamt, the Übersicht still listed that Buchung with its „Gebucht" button until a pull to refresh. How it works, and what follows from it:
   - A page script (`FormsScript`) reports when Turbo starts and ends a form; its web view says which tab sent it. Hotwire's `formSubmissionDidStart` and `formSubmissionDidFinish` don't, and forms can run in two tabs at once (Sync takes a while). SteuernKit's `StaleTabs` holds the tabs to reload.
   - The reload is a full page load of the page the tab shows. It also empties Turbo's snapshots, so going back loads anew. Hotwire's `markContentAsStale` doesn't work here: a page ignores its appearing when only the tab changes. The page starts at its top.
   - A form Steuern refuses (a validation error) reloads the other tabs too. Avoiding it isn't worth the code.
   - „Keine Verbindung" from an earlier failed load goes away before the reload, as with „Erneut versuchen"; if the page fails again, it shows again.
   - A tab whose own form still runs isn't reloaded when it is opened, because that would drop the form's result. It reloads the next time after that.
   - When another tab sends a form while Sync runs, the Sync page reloads too once it is opened, so „Sync fertig: …" is gone by then. What Sync filled in still stands under „Gerade eingetragen".

The Main Operator approved the Implementation with corrections 1–4 on 2026-12-14.

The Main Operator approved the new string `widgetzugang.keychain` as written on 2026-12-14 („Nicht gespeichert, der Schlüsselbund hat abgelehnt. Bitte noch einmal einsetzen."); it is in `approved-copy-2026-12-13.md`.

## The widget bypasses Access (2026-12-14)

The Main Operator decided on 2026-12-14 that the Fällig-Widget no longer sends a Cloudflare Access service token. They asked for it to be simpler, with a bypass for the widget and a plain bearer token. The decision and its trade-off are in ADR 0002. What changed:
- Access gets a Bypass policy for exactly `steuern.grekko.de/api/v1/widget`. Every other `/api` path stays behind Service Auth.
- The widget sends only `Authorization: Bearer <widget_api.token>`.
- The Widget-Zugang is the token alone, pasted as one line.
  - FW-9 now covers that one line.
  - FW-10, the token-only paste next to a kept service token, is dropped.
  - FW-11 refuses anything else.
- The app deletes the two old `cf-access-client-*` Keychain accounts at every launch.
- `widgetzugang.hint` and `widgetzugang.ungueltig` change; the Main Operator approved the new texts on 2026-12-14 (`approved-copy-2026-12-13.md`).
- The setup no longer has a Cloudflare step for the iPhone. The `steuern iphone-widget` service token is no longer needed.
