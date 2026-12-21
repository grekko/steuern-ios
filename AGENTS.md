# AGENTS.md

This repo builds the iPhone and iPad App Steuern iOS (display name "Steuern"): the Steuern web app's Companion App for the Main Operator, bundle `de.grekko.steuern-ios`, team `G42DG8HWAK`. It wraps the Steuern web app (`~/scm/grekko.steuern`, `https://steuern.grekko.de`, Project "Steuern").

The App follows the `ios-app-pipeline` skill with only these Stages: Specification, Implementation, TestFlight. Audit, Design System, Journeys and Mockups are skipped because it shows the existing web UI. The current Stage is the `Stage:` line in `README.md`. Each Stage ends when the user approves its output; update the `Stage:` line in the same commit as the approval. Built from blueprint `rails-companion-ios`.

- The server side (Turbo on its pages, `/native/*` endpoints, the widget endpoint, path configuration, sending pushes) belongs to the Project "Steuern"; never edit `~/scm/grekko.steuern` from here. Hand each change over as a Handoff to "Steuern"; the contract: the "Contract with Steuern" section of `docs/spec/README.md`.

## Blueprint rules

Shared blueprint rules (Simulators, helpers, Markdown size, Debug-only code): `docs/blueprint-rules.md`. Add App-specific rules as their own lines here.

@docs/blueprint-rules.md

## Layout

`docs/spec/` (Specification; push payloads in `docs/spec/payloads/`), `docs/adr/`, `docs/blueprint-rules.md`, `docs/simulator-checks.md`, `bin/` (helpers), `Packages/SteuernKit`, `App/`, `FaelligWidget/` (the widget extension), `Shared/` (code in the app and the extension), `project.yml`.

- `Steuern.xcodeproj` is git-ignored and generated from `project.yml`. `bin/git-hooks/` regenerates it after every merge, commit and checkout (setup: the header of `bin/git-hooks/xcodegen`). Without the hooks, run `xcodegen generate` yourself.

## Where code goes

- Logic without UIKit, WebKit, WidgetKit or ActivityKit goes in `Packages/SteuernKit`, test-first: `cd Packages/SteuernKit && swift test --disable-sandbox --scratch-path ../../build/kit` (`--disable-sandbox`: SwiftPM's manifest sandbox can't start inside a sandboxed Session, which macOS refuses to nest; `bin/check` passes the same to `xcodebuild` as `'OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox'` and `-IDEPackageSupportDisableManifestSandbox=YES`).
- `App/` is glue only. Debug-only hooks live in `App/Debug/` (files named `Debug*.swift`, excluded from Release) behind `#if DEBUG`; `App/ReleaseHooks.swift` holds their empty Release counterparts.
- Build with `-derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages`.
- Release builds always use `https://steuern.grekko.de`; Debug builds take `xcrun simctl spawn <udid> defaults write de.grekko.steuern-ios baseURL http://localhost:<port>` (never a launch argument).

## Simulators

- Run, stub and drive the App: `docs/simulator-checks.md`. Read the App's output with `xcrun simctl spawn <udid> log show`; `simctl launch --console` panicked this Mac's kernel, so it is never used.

## TestFlight

`bin/deploy` (the Blueprint's, through the shim; what this Project's `cc deploy --project` runs, on its own while Auto Deploy is on for the Project; with it off, by hand only, the Orchestrator running it after each merge) uploads a build when app code changed, sets What to Test from the commit subjects since the previous build, and waits until it is in the internal group: write each commit subject that changes app code as a plain sentence a tester understands. By hand: `bin/testflight` from a clean checkout; it runs `bin/release-gate` on the archive and stops before the upload if a check fails. After a manual `bin/testflight` upload only (`bin/deploy` already set What to Test and waited; running `--notes` after it overwrites its notes), write the build's notes to a file (a bullet list, one line per user-visible change since the previous build, in plain words) and run `bin/testflight-wait --build <number> --notes <file>` in the background; omit `--attach` for this TestFlight-only app.

### Signing the widget's data-protection entitlement

