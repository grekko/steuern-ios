# Specification: Steuern-App v1

The Specification Stage of the `ios-app-pipeline` Blueprint, as the `rails-companion-ios` Blueprint runs it. Audit, Design System, Journeys and Mockups are skipped. The app shows the existing Steuern web UI, so the "screens" below are live pages of steuern.grekko.de. The only Persona is the Main Operator, on their iPhone with iOS 26 or later. Terms: `GLOSSARY.md` here and `~/scm/grekko.steuern/GLOSSARY.md`. Every figure in these files is made up.

## Files

| Journey | File | Prefix |
|---|---|---|
| Anmeldung and browsing the web UI | `browse.md` | `AB` |
| The Fällig-Widget and its Widget-Zugang | `widget.md` | `FW` |

Companion files:
- `decisions.md`: specification decisions and the open questions defaulted to their recommendation.
- `approved-copy-2026-12-13.md`: the native strings approved with the Specification.
- `payloads/widget.json`: a made-up `/api/v1/widget` answer for Kit tests and `bin/stub-server`.

A spec nearing 50 KB (`bin/md-size` warns at 48 KB) splits at its headings into parts flat beside it.

Until the server side is live, the app is checked against `bin/stub-server`.

## What the app adds to the web UI

1. **The whole web UI in a Hotwire Native shell** (`browse.md`): Übersicht, Jahre and Finanzamt as three native tabs; every form as a native sheet; the Access and Rails logins inside the app, kept for good.
2. **The Fällig-Widget** (`widget.md`), small and medium, on the Home Screen: what is due up to the Übersicht's „Fällig bis" date, its total, and the next Offene Buchungen with Fälligkeit and Betrag. Overdue ones are marked. It reads `/api/v1/widget` with its own Widget-Zugang from the shared Keychain. On a locked iPhone it shows a placeholder, not the figures.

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
    { "patterns": ["/new$", "/edit$"], "properties": { "context": "modal", "pull_to_refresh_enabled": false } },
    { "patterns": ["^/session"], "properties": { "context": "default", "pull_to_refresh_enabled": false } } ] }
```

Later rules win. The last rule keeps Steuern's login (`/session/new`) in its tab, so `/new$` doesn't open it as a sheet (`decisions.md`, correction 1).

The modal rule covers every form: Neues Jahr, Jahr bearbeiten, Neue Buchung, Buchung bearbeiten, Vorauszahlungsbescheid and Tabellen-Import.

- **A form that saves closes its sheet and refreshes the page behind it.** These actions answer with `flash[:notice] = "…"` followed by `refresh_or_redirect_to <the list they redirect to today>`:
  - `jahre#create`, `jahre#update` and `jahre#destroy`;
  - `buchungen#create`, `buchungen#update` and `buchungen#destroy`;
  - `vorauszahlungsbescheide#create`.

  The 422 render on an error stays as it is. Three actions keep their plain redirect:
  - `sessions#create`: the login isn't a sheet (the `^/session` rule);
  - `tabellen_imports#create`: its redirect goes to the Import-Ergebnis page, which isn't a form. Hotwire Native closes the import sheet and pushes the Import-Ergebnis onto the Jahre tab, with a back button „Jahre" (AB-9). `refresh_or_redirect_to` would close the sheet and reload Jahre instead, and the Probelauf's result would be lost;
  - `buchungen#gebucht`: it posts from the list, not from a sheet (AB-7).

  How and why:
  - With the app's user agent, turbo-rails redirects to `/refresh_historical_location`. Hotwire Native then closes the sheet and reloads the page behind.
  - A browser still gets today's redirect.
  - Why: a plain redirect is fetched by the sheet's own web view, which uses up the flash. The page behind then reloads without its notice (seen on the simulator, `decisions.md`, correction 3).
  - Why `flash[:notice]` is set by hand: turbo-rails' own `notice:` option goes into the URL's query, which the app doesn't show.

### 4. `GET /api/v1/widget`: the Fällig-Widget's data

