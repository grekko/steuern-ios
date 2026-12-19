# Sign in on Steuern's own login page

*(Supersedes the two-step Anmeldung of `docs/spec/browse.md`: the Cloudflare Access login, then Steuern's own login in a tab. Same decision as depot-ios ADR 0011.)*

Cloudflare Access is gone from steuern.grekko.de (Steuern ADR 0006): Steuern's own Rails login is the only gate. A page load without its session cookie answers `302` to `/session/new`. The app used to know only the Access login, so it rendered `/session/new` inside a tab like any page and preloaded the other tabs, which each landed on their own login page: one sign-in per tab.

The app now signs in on that page, in a plain `WKWebView` on the default data store that fills the screen before any tab exists (`LoginViewController`, the window's root). It is done at the first Steuern page that isn't `/session/new`: Turbo submits the form with a fetch and moves the URL by itself, so the web view's URL is watched, not only its navigations. A wrong password stays on the login page. The session cookie, which WebKit keeps in that data store, carries the login for every tab (they share the default data store); the app never sees the password.

A page that Steuern redirects to the login page during use (a cold boot, a Turbo visit after the session ended) renders like any other page, so the app asks it: SteuernKit's `Landing` calls a landed `/session` page (`/session` and everything under `/session/`, `LinkPolicy.isLogin`) "login", not "signed in". `AppRouter.pageRendered`, called from `PageViewController.visitableDidRender` with the web view's landed URL, then brings the Anmeldung back (Hotwire's own finish callback gets the URL it asked for, not the landed one, so it can't see the redirect); only for a page of the current tab bar, so a late render from a replaced tab bar or a closed sheet can't, and the page counts as no sign-in: no preloading (ADR 0003) and no held widget tap. `LinkPolicy` sends those paths to `.login`, so a visit Hotwire does propose for it becomes the login screen too. After the sign-in every tab starts fresh and the rest preload as before.

We rejected showing the login page inside a tab and swapping the tab's root: preloading and the held widget taps would each need a "not the login page" exception, and every other tab would need its own reload after the sign-in. A screen shown before the tabs exist keeps those rules as they were.

This deletes all Access code in the app: `AccessLoginViewController`, the `.accessLogin` route, the Access hosts and `jwtExpiry` in `LinkPolicy`, the `CF_Authorization` cookie kept with its JWT's `exp`, the debug Access override and the stub's fake Access. The widget never used the session (the bearer token alone, ADR 0002) and still treats any 3xx as „Widget-Zugang fehlt".

Not done here: AutoFill through `webcredentials:steuern.grekko.de` needs Steuern to serve an `apple-app-site-association` file and the app an Associated Domains entitlement. It is a Handoff to "Steuern" if wanted.
