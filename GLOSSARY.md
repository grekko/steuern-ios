# Glossary

Terms of the Steuern web app (Jahr, Buchung, Offene Buchung, Fälligkeit, Übersicht, Erstattung, …) mean what `~/scm/grekko.steuern/GLOSSARY.md` says; this file holds only what the app adds. Definitions in English, the UI's German term in bold.

**Steuern-App**:
This iPhone app: the Steuern web UI in a Hotwire Native shell, plus the Fällig-Widget.
_Avoid_: Steuern iOS (the repo and Project name), companion

**Fällig-Widget**:
The Home Screen widget showing what the Übersicht shows: the total due up to its „Fällig bis" date and the next Offene Buchungen with Fälligkeit and Betrag. Reads `/api/v1/widget` with its own tokens (`docs/spec/widget.md`).
_Avoid_: Übersicht-Widget, tax widget

**Widget-Zugang**:
The three secrets the Fällig-Widget sends: Steuern's widget bearer token and the Cloudflare Access service token of this iPhone (Client ID, Client Secret). Kept in the shared Keychain; set on the app's native „Widget-Zugang" screen.
_Avoid_: API key, login
