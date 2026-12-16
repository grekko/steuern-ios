# Blueprint rules

Shared by every iPhone App built from the `ios-app-pipeline` blueprint. `AGENTS.md` imports this file; `~/.claude/skills/ios-app-pipeline/catch-up` keeps it current.

## Simulators

- Create, boot and shut down simulators only with `bin/simulator` (skill `ios-app-pipeline`, `reference/devices.md`): `create "<device>"`, `boot <udid>` (returns once booted; at the Mac-wide cap it waits itself for a slot, up to 540 s, naming the holders; exit 75 after that: run it again, never write your own retry loop, and on a second exit 75 in a row follow its message (Needs you entry; a holder goes only through the Command Center's `bin/cc simulator shutdown` after the Main Operator's Go with); run it with a Bash timeout of 600000 ms or in the background: the wait plus the boot can pass 10 minutes, and a killed call leaves the simulator booting, so run `boot` again), `down` before the Command Center's `bin/cc done`. Drive them through `bin/mcp.py` (tap by name with its `tap`, and name elements, never positions, in check docs), with a Bash timeout of 600000 ms and no `timeout` wrapper: it caps every answer and the whole run (540 s; split long tool lists across calls), waits for an `agent install` an earlier call left running, checks the agent's port before every call and stops on a shared one; when it stops, follow its message.

## Helpers and files

- **Blueprint helpers (`bin/*`, `bin/mcp.py`, this file):** before relying on one, run `~/.claude/skills/ios-app-pipeline/catch-up --check`. When it lists one as behind, run `catch-up` without `--check` and commit the copy on its own; name each one it lists as changed in the App in your Handback.
- A Markdown file over about 50 KB comes back cut short from a plain Read: split it at its headings into parts that lie flat beside it, the core listing its parts at the end (a spec: the file list in `docs/spec/README.md`). `bin/md-size` refuses one on every commit; a finished file that is only grepped can be exempted in `bin/md-size-exempt.txt`.
- **Debug-only code:** after adding one, put its line in `bin/release-gate-list.txt` in the same commit and run `bin/release-gate` (skill `ios-app-pipeline`, `reference/testflight.md` step 2).
