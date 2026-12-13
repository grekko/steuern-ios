Steuern: server side for the Steuern-App (iPhone, Hotwire Native): Turbo on every page, the native variant, the path configuration, and /api/v1/widget

## Why

On 2026-12-13 the Main Operator asked for iOS companion apps for steuern, invoicing and money. On the same day they approved the Steuern-App's Specification (repo `grekko/steuern-ios`, Project "Steuern iOS", `docs/spec/`).

The app shows Steuern's web UI through Hotwire Native and adds the Fällig-Widget, a Home Screen widget with what the Übersicht shows. It is being built in parallel against the contract below, checked against a stub server until this is deployed.

## Agreed with the Main Operator (do not reopen)

The contract is `docs/spec/README.md`, section "Contract with Steuern", in `~/scm/steuern-ios`. Read it whole; the list below is its summary.

- **The Main Operator approved** changing "No Hotwire Native app is planned" in Steuern's `CLAUDE.md` and `docs/spec.md` (2026-12-13, with the Specification). Both should now name the Steuern-App and `~/scm/steuern-ios`.
- **No push, no `/native/devices`, no APNs** in v1. Steuern keeps "No reminders or e-mails".
- **`/api/v1/widget` uses the same `Uebersicht` model** as the home page, including its USt-VA planning (the Specification's open question 1, defaulted to yes). If Steuern sees a reason against it, say so in the Handback; don't change it silently.
- **Builds on the NAS alignment**: Steuern ADR 0004, `internal_api.token` and `Api::BaseController#expected_token`. Land it after or with that branch.

## Work

1. **Turbo Drive on every page**, loaded in `<head>` with `data-turbo-track: reload`. Hotwire Native reports `pageLoadFailed` on a page without `window.Turbo`. How it loads is Steuern's to pick: turbo-rails with importmap, or propshaft.
   - Every non-GET form ends in a redirect (303 after a DELETE), or in a 422 render on error. `TabellenImportsController#create` renders `show` with 200 today and must change. Keep the Probelauf and the result page as they are for the browser.
   - The two delete buttons' inline `onsubmit: confirm(…)` becomes `data-turbo-confirm` with the same text.
   - Every page has a short `content_for :title`. In the native variant the title has no " · Steuern" suffix.
2. **The native variant:** `before_action { request.variant = :native if hotwire_native_app? }` (turbo-rails).
   - The app's user agent starts with `Steuern-App; app-version: <x.y.z>;`.
   - In the native variant the layout hides the top navigation's three links. „Abmelden" stays, at the end of `<main>`.
   - **Forms opened as sheets** (every `new` and `edit` page): each create, update and destroy they post to answers with `flash[:notice] = "…"` and then `refresh_or_redirect_to <the list path it redirects to today>`. The 422 render on an error stays. The browser gets the same redirect as today. Why: the contract's section 3. The `notice:` option of turbo-rails goes into the URL's query, so set the flash by hand. Test both user agents.
3. **`GET /native/path_configuration/ios_v1.json`**, served from a controller.
   - It skips Rails' login, so the app can fetch it before signing in; it stays behind Access like every page.
   - The JSON is the contract's section 3, and a test pins it.
   - The Blueprint's `~/.claude/skills/rails-hotwire-native/files/rails/` has the controller, the routes and `native_test.rb`.
4. **`GET /api/v1/widget`** (contract section 4): `Api::V1::WidgetController`, `GET` only.
   - **Token:** its own `widget_api.token` from the credentials (`config.x.widget_api.token`, through `expected_token`), as `rails-nas-app/reference/api.md` rule 6 says. In tests, a fixed token in `config/environments/test.rb`.
   - **Answer:** `generated_at`, `bis`, `summe`, `anzahl`, `ohne_betrag`, and `naechste` (the first 5 of the Übersicht's Offene Buchungen, each with `id`, `art`, `art_label`, `zeitraum`, `faelligkeit`, `betrag`).
   - **Format:** amounts as exact decimal strings, dates in ISO 8601.
   - **Privacy:** the answer is never logged.
   - The internal token gets 401 here, and the widget token gets 401 everywhere else.
5. **Tests:**
   - every page answers 200 with the Hotwire Native user agent (`native_test.rb`);
   - the path configuration's JSON;
   - the widget endpoint's 401 for no token, the internal token and a wrong one, and its 200 shape;
   - the widget token's 401 on another endpoint;
   - the import's redirect;
   - each sheet form's answer with and without the app's user agent.
6. **Docs:**
   - an ADR for Turbo and the native app;
   - the glossary term Steuern-App, pointing to `~/scm/steuern-ios`;
   - `docs/api.md` names the widget endpoint, the Mac's Keychain item `steuern-widget-api-token`, and the iPhone's service token by its dashboard name, `steuern iphone-widget`, never a value.

## Setup (Main Operator; the values never pass through a chat)

1. In Terminal.app on the Mac, make the widget token and keep the Mac's copy:

   ```bash
   ruby -rsecurerandom -e 'print SecureRandom.hex(64)' | pbcopy
   security add-generic-password -U -s steuern-widget-api-token -a steuern -w
   ```

   Paste the value at the prompt.
2. A Session writes it into Steuern's credentials as `widget_api: token:`, read from that Keychain item without printing it (`rails-nas-app/reference/api.md`, Setup). It runs in Steuern's Home, which has `config/master.key`, through a Command Approval Request. Then deploy.
3. The service token `steuern iphone-widget` and putting the values on the iPhone are steps of Project "Steuern iOS" (its `docs/spec/widget.md`, "Setting the Widget-Zugang"). Not this Handoff.

## Done when

- Merged and deployed to the NAS with `bin/deploy`.
- `widget_api.token` is in the production credentials.
- `curl -s -o /dev/null -w '%{http_code}' -K <(steuern_headers) https://steuern.grekko.de/api/v1/widget` answers 401: the internal token is refused there, which proves the route exists without printing figures.
- The Handback names anything that changed in this contract.
