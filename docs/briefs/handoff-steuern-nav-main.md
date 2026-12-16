Steuern: keep the top navigation in the page for the Steuern-App, as `nav.main`, hidden

## Why

On 2026-12-16 the Main Operator asked for every iOS companion app to take its tabs from the web's top navigation, as the Depot-App does: "I love the way the tabs work and want that all ios apps are using the same technique." The Steuern-App (repo `grekko/steuern-ios`, ADR 0003) now reads the direct links of `nav.main` on every page and makes them its tabs. A new top page in Steuern then becomes a tab without an app release.

Today Steuern's layout leaves the whole `header.topbar` out in the native variant, so there is nothing for the app to read. Until this lands, the app keeps its stored three tabs, so nothing breaks in the meantime.

## What to change

1. The top navigation's `<nav>` gets the class `main`: `nav.main`. Its direct `a` children are the top pages (today Übersicht `/`, Jahre `/jahre`, Finanzamt `/finanzamt`, via `nav_link`). Keep them direct children: the app reads `nav.main > a`, title from `textContent`, path from `href`.
2. In the native variant (`request.variant.native?`), render that `nav.main` too on every signed-in page, but hidden. Keep it in the DOM. Keep it out of the page when signed out, as today.
   - The `hidden` attribute loses to any author `display:` rule, and `.topbar nav { display: flex; }` is one. Keep the native `nav.main` outside `.topbar`, or hide it with a rule that beats every `display:` on it.
   - Check it on a page with the app's user agent: a Rails test sees the markup, not whether it shows.
3. Leave the rest of the native variant as it is: no `header.topbar`, the „Abmelden" button at the end of `<main>`, the title without " · Steuern".

The app reads the nav and nothing else: no new endpoint, no path configuration change. A link in `nav.main` that should not be a tab does not belong there; one that goes elsewhere (another host) is ignored.

## Decided in the Steuern-App (ADR 0003)

- **No new user-agent token.** The Depot-App hides its web bar only for a new token, because its older builds had no native tabs. Every Steuern-App build has native tabs, so the existing native variant (`Steuern-App;` in the user agent, `hotwire_native_app?`) stays the key. Older builds simply don't read the hidden nav.
- **Deploy after the app build** that reads `nav.main` is on TestFlight. Either order is safe, but this one never shows an installed build a list it can't use.

## Done when

- A Rails test pins that a signed-in native request renders `nav.main` with the three links, hidden, and no `header.topbar`, and that a browser request renders it visible as today.
- Deployed to steuern.grekko.de.
