# Steuern iOS: the Steuern-App

The Main Operator's iPhone and iPad app for Steuern (steuern.grekko.de): the whole web UI through Hotwire Native, plus the Fällig-Widget on the Home Screen with the next offene Buchungen. TestFlight only. Specification: `docs/spec/README.md`; terms: `GLOSSARY.md`; decisions: `docs/adr/`; agent rules: `AGENTS.md`.

## Kept deviations from the Blueprint

The Blueprint is `rails-companion-ios`.

- **AGENTS.md has a `### Privacy` section.** Steuern holds the Main Operator's real tax figures, and the Brief forbids writing them anywhere, so the rule sits next to the colour rule for every agent to read.
- **`docs/briefs/` holds the Handoff Brief for Project "Steuern".** It is the server half of the contract. Keeping it in git keeps it reviewable until Steuern has done it.
- **AGENTS.md's Git section states the merge rule itself.** The Blueprint's template has only a pointer to the workflow that is set outside the repo. This repo's builds are numbered by `git rev-list --count HEAD`, so a squash merge would put `main` behind builds on TestFlight: the rule stays in the file, where every agent reads it.
- **The app reloads the widget when it goes to the background** (`docs/spec/browse.md`, AB-16). The Blueprint reloads only after a paste. Here a Buchung changed on a native screen shows in the widget soon after, and the widget's own 30-minute refresh would be slower.
- **Widget code is named after the glossary, not the Blueprint.** `FaelligAPI` (Kit) and `Shared/WidgetZugangStore.swift` do what the Blueprint's `WidgetAPI` and `Shared/WidgetKeychain.swift` do; the Keychain service and account are the Blueprint's. The Widget-Zugang screen opens at `steuern-app://widget-zugang`, not `widget-access`, as the German UI words it.
- **A Kit test names `CF-Access-Client-*`.** The retrofit check for widget tokens finds it: the test asserts the widget request carries neither header (ADR 0002). It is not code that sends them.
- **The Fällig-Widget has a Debug hook outside `App/Debug/`.** It is in `FaelligWidget/FaelligWidget.swift`, `FaelligProvider.api`. A widget extension can't read the app's `defaults write`, so its Debug base URL comes from the build setting `STEUERN_BASE_URL`. The hook is behind `#if DEBUG`, and `bin/release-gate-list.txt` guards it with a `debug-only` line.

Stage: TestFlight (Specification approved 2026-12-13; Implementation with corrections 1–4 approved 2026-12-14)
