# Journey: Anmeldung and browsing the web UI

Persona: the Main Operator, on their iPhone with iOS 26 or later.

Screens:
- the live pages of steuern.grekko.de: Übersicht `/`, Jahre `/jahre`, Finanzamt `/finanzamt`, and their forms;
- Steuern's own login `/session/new`, on the native Anmeldung screen;
- the native Widget-Zugang sheet (`widget.md`).

## Behaviour

The app opens on the Übersicht in a Hotwire Native web view. The first time, Steuern's own login page (`/session/new`) shows first, in a plain web view on the default data store that fills the window before any tab exists (ADR 0005). All tabs share its session cookie, so there is one sign-in, not one per tab.

After that, Steuern's permanent session cookie keeps the app signed in. Every page and form works as in Safari.

Native tabs replace the web's top navigation, one per link of it, read from the page (ADR 0003): today Übersicht, Jahre and Finanzamt. Every form opens as a sheet. There is no push, so the app asks for no permission.

## States

- **First launch:** the Anmeldung, then the tab bar with the Übersicht.
- **Signed in:** the tab bar with Übersicht selected. The page's `<title>` is the bar's title. The web's nav links are hidden in the app; its „Abmelden" button sits at the end of each page.
- **Steuern session gone** (Abmelden, or a session deleted on the server): the Anmeldung replaces the tab bar, once; after the sign-in every tab starts fresh (AB-17).
- **Offline or server down:** the connection error screen with „Erneut versuchen".

## Acceptance criteria