The widget extension carries `com.apple.developer.default-data-protection` = `NSFileProtectionComplete` (`docs/spec/widget.md`, decision 5). A build signed without the matching App ID capability and profile fails at signing. Before the first build with it:

1. Run `bin/make-profiles`. For a target with the entitlement it switches Data Protection on for the App ID `de.grekko.steuern-ios.FaelligWidget`, at level Complete, if missing, and remakes a stale profile. It is an App Store Connect write: the Main Operator approves it.
2. Before the upload, check the archive's extension: `codesign -d --entitlements :- <the archive>/Products/Applications/Steuern.app/PlugIns/FaelligWidget.appex` lists the entitlement. The Simulator build drops entitlements, so only a signed build shows it.

## Ground rules

Coding agents write all code here. The glossary and the ADRs are how a human steers.

### Domain language: `GLOSSARY.md`

- Read it before naming anything. Terms of the Steuern web app itself mean what its own `GLOSSARY.md` (`~/scm/grekko.steuern/GLOSSARY.md`) says.
- Add a new term in the same change that introduces the concept. Keep the glossary to definitions only.

### Language

- Native strings are in German, like the Steuern web UI, in a String Catalog. Repo docs are English.
  - The Fällig-Widget's row texts in SteuernKit are the exception (ADR 0001).
  - `xcodebuild` doesn't write the catalogs. After adding or changing a `String(localized:)`, build Debug, then run `xcrun xcstringstool sync <target folder>/Localizable.xcstrings --stringsdata <that target's *.stringsdata in build/Build/Intermediates.noindex/Steuern.build/Debug-iphonesimulator/<target>.build/Objects-normal/arm64>` and commit the result. Name only the arch you just built: another arch's folder can hold older strings.

### Privacy

- Steuern holds the Main Operator's real tax figures. They never go into git, tests, fixtures, `bin/stub-server`, screenshots in the repo, a Handback or a log: fixtures in `docs/spec/payloads/` are made up. Never read the live API to see the data's shape; `~/scm/grekko.steuern/docs/api.md` describes it with made-up figures.
- The widget's tokens never pass through a chat, a transcript or the repo (`docs/spec/widget.md`).

### Secrets

- Never commit secrets, signing material, credentials or private infrastructure details: no `.p8`, `.p12`, `.cer`, `.pem`, `.key`, `.mobileprovision`, `.keychain*`, App Store Connect key/issuer IDs or keychain passwords, tokens, cookies, passwords, Basic Auth, private hostnames/IPs, Cloudflare Access team domains or absolute `/Users/...` home paths.
- Keep secrets outside the repo: App Store Connect keys and signing config in `~/.appstoreconnect/` (or `ASC_*` env vars); the widget bearer token in macOS Keychain (`steuern-widget-api-token`) and the shared iOS Keychain; CI secrets in GitHub Actions encrypted secrets; local overrides in git-ignored `.env` files.
- CI runs gitleaks on every push and PR; never bypass git hooks with `--no-verify`.
- If a secret slips into git: stop immediately (do not push; if already pushed, assume compromise), rotate or revoke it first (Main Operator), then remove it from git (amend/reset if unpushed, or `git filter-repo` + force-push + GitHub Support cache purge if pushed).

### Colour

- The Main Operator has a red/green colour deficiency. In any native UI, show gain/loss and good/bad as cyan/orange (or blue/yellow), never green/red, with a sign, word or icon as the second signal, on a high-contrast background.

### Decisions: `docs/adr/`

- Read the ADRs that touch the area you are changing.
- Write a new ADR when a decision is hard to reverse, surprising without context, and the result of a real trade-off. Name it `NNNN-slug.md`, one past the highest number.
- Changing what an ADR decides, or what a glossary term means, needs the user's approval.

### Git

- Run `bin/check` (tests, Debug and Release builds, no Debug code in Release) before opening or updating a pull request; it must pass. It can run past the Bash tool's 600 s limit: run it with `run_in_background`.
- Changes land on `main` through a pull request merged with a merge commit, never squashed: `bin/deploy` and `bin/testflight` number builds by `git rev-list --count HEAD`, so a squash would put `main` behind builds already on TestFlight.
