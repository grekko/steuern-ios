#!/usr/bin/env python3
# The ios-app-pipeline Blueprint's bin/simulator, bin/mcp.py or bin/deploy (by this file's name), run in place: change it there, never here.
import os, sys

blueprint = os.environ.get("IOS_APP_PIPELINE") or os.path.expanduser("~/.claude/skills/ios-app-pipeline")
name = os.path.basename(__file__)
target, interpreter = {"simulator": ("files/bin/simulator", sys.executable), "mcp.py": ("files/tools/mcp.py", sys.executable),
                       "deploy": ("files/bin/deploy", "/bin/bash")}.get(name, (None, None))
if not target:
    sys.exit(f"{__file__}: the Blueprint's shim runs only as bin/simulator, bin/mcp.py or bin/deploy, not as {name}.")
target = os.path.join(blueprint, target)
if not os.path.isfile(target):
    sys.exit(f"{sys.argv[0]} runs the ios-app-pipeline Blueprint's {target}, which this machine lacks (no Claude skills here, "
             f"such as a CI runner): set IOS_APP_PIPELINE to the skill's folder.")
os.environ.setdefault("PROJECT_YML", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "project.yml"))
os.execv(interpreter, [interpreter, target, *sys.argv[1:]])
