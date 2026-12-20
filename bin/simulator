#!/usr/bin/env python3
# The ios-app-pipeline Blueprint's bin/simulator or bin/mcp.py (by this file's name), run in place: change it there, never here.
import os, sys

blueprint = os.environ.get("IOS_APP_PIPELINE") or os.path.expanduser("~/.claude/skills/ios-app-pipeline")
name = os.path.basename(__file__)
target = {"simulator": "files/bin/simulator", "mcp.py": "files/tools/mcp.py"}.get(name)
if not target:
    sys.exit(f"{__file__}: the Blueprint's shim runs only as bin/simulator or bin/mcp.py, not as {name}.")
target = os.path.join(blueprint, target)
if not os.path.isfile(target):
    sys.exit(f"{sys.argv[0]} runs the ios-app-pipeline Blueprint's {target}, which this machine lacks (no Claude skills here, "
             f"such as a CI runner): set IOS_APP_PIPELINE to the skill's folder.")
os.environ.setdefault("PROJECT_YML", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "project.yml"))
os.execv(sys.executable, [sys.executable, target, *sys.argv[1:]])
