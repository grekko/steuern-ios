# 0001: SteuernKit owns the widget's German row texts

Date: 2026-12-14. Status: accepted.

## Context

AGENTS.md says native strings go in a String Catalog. `Packages/SteuernKit/Sources/SteuernKit/Faellig.swift` builds the Fällig-Widget's row texts as German literals:
- „überfällig";
- „4 offen · 1 ohne Betrag";
- „+1 weitere";
- „Betrag offen";
- „–";
- the euro and date formats.

The Main Operator approved these texts with the Specification (`docs/spec/approved-copy-2026-12-13.md`).

## Decision

The Kit keeps them as literals. They are not moved through a String Catalog.

- The app is German only, for one person. A catalog would add a second copy of the same German words and nothing else.
- The texts and the formats around them are one piece of logic: the order of the parts, the separators, the rounding and the date rules. The Kit's tests check them as whole strings (`FaelligWidgetTests.swift`), which a catalog lookup would split.
- Every label, message and title the app or the widget shows by itself stays in `App/Localizable.xcstrings` and `FaelligWidget/Localizable.xcstrings`.

## Consequences

- A second language would first move these literals into a catalog in the Kit, as `String(localized:bundle: .module)`.
- Changing one of these texts changes approved copy: it needs the Main Operator's approval, and the Kit test that names it changes with it.
