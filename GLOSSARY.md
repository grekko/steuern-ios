# Glossary

Terms of the Steuern web app (Jahr, Buchung, Offene Buchung, Fälligkeit, Übersicht, Erstattung, …) mean what `~/scm/grekko.steuern/GLOSSARY.md` says; this file holds only what the app adds. Definitions in English, the UI's German term in bold.

**Steuern-App**:
This iPhone and iPad app: the Steuern web UI in a Hotwire Native shell, plus the Fällig-Widget.
_Avoid_: Steuern iOS (the repo and Project name), companion

**Fällig-Widget**:
The Home Screen widget showing what the Übersicht shows: the total due up to its „Fällig bis" date and the next Offene Buchungen with Fälligkeit and Betrag. Reads `/api/v1/widget` with its own token (`docs/spec/widget.md`).
_Avoid_: Übersicht-Widget, tax widget

**Anmeldung**:
The Steuern-App's login on Steuern's own login page (`/session/new`, Steuern ADR 0006): one page in a web view that fills the screen before the tabs exist, so all tabs share one session. Afterwards the app holds only Steuern's session cookie, never the password (ADR 0005).
_Avoid_: Login (alone), Sign-in

**Widget-Zugang**:
The secret the Fällig-Widget sends: Steuern's widget bearer token. Kept in the shared Keychain; set on the app's native „Widget-Zugang" screen. Until 2026-12-14 it also held this iPhone's Cloudflare Access service token (ADR 0002).
_Avoid_: API key, login
