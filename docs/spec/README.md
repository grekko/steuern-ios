# Specification: Steuern-App v1

The Specification Stage of the `ios-app-pipeline` Blueprint, as the `rails-companion-ios` Blueprint runs it. Audit, Design System, Journeys and Mockups are skipped. The app shows the existing Steuern web UI, so the "screens" below are live pages of steuern.grekko.de. The only Persona is the Main Operator, on their iPhone with iOS 26 or later. Terms: `GLOSSARY.md` here and `~/scm/grekko.steuern/GLOSSARY.md`. Every figure in these files is made up.

## Files

| Journey | File | Prefix |
|---|---|---|
| Anmeldung and browsing the web UI | `browse.md` | `AB` |
| The Fällig-Widget and its Widget-Zugang | `widget.md` | `FW` |

Companion files:
- `decisions.md`: specification decisions and the open questions defaulted to their recommendation.
- `payloads/widget.json`: a made-up `/api/v1/widget` answer for Kit tests and `bin/stub-server`.

A spec nearing 50 KB (`bin/md-size` warns at 48 KB) splits at its headings into parts flat beside it.

Until the server side is live, the app is checked against `bin/stub-server`.

## What the app adds to the web UI

1. **The whole web UI in a Hotwire Native shell** (`browse.md`): Übersicht, Jahre and Finanzamt as three native tabs; every form as a native sheet; the Access and Rails logins inside the app, kept for good.
2. **The Fällig-Widget** (`widget.md`), small and medium, on the Home Screen: what is due up to the Übersicht's „Fällig bis" date, its total, and the next Offene Buchungen with Fälligkeit and Betrag. Overdue ones are marked. It reads `/api/v1/widget` with its own Widget-Zugang from the shared Keychain.

Left out of v1, each defaulted in `decisions.md`:
- push (Steuern has no reminders by its own spec);
- Live Activities (nothing in Steuern runs over minutes or hours);
- Lock Screen widgets and actions;
- iPad.

## Contract with Steuern

The server side belongs to Project "Steuern". It goes there as one Handoff (Blueprint step 4) once this Specification is approved. It builds on Steuern's NAS alignment: ADR 0004 (`internal_api.token`, `Api::BaseController#expected_token`), branch `worktree-bring-steuern-in-line-with-the-7084` until merged.

### 1. Turbo on every page

- Steuern's layout loads no JavaScript today. Hotwire Native reports `pageLoadFailed` on a page without `window.Turbo` (G-HNAV-1), so Turbo Drive has to load in `<head>` with `data-turbo-track: reload`. Steuern picks how: turbo-rails with importmap, or propshaft.
- Every non-GET form ends in a redirect (303 after a DELETE), or in a 422 render on error, never a 200 render.
  - Today `TabellenImportsController#create` renders `show` with 200. It needs a redirect to a result page, or another answer Turbo accepts.
- The two delete buttons keep asking first. Their inline `onsubmit: confirm(…)` becomes `data-turbo-confirm`, which the app shows as a native alert.
- Every page has a short `content_for :title`. In the native variant the title has no " · Steuern" suffix, because the native bar shows it.

### 2. The native variant

- `before_action { request.variant = :native if hotwire_native_app? }`.
- The app's user agent starts with `Steuern-App; app-version: <x.y.z>;`.
- In the native variant the layout hides the top navigation's three links, because the native tabs replace them. The „Abmelden" button stays, at the end of `<main>`.
- No other markup changes.

### 3. `GET /native/path_configuration/ios_v1.json`

- Served from a controller, as the `rails-hotwire-native` Blueprint's `files/rails/` does.
- Behind Cloudflare Access like every page. It skips Rails' login, so the shell can fetch it once the Access cookie is there (G-HNAV-9).
- A Rails test pins the JSON.
- The app bundles the same JSON as `App/path-configuration.json`.

```json
{ "settings": {},
  "rules": [
    { "patterns": [".*"], "properties": { "context": "default", "pull_to_refresh_enabled": true } },
    { "patterns": ["/new$", "/edit$"], "properties": { "context": "modal", "pull_to_refresh_enabled": false } } ] }
```

The modal rule covers every form: Neues Jahr, Jahr bearbeiten, Neue Buchung, Buchung bearbeiten, Vorauszahlungsbescheid and Tabellen-Import. A form that saves closes its sheet and refreshes the page behind it. Steuern's redirects already go back to that page, so they should need no change; `bin/stub-server` checks this during Implementation. If a redirect does push a second copy of the page, the fix is turbo-rails' `recede_or_redirect_to`, done in a later Handoff.

