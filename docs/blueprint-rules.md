# Blueprint rules

Shared by every iPhone App built from the `ios-app-pipeline` blueprint. `AGENTS.md` imports this file; `~/.claude/skills/ios-app-pipeline/catch-up` keeps it current.

## Simulators

- Create, boot and shut down simulators only with `bin/simulator` (skill `ios-app-pipeline`, `reference/devices.md`): `create "<device>"`, `boot <udid>` with `run_in_background` (a killed boot or exit 75: run it again, no retry loop of your own), `down` at Handback before the Command Center's `bin/cc done`; the rules are in `bin/simulator --help`. Drive them through `bin/mcp.py` (tap by name with its `tap`, and name elements, never positions, in check docs), with a Bash timeout of 600000 ms and no `timeout` wrapper: it caps every answer and the whole run (540 s; split long tool lists across calls), waits for an `agent install` an earlier call left running, checks the agent's port before every call and stops on a shared one; when it stops, follow its message.

## Helpers and files

- **Blueprint helpers (`bin/*`, `bin/mcp.py`, `renovate.json`, `.gitleaks.toml` in a public repo, this file):** `bin/simulator`, `bin/mcp.py` and `bin/deploy` are shims that run the blueprint's own files: a change any of them needs goes into the blueprint (`ios-app-pipeline` skill), never into this repo. An alert of the App's own that `bin/mcp.py` should answer goes into `mcp-prompts.json` beside `project.yml` (`python3 bin/mcp.py --help`). Before relying on a helper, run `~/.claude/skills/ios-app-pipeline/catch-up --check`. When it lists one as behind or missing, run `catch-up` without `--check` and commit the copy on its own; name each one it lists as changed in the App in your Handback.
- A Markdown file over about 50 KB comes back cut short from a plain Read: split it at its headings into parts that lie flat beside it, the core listing its parts at the end (a spec: the file list in `docs/spec/README.md`). `bin/md-size` refuses one on every commit; a finished file that is only grepped can be exempted in `bin/md-size-exempt.txt`.
- `bin/git-hooks/pre-commit` (and `pre-merge-commit`) also scan the staged changes with gitleaks and stop the commit on a secret or when gitleaks is missing (`brew install gitleaks`); a false positive goes into `.gitleaksignore` as the `Fingerprint:` the hook prints (`file:rule:line` in pre-commit mode, so it stops matching once lines above it move; a history scan's commit-prefixed fingerprint does not cover the staged finding), or a `gitleaks:allow` comment on the line.
- **Debug-only code:** after adding one, put its line in `bin/release-gate-list.txt` in the same commit and run `bin/release-gate` (skill `ios-app-pipeline`, `reference/testflight.md` step 2).