- **AB-1** Given a fresh install, when the Main Operator opens the app, then Steuern's login page shows alone in the window, with no tab bar. It is done at the first Steuern page that isn't `/session/new` (the web view's URL is watched: Turbo submits the form with a fetch). Then the tab bar starts, every tab signed in, and no tab shows `/session/new`. A wrong password stays on the login page.
- **AB-2** Given the Main Operator signed in, when they quit and reopen the app, then the Übersicht shows with no login.
  - The app stores no password, and no Keychain item for the web login.
- **AB-3** Given the app signed in, then a native tab bar shows one tab per direct link of Steuern's top navigation (`nav.main > a`), with the link's text and in its order (ADR 0003). Today that is Übersicht (`/`), Jahre (`/jahre`) and Finanzamt (`/finanzamt`), with SF Symbols `list.bullet.rectangle`, `calendar` and `building.columns`; any other tab gets `doc.text`.
  - The last list read is stored: the tab bar is complete at launch, before any page. A fresh install starts from those three.
  - A page with a different list rebuilds the tab bar. A new top page in Steuern becomes a tab without an app release. A tab that stays keeps its page and stays selected.
  - Each tab keeps its own page: switching back shows it where it was, without a request.
  - After a form was sent in one tab, each other tab loads its page again, once, the next time it is opened (`decisions.md`, correction 7). It is the page the tab shows, not the tab's first page: its back button stays, and going back in it loads the page behind anew too. Nothing loads in the background when the form is sent, and the tab that sent it keeps its page and its notice.
  - Only the selected tab loads at launch. The others load one at a time once a signed-in page has rendered, so a first tap shows them right away.
- **AB-4** Given a page, when they tap a link to a tab's page („Zum Finanzamt" on the Übersicht; „Jahre" or „Finanzamt" on the Tabellen-Import result), then the app switches to that tab. That tab's page reloads; no page is pushed onto another tab. A form that redirects to a tab's page (Sync's „Übernehmen" when Money fails) shows the page its redirect fetched, with its message.
- **AB-5** Given a page, when they tap a link to another page of the same tab, then it is pushed with a back button. The bar's title becomes the new page's `<title>`.
- **AB-6** Given a link to a form (`…/new` or `…/edit`: Neues Jahr, a Jahr in the table, Neue Buchung, also from a payment on the Sync page, Bearbeiten, Vorauszahlungsbescheid, Tabellen-Import, Neue Einnahme, Einnahme bearbeiten), when tapped, then the form opens as a native sheet with the large detent and no pull to refresh.
  - The form saves: the sheet closes and the page behind reloads with the flash notice.
  - The form fails validation (422): the sheet stays and shows the errors.
  - A swipe down closes the sheet without saving.
  - „Zurück" in a form closes the sheet.
- **AB-7** Given „Gebucht" on an Offene Buchung, on Finanzamt or the Übersicht, when they pick a date (today is filled in, the iOS date picker opens) and tap it, then the page they are on updates in place with its notice and no new screen. A refused date or a Buchung that is gebucht already shows Steuern's alert in the same place. A spinner shows while the submit runs.
- **AB-8** Given „Jahr löschen", „Buchung löschen" or „Einnahme löschen", when tapped, then a native alert asks first (Steuern's `data-turbo-confirm` text). Only „OK" deletes.
- **AB-9** Given the Tabellen-Import sheet, when they pick the two CSV files, then the iOS document picker opens from the file fields. The upload and the Probelauf work as in Safari, and the result page is pushed onto the tab the sheet was opened from (Jahre and Finanzamt link it).
- **AB-10** Given a link to another host (if any page has one), when tapped, then it opens in a Safari sheet inside the app (`SFSafariViewController`). `mailto:` and `tel:` open their system app.
- **AB-11** Given no network, when the app opens, then the connection error screen shows `error.offline.title`, `error.offline.body` and `error.retry`; `error.retry` reloads.
- **AB-12** Given a tab's page, when they pull down, then it reloads.
- **AB-13** Given any page in the app, then its user agent starts with `Steuern-App; app-version: <version>;`. Steuern hides its nav links for it, keeping `nav.main` in the page for AB-3. „Abmelden" still works, and Steuern's login page follows.
- **AB-14** Given a Debug build with `baseURL` set in defaults, then the app uses that server. A Release build always uses `https://steuern.grekko.de` and has no such code.
- **AB-15** Given the Übersicht tab, then its bar has a button (SF Symbol `key`, VoiceOver `widgetzugang.button`) that opens the Widget-Zugang sheet (`widget.md`, FW-8). The other tabs don't have it.
- **AB-16** Given the app goes to the background, then it asks WidgetKit to reload the Fällig-Widget's timelines. A Buchung changed in the app then shows in the widget soon after.
- **AB-17** Given the app in use, when a page lands on `/session/new` (the session ended, or a cold boot without it), then the Anmeldung replaces the tab bar once and covers every tab; the page counts as no sign-in, so nothing preloads and a held widget tap doesn't open. After the sign-in every tab starts fresh and the rest preload as at launch (ADR 0005).
- **AB-18** Given Finanzamt, when they tap „Sync", then the Sync page is pushed with a back button and shows its notice.
  - „Übernehmen" stays on the Sync page with its notice, without a second copy of the page: one back leads to Finanzamt.
  - „Neue Buchung" and „Bearbeiten" there open as sheets (AB-6); saving refreshes the Sync page with the notice. „Bearbeiten" there is `/finanzamt/:id/edit?von=sync`; the path rules ignore the query (`matchQueryStrings = false`), so it is a sheet too. „Zurück" in either sheet, also after a validation error, links to `/finanzamt/sync` (a hidden `von=sync` keeps that), so it closes the sheet and shows Sync, with no second copy of it on the stack: one back still leads to Finanzamt. The same forms opened from Finanzamt itself link „Zurück" to `/finanzamt`.
  - Money fails during „Sync" or „Übernehmen": Finanzamt shows with Steuern's alert.
  - Going back, by button or swipe, after a form was sent loads the page behind anew, so a Buchung Sync filled in stands under „Gebucht". The other tabs: AB-3. The same goes for Jahre and Finanzamt behind a Tabellen-Import's result. With no form sent, the page behind shows at once, at its scroll position.
- **AB-19** Given the Übersicht or Jahre while Steuern has a Projektion, then its figures load by themselves after the page (a Turbo Frame), also in a tab that preloads in the background, and again with every load of the page.
  - „Einnahmen eintragen" pushes the Einnahmen list with a back button. „Neue Einnahme" and „Bearbeiten" there are sheets (AB-6), and „Zu den Jahren" switches to Jahre (AB-4).
  - After an Einnahme was saved or deleted, going back (AB-18) and opening another tab (AB-3) show the new Projektion.
  - Invoicing, where Steuern reads the paid invoices, doesn't answer: the pages open as usual, and the Projektion's box says why there is no estimate.
