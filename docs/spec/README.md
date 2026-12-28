# Specification: Steuern-App v1

The Specification Stage of the `ios-app-pipeline` Blueprint, as the `rails-companion-ios` Blueprint runs it. Audit, Design System, Journeys and Mockups are skipped. The app shows the existing Steuern web UI, so the "screens" below are live pages of steuern.grekko.de. The only Persona is the Main Operator, on their iPhone with iOS 26 or later. Terms: `GLOSSARY.md` here and `~/scm/grekko.steuern/GLOSSARY.md`. Every figure in these files is made up.

## Files

| Journey | File | Prefix |
|---|---|---|
| Anmeldung and browsing the web UI | `browse.md` | `AB` |
| The Fällig-Widget and its Widget-Zugang | `widget.md` | `FW` |

Companion files:
- `decisions.md`: specification decisions and the open questions defaulted to their recommendation.
- `approved-copy-2026-12-13.md`: the native strings approved with the Specification and later.
- `payloads/widget.json`: a made-up `/api/v1/widget` answer for Kit tests and `bin/stub-server`.

A spec nearing 50 KB (`bin/md-size` warns at 48 KB) splits at its headings into parts flat beside it.

## What the app adds to the web UI

1. **The whole web UI in a Hotwire Native shell** (`browse.md`): the top navigation's pages (Übersicht, Jahre, Finanzamt) as native tabs read from the page (ADR 0003); every form as a native sheet; Steuern's own login on a native login screen, kept for good (ADR 0005).
2. **The Fällig-Widget** (`widget.md`), small and medium, on the Home Screen: what is due up to the Übersicht's „Fällig bis" date, its total, and the next Offene Buchungen with Fälligkeit and Betrag. Overdue ones are marked. It reads `/api/v1/widget` with its own Widget-Zugang from the shared Keychain. On a locked iPhone it shows a placeholder, not the figures.

Left out of v1, each defaulted in `decisions.md`:
- push (Steuern has no reminders by its own spec);
- Live Activities (nothing in Steuern runs over minutes or hours);
- Lock Screen widgets and actions;
- ~~iPad~~ (added by ADR 0004).

## Contract with Steuern

The server side belongs to Project "Steuern" and is handed over as a Handoff. The app is built and checked against this contract with `bin/stub-server`, so no real figures are involved.

### 1. Turbo on every page

- Hotwire Native reports `pageLoadFailed` on a page without `window.Turbo` (G-HNAV-1), so Turbo Drive loads in `<head>` with `data-turbo-track: reload`.
- Every non-GET form ends in a redirect (303 after a DELETE), or in a 422 render on error, never a 200 render.
  - Submitting `/import` redirects to a result page (`/import/ergebnis/:id`) rather than rendering 200.
- Delete actions confirm through `data-turbo-confirm`, which the app shows as a native alert.
- Every page has a short `<title>`. In the native variant the title has no " · Steuern" suffix, because the native bar shows it.

### 2. The native variant

- The app's user agent starts with `Steuern-App; app-version: <x.y.z>;`.
- The top navigation is a `nav.main` whose direct `a` children are its pages (today Übersicht `/`, Jahre `/jahre`, Finanzamt `/finanzamt`), on every signed-in page. The app reads these links and makes them its tabs (ADR 0003).
- In the native variant the layout keeps `nav.main` in the page, hidden, because the native tabs replace it. The „Abmelden" button stays, at the end of `<main>`.
- No other markup changes.

### 3. `GET /native/path_configuration/ios_v1.json`

- Accessible before sign-in too, so the shell can fetch it at launch; the app loads it again after the first signed-in page (G-HNAV-9).
- The app bundles the same JSON as `App/path-configuration.json`.

```json
{ "settings": {},
  "rules": [
    { "patterns": [".*"], "properties": { "context": "default", "pull_to_refresh_enabled": true } },
    { "patterns": ["/new$", "/edit$"], "properties": { "context": "modal", "pull_to_refresh_enabled": false } },
    { "patterns": ["^/session"], "properties": { "context": "default", "pull_to_refresh_enabled": false } } ] }
```

Later rules win. The last rule keeps Steuern's login (`/session/new`) out of a sheet (`decisions.md`, correction 1).

The modal rule covers every form: Neues Jahr, Jahr bearbeiten, Neue Buchung, Neue Buchung from a payment (`/finanzamt/sync/:zahlung/new`), Buchung bearbeiten, Einnahme (`/einnahmen/new`, `/einnahmen/:id/edit`), Vorauszahlungsbescheid and Tabellen-Import.

- **A form that saves closes its sheet and refreshes the page behind it.** Creating, updating or deleting a Jahr, creating, updating or deleting a Buchung, creating, updating or deleting an Einnahme, and saving a Vorauszahlungsbescheid set `flash[:notice]` and answer with `refresh_or_redirect_to` (redirecting native requests to `/refresh_historical_location` so Hotwire Native closes the sheet and reloads the page behind with the notice; browsers keep their normal redirect).
- A 422 render on a validation error stays in the sheet.
- These actions keep a plain redirect:
  - signing in (`/session`): the login isn't a sheet (the `^/session` rule);
  - submitting the import (`/import`): its redirect goes to the result page `/import/ergebnis/:id`, which Hotwire Native pushes onto the tab the sheet was opened from, Jahre or Finanzamt, after closing the sheet (AB-9);
  - marking a Buchung as booked (`…/gebucht`, with the date `gebucht_am`): it posts from a list, not from a sheet, and goes back to the page it came from, Finanzamt or the Übersicht, with a notice or an alert (AB-7);
  - „Sync" (`POST /finanzamt/sync`) and „Übernehmen" (`POST /finanzamt/sync/annehmen`): both go to the Sync page `/finanzamt/sync`, or to `/finanzamt` with an alert when Money fails (AB-18).

### 4. `GET /api/v1/widget`: the Fällig-Widget's data

- **Method & parameters:** read-only `GET`, no query parameters.
- **Auth:** `Authorization: Bearer <widget token>`, using a dedicated widget bearer token (ADR 0002). Returns `401` without a body for a missing or wrong token, and `429` over the rate limit.
- **Response:** `200` with `Content-Type: application/json` (charset optional), and never a redirect. The widget follows no redirect and treats any `3xx` as missing/invalid access (ADR 0002).
- **Data:** matches the Übersicht (including planning of the coming USt-VA Buchungen, `decisions.md` open question 1). The response body is never logged.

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
- Amounts are exact decimal strings; dates are ISO 8601; `generated_at` is in Europe/Berlin.

### What the app sends and expects

- **The web view:** the app's user agent and Steuern's own permanent session cookie. No `/native/*` writes, no device registration, no push payloads.
- **The widget:** only `GET /api/v1/widget` with `Authorization: Bearer <widget token>`. No CF-Access headers.
  - `401`, `403` and any `3xx` (no API answer: a redirect to a login page) show „Widget-Zugang fehlt". The widget follows no redirect.
  - Only `application/json` counts as Steuern's answer: a `3xx`, an HTML page or another content type never reaches the widget as data.

## Open questions

All five are defaulted to their recommendation in `decisions.md`, "Open questions".