- **Controller:** `Api::V1::WidgetController`. It answers only `GET` and is read-only.
- **Token:** the controller names its own token, `widget_api.token` in the credentials (`config.x.widget_api.token`), through `expected_token`. This is `rails-nas-app/reference/api.md` rule 6.
  - `internal_api.token` gets 401 here.
  - `widget_api.token` gets 401 on every other API endpoint.
  - 128 hex characters.
- **Access:** a Cloudflare Access Bypass policy for exactly `steuern.grekko.de/api/v1/widget`. Every other `/api` path stays behind the existing Service Auth application (Steuern ADR 0003). The widget sends no service token, and the bearer token below is the only guard. This is the Main Operator's decision of 2026-12-14 (this repo's ADR 0002), and Steuern's ADR 0003 notes it as an exception.
- **Answer on this path:** 200 with `Content-Type: application/json` (Rails adds the charset), and never a redirect (no `force_ssl` redirect, no trailing-slash redirect). The widget follows no redirect and treats any 3xx as the lost Bypass (ADR 0002).
- **Guards in the controller:** they stay as for every Steuern API endpoint:
  - the token check, in constant time;
  - the 429 rate limit, keyed on `request.remote_ip` (`Api::BaseController`, 60 per minute). Behind the Cloudflare tunnel, check that `remote_ip` is the real client IP; if not, key the widget's limit on `CF-Connecting-IP`, so one caller can't hold the widget at 429;
  - 401 without a body;
  - `GET` only;
  - no parameters;
  - no logging of the answer.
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
  - after the deploy, `curl` without CF headers: `/api/v1/widget` answers 401, not a Cloudflare login page, and Access still refuses `/api/v1/uebersicht`;
  - the widget token's 401 on another endpoint;
  - the path configuration's JSON;
  - every page answers 200 with the Hotwire Native user agent (`native_test.rb`).
- `docs/api.md` names the Mac's Keychain item `steuern-widget-api-token`, never a value (`rails-nas-app/reference/api.md`, Setup). It says that Access bypasses `/api/v1/widget`, which the bearer token alone guards.
- Steuern's `CLAUDE.md` and `docs/spec.md` both say "No Hotwire Native app is planned". Both change to name the Steuern-App and this repo. Changing that `CLAUDE.md` line is the Main Operator's to approve: it comes with this Specification's approval.
- An ADR for Turbo and the native app, and the glossary term Steuern-App, pointing here.

### What the app sends and expects

- **The web view:** the app's user agent and Steuern's own session cookie, kept for good (`cookies.signed.permanent`), plus Access's `CF_Authorization`. No `/native/*` writes, no device registration, no push payloads.
- **The widget:** only `GET /api/v1/widget` with `Authorization: Bearer <widget_api.token>`. No CF-Access headers.
  - 401, 403 and any 3xx show „Widget-Zugang fehlt". The widget follows no redirect: a missing bypass makes Access answer with a 302 to its login host, which counts as 403 does.
  - Only `application/json` counts as Steuern's answer: Steuern answers `/api/v1/widget` with that Content-Type, and a 3xx, an HTML page or another type never reaches the widget as data.

## Open questions

All five are defaulted to their recommendation in `decisions.md`, "Open questions".

## Copy awaiting approval

Approved copy: `approved-copy-2026-12-13.md`. ADR 0002 changes two approved strings, because the paste is now one line. The Main Operator approves them at the merge:

| Key | Approved text | New text |
|---|---|---|
| `widgetzugang.hint` | Kopiere auf dem Mac den Widget-Token, beim ersten Mal mit Client ID und Client Secret, und setze ihn hier ein. | Kopiere auf dem Mac den Widget-Token und setze ihn hier ein. |
| `widgetzugang.ungueltig` | Erwartet: eine Zeile oder drei Zeilen. Nichts gespeichert. | Erwartet: eine Zeile, der Widget-Token. Nichts gespeichert. |

Every other string, including `widgetzugang.keychain`, still fits as approved.