### 4. `GET /api/v1/widget`: the Fällig-Widget's data

- **Controller:** `Api::V1::WidgetController`. It answers only `GET` and is read-only.
- **Token:** the controller names its own token, `widget_api.token` in the credentials (`config.x.widget_api.token`), through `expected_token`. This is `rails-nas-app/reference/api.md` rule 6.
  - `internal_api.token` gets 401 here.
  - `widget_api.token` gets 401 on every other API endpoint.
  - 128 hex characters.
- **Access:** behind the existing Service Auth application on `steuern.grekko.de/api` (Steuern ADR 0003). The Main Operator adds the iPhone's own service token, `steuern iphone-widget`, to its policy. The Mac's service token stays the Mac's.
- **Data:** the same `Uebersicht` model as the home page and `/api/v1/uebersicht`, so the widget never shows different figures from the Übersicht. That includes its planning of the coming USt-VA Buchungen (`decisions.md`, open question 1).
- **Logging:** the answer is never logged and Sentry gets no body (ADR 0003, decision 1). The endpoint takes no parameters.

```json
{ "generated_at": "2030-01-15T17:04:00+01:00",
  "bis": "2030-04-15",
  "summe": "2150.5",
  "anzahl": 4,
  "ohne_betrag": 1,
  "naechste": [
    { "id": 7, "art": "ust_va", "art_label": "USt-VA", "zeitraum": "2029/11", "faelligkeit": "2030-01-10", "betrag": "410.0" },
    { "id": 8, "art": "ust_va", "art_label": "USt-VA", "zeitraum": "2029/12", "faelligkeit": "2030-02-10", "betrag": null } ] }
```

- `naechste` holds the first 5 of the Übersicht's Offene Buchungen, in its order (by Fälligkeit). `anzahl` counts all of them.
- `summe` and `ohne_betrag` are the Übersicht's own figures.
- Amounts are exact decimal strings (Steuern ADR 0004); dates are ISO 8601; `generated_at` is in Europe/Berlin.
- 401 without a body for a missing or wrong token, 429 over the rate limit.

### 5. Setup, docs and tests on Steuern's side

- Tests:
  - the widget endpoint's 401 for no token, the internal token and a wrong one, and the 200 shape;
  - the widget token's 401 on another endpoint;
  - the path configuration's JSON;
  - every page answers 200 with the Hotwire Native user agent (`native_test.rb`).
- `docs/api.md` names the Mac's Keychain item `steuern-widget-api-token` and the dashboard name of the iPhone's service token (`steuern iphone-widget`), never a value (`rails-nas-app/reference/api.md`, Setup).
- Steuern's `CLAUDE.md` and `docs/spec.md` both say "No Hotwire Native app is planned". Both change to name the Steuern-App and this repo. Changing that `CLAUDE.md` line is the Main Operator's to approve: it comes with this Specification's approval.
- An ADR for Turbo and the native app, and the glossary term Steuern-App, pointing here.

### What the app sends and expects

- **The web view:** the app's user agent and Steuern's own session cookie, kept for good (`cookies.signed.permanent`), plus Access's `CF_Authorization`. No `/native/*` writes, no device registration, no push payloads.
- **The widget:** only `GET /api/v1/widget` with `Authorization: Bearer <widget_api.token>`, `CF-Access-Client-Id` and `CF-Access-Client-Secret`.

## Open questions

All five are defaulted to their recommendation in `decisions.md`, "Open questions".

## Copy awaiting approval

German, in the app's String Catalog. Strings the web UI already uses (Übersicht, Jahre, Finanzamt, Betrag offen) keep the web's wording.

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
| Widget-Zugang sheet | `widgetzugang.hint` | Kopiere auf dem Mac den Widget-Token, beim ersten Mal mit Client ID und Client Secret, und setze ihn hier ein. |
| Widget-Zugang sheet | `widgetzugang.stand.da` | Zugang ist gespeichert. |
| Widget-Zugang sheet | `widgetzugang.stand.fehlt` | Noch kein Zugang gespeichert. |
| Widget-Zugang sheet | `widgetzugang.gespeichert` | Gespeichert. |
| Widget-Zugang sheet | `widgetzugang.ungueltig` | Erwartet: eine Zeile oder drei Zeilen. Nichts gespeichert. |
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
