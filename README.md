# Steuern iOS: the Steuern-App

The Main Operator's iPhone app for Steuern (steuern.grekko.de): the whole web UI through Hotwire Native, plus the Fällig-Widget on the Home Screen with the next offene Buchungen. TestFlight only. Specification: `docs/spec/README.md`; terms: `GLOSSARY.md`; decisions: `docs/adr/`; agent rules: `AGENTS.md`.

## Kept deviations from the Blueprint

The Blueprint is `rails-companion-ios`.

- **AGENTS.md has a `### Privacy` section.** Steuern holds the Main Operator's real tax figures, and the Brief forbids writing them anywhere, so the rule sits next to the colour rule for every agent to read.
- **`docs/briefs/` holds the Handoff Brief for Project "Steuern".** It is the server half of the contract. Keeping it in git means it survives the 24-hour cleanup of `tmp/` and stays reviewable until Steuern has done it.
- **The Fällig-Widget has a Debug hook outside `App/Debug/`.** It is in `FaelligWidget/FaelligWidget.swift`, `FaelligProvider.api`. A widget extension can't read the app's `defaults write`, so its Debug base URL comes from the build setting `STEUERN_BASE_URL`. The hook is behind `#if DEBUG`, and `bin/release-gate-list.txt` guards it with a `debug-only` line.

Stage: TestFlight (Specification approved 2026-12-13; Implementation with corrections 1–4 approved 2026-12-14)
