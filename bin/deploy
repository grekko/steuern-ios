#!/usr/bin/env python3
# The ios-app-pipeline Blueprint's helper of this file's name (bin/simulator, bin/mcp.py, bin/deploy, bin/asc, bin/make-profiles,
# bin/testflight, bin/testflight-group, bin/testflight-wait, bin/release-gate, bin/listing or bin/store), run in place: change it there, never here.
# Run as a command it hands over to the Blueprint's file; loaded by Python (`runpy.run_path("bin/asc", run_name="asc")`, as
# bin/deploy and bin/testflight load asc) it runs that file in this namespace, so call() and app_id() are there.
import os, runpy, sys

blueprint = os.environ.get("IOS_APP_PIPELINE") or os.path.expanduser("~/.claude/skills/ios-app-pipeline")
PY, SH = sys.executable, "/bin/bash"
HELPERS = {"simulator": ("files/bin/simulator", PY), "mcp.py": ("files/tools/mcp.py", PY), "deploy": ("files/bin/deploy", SH),
           "asc": ("files/bin/asc", PY), "make-profiles": ("files/bin/make-profiles", PY), "testflight": ("files/bin/testflight", SH),
           "testflight-group": ("files/bin/testflight-group", PY), "testflight-wait": ("files/bin/testflight-wait", PY),
           "release-gate": ("files/bin/release-gate", SH), "listing": ("files/bin/listing", PY),
           "store": ("files/bin/store", PY)}
name = os.path.basename(__file__)
target, interpreter = HELPERS.get(name, (None, None))
if not target:
    sys.exit(f"{__file__}: the Blueprint's shim runs only as " + ", ".join("bin/" + n for n in HELPERS) + f", not as {name}.")
target = os.path.join(blueprint, target)
if not os.path.isfile(target):
    sys.exit(f"{sys.argv[0]} runs the ios-app-pipeline Blueprint's {target}, which this machine lacks (no Claude skills here, "
             f"such as a CI runner): set IOS_APP_PIPELINE to the skill's folder.")
os.environ.setdefault("PROJECT_YML", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "project.yml"))
if __name__ == "__main__":
    os.execv(interpreter, [interpreter, target, *sys.argv[1:]])
if interpreter != PY:
    sys.exit(f"{__file__} is a bash script's shim: run it, never load it.")
globals().update(runpy.run_path(target, run_name=__name__))
