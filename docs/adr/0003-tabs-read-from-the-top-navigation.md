# 0003: The tabs are read from Steuern's top navigation

Date: 2026-12-16. Status: accepted. Decided by the Main Operator, who asked for every iOS companion app to take its tabs from the web page the way the Depot-App does (Depot-App ADRs 0007, 0009 and 0010): "I love the way the tabs work and want that all ios apps are using the same technique." The Main Operator chose "no fixed last tab". Keeping pages pushed with a back button follows from that choice: the Depot's "every other page in a sheet" came with its ☰ tab. No new user-agent token is the implementer's call, for the Main Operator to confirm.

Supersedes `docs/spec/decisions.md` decision 4 (three fixed tabs, not read from the page).

## Decision

- **The source is `nav.main > a`.** A user script (`TabsScript`) posts the direct links of Steuern's top navigation, title and `href` in the page's order, after every `turbo:load`. A tab is its path (same origin, the query doesn't count) and its title is the web's text. A page without such links changes nothing: the login page, an error page, and every page until Steuern renders `nav.main` in the app.
- **The last list is stored** (UserDefaults, `tabs`), so the tab bar is complete before the first page loads. A fresh install starts from Übersicht, Jahre and Finanzamt, titled from the String Catalog. A different list rebuilds the tab bar. A tab whose path stays keeps its Navigator and its page, and stays selected. When the selected tab is gone, the first one is selected.
- **Symbols stay in the app**, since the page has none. The known paths keep AB-3's symbols; any other tab gets `doc.text`.
- **The other tabs preload one at a time** once a signed-in page has rendered, in tab order. The next one starts when the previous one has rendered or failed, so one broken page doesn't stall the rest. Before this, all of them started at once.
- **No fixed last tab** (the Main Operator's choice, 2026-12-16). The Depot's fixed Status tab carries its ☰ menu, the pages that are no tab's own. Steuern's nav has no ☰ menu: every page is a tab's page, a page pushed in its tab (AB-5), or a form sheet (AB-6). So five web links fit the iPhone bar before iOS's "Mehr" list. That list doesn't show a Navigator's page, and the app doesn't handle it.
- **The web nav hides on the existing token.** In the Depot the bar hides only for a new user-agent token, because older Depot builds had no native tabs and needed the web bar. Every Steuern-App build has native tabs and sends `Steuern-App;` (the native variant). So Steuern keeps `nav.main` in the page for the native variant, hidden, and older builds simply don't read it. No new token.
- **Our own `UITabBarController`.** Hotwire's `HotwireTabBarController.load` makes every Navigator anew, which would drop every tab's page at a rebuild.
- **A stack that isn't on screen closes nothing** (`TabNavigationController`). Hotwire calls `dismiss` on a Navigator's stack at every visit, and UIKit hands the call to whoever presents. A background tab's preload would then close a form sheet, or the Widget-Zugang sheet, over the tab on screen. The Depot-App met the same thing (its ADR 0010).

Kept from the Depot pattern as Steuern already had it: a link to a tab's page switches to that tab (AB-4). Not taken: the Depot's "no push, every other page in a sheet". That rule came with its ☰ menu; Steuern keeps AB-5's pushed pages with a back button.

## Deploy order

The app build goes to TestFlight first, then Steuern's change (`docs/briefs/handoff-steuern-nav-main.md`). Until Steuern renders `nav.main` in the app, the app keeps its stored or initial three tabs. After it, an older build still hides the nav, because the native variant does.

## Rejected

- **Waiting for the first page before showing the tab bar**: the bar would appear or change under the Main Operator's finger at every launch.
- **Keeping the three fixed tabs** (decision 4) as an exception: the Main Operator wants every companion app to work the same way, and the cost is small.
- **A Hotwire bridge component for the links**: it needs JavaScript in Steuern for what a user script reads from the markup that is already there.
