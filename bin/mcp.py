#!/usr/bin/env python3
MOBILE_MCP = "@mobilenext/mobile-mcp@1.0.22"
MOBILECLI = "mobilecli@1.0.27"  # the version MOBILE_MCP bundles (devices.md, "mobile-mcp on a simulator")
__doc__ = """Call mobile-mcp tools from the shell, in order, in one server process.

    MCP_DEVICE=<udid> python3 mcp.py TOOL '{"arg": 1}' [TOOL '{"arg": 2}' ...]
    MCP_DEVICE=<udid> python3 mcp.py tap '{"label": "Save"}' [...]
    (an empty text field: tap '{"field": "<placeholder>"}')
    python3 mcp.py --self-test

Prints each tool's text result. `device` defaults to $MCP_DEVICE (a simulator or iPhone UDID). $MCP_SERVER overrides
the server command (default: npx -y MOBILE_MCP); set `MOBILECLI_HOME` too when it names another version. Bump the
version whenever it suits this App: each mobilecli version runs in its own folder
(`MOBILECLI_HOME=~/.mobilecli-<version>`, which this script sets for the server and mobilecli unless the caller already
did), so Apps on other versions don't cut off your calls (G-SIM-8).
Tap by name: `tap` (this script's own, mixes with the tools) lists the screen and taps the one element whose text,
label, name or identifier equals `label` exactly. Matches nested in one another count as one, the innermost. When a
heading or text shares its name with one control (Button, Link, Cell, text field, Switch; also one around the
same-named text), the control is tapped. An empty text field has only a placeholder, which mobile-mcp lists as its
`value`: tap it with `tap '{"field": "Email"}'`, which matches only a TextField, SecureTextField or SearchField whose
`value` equals it (a filled field shows its text there: tap it by label or identifier). `label` never matches `value`.
No match, or several apart: it taps nothing, prints what is there and exits 1. A screen may still be loading or sliding in, so it
lists until the match sits at the same spot twice in a row, for up to 10 s ($MCP_TIMEOUT if lower); a match still
moving then isn't tapped (exit 1). Check-docs name elements this way: recorded
positions go stale with every layout change.
Clipboard: `clipboard '{"text": "<token>"}'` (simulators only; text is one word, no whitespace) puts text on the simulator's
clipboard and reads it back. `xcrun simctl pbcopy`, `pbpaste` and `pbsync` aren't reliable (G-SIM-15: a segfault on one Mac,
rc 0 with nothing copied on another day, and working on the same Mac later), so it serves one page from 127.0.0.1, opens it with `simctl openurl`, taps its button (the page
calls navigator.clipboard.writeText, then readText) and compares what the page read with the text: exit 1 when they differ.
No address bar is involved, so no autocomplete. Safari stays in front: launch your App again in the same call
(`mobile_launch_app '{"packageName": "<bundle id>"}'`) before tapping its Paste button.
Sets DO_NOT_TRACK=1 for the server and mobilecli: it turns mobile-mcp's telemetry off (since 1.0.18).
Port guard (mobilecli 1.0.27 fixed the shared port, G-SIM-13;
keep this while any App on the Mac runs an older pin): on a simulator, it checks `simulator port <udid>`
(the script next to this one, the App's bin/; $SIMULATOR_BIN overrides it) before every tool, and stops on a shared port. `bin/simulator boot`
normally started the agent already; this is the fallback for an agent that died or a simulator booted another way. When no agent runs, it sends
mobile_list_elements_on_screen as a warm-up (retried once on a failure, which is usually a timeout: G-SIM-1), runs no
tool and exits 4: the warm-up leaves the App behind the Home Screen, so relaunch it (`xcrun simctl launch <udid>
<bundle id>`) and run the same command again. Before every tool (a screen read, a screenshot and `tap` too), it answers
"Save Password?" with "Not Now" on all devices and, on simulators, the App's notification permission alert with "Allow"
and the link alert "Open in “<App>”?" (after `xcrun simctl openurl`) with "Open": never tap Open yourself, the next
call answers it (iOS titles both with the App's display name: every CFBundleDisplayName or
INFOPLIST_KEY_CFBundleDisplayName in project.yml, else its top-level `name:`; the file is in the folder above this
script's, or $PROJECT_YML). A link to an App already in front raises no alert, so it answers only an alert the screen
lists. Of queued alerts with one title, one still listed 2 s after its answer is answered again, up to 3 times, then the
run stops. It also stops if the screen lists only the
status bar before a tap (the iPad after an alert: relaunch the App). Before the warm-up, it waits up to $MCP_TIMEOUT for an
`agent install` for this device that an earlier call left running, and stops if it still runs, rather than start a
second one.
A real iPhone skips the guard.
Timeouts: every answer from the server waits at most $MCP_TIMEOUT seconds (default 60; the warm-up's two tries share
one budget), so no outer `timeout` is needed. When the warm-up fails or times out, it runs `npx -y {mobilecli}
agent install --device <udid>` (capped at 60 s or $MCP_TIMEOUT, the lower) and prints its answer. Then the agent
is up: exit 4 as above; or it isn't: exit 1, follow G-SIM-12. Each port check is capped at
$MCP_TIMEOUT too. The whole run is capped at $MCP_DEADLINE seconds (default and maximum 540): what is left then
stops with exit 1 and runs no further tool, so split long tool lists across calls. With cleanup it stays under 600 s,
so a Bash timeout of 600000 ms always covers it (a Bash call past its timeout gets SIGTERM, or may be moved to the
background). SIGTERM or SIGINT (TaskStop, `kill -TERM`, Ctrl-C) SIGKILLs the server and the install at once.
Exits: 0 ok; 1 `tap` found no single resting match or couldn't read the listing, a tool returned an error or gave no answer in time, the server died (usually the Bash sandbox: npx
needs the network, the device its sockets), a bad argument, the agent won't start, or the guard stopped (its message
says what to do), an earlier call's agent install still runs, or the run ran out of $MCP_DEADLINE; 4 the agent
just started (above); 130/143 stopped by SIGINT/SIGTERM.
Needs the Bash sandbox off. Commit it to the App repo's bin/: the scratchpad is wiped on reboot.
Tools: mobile_list_elements_on_screen, mobile_click_on_screen_at_coordinates, mobile_type_keys,
mobile_swipe_on_screen, mobile_double_tap_on_screen, mobile_drag_on_screen (x1, y1, x2, y2),
mobile_launch_app, mobile_take_screenshot, and `tap` and `clipboard` (above). On a simulator, screenshots are more reliable
with `xcrun simctl io <udid> screenshot f.png`.
""".replace("MOBILE_MCP", MOBILE_MCP).replace("{mobilecli}", MOBILECLI)
import http.server, json, os, queue, re, shlex, signal, subprocess, sys, tempfile, threading, time

LIST = "mobile_list_elements_on_screen"
CLICK = "mobile_click_on_screen_at_coordinates"
TAP_TOOLS = {CLICK, "mobile_double_tap_on_screen", "mobile_long_press_on_screen_at_coordinates"}


def display_names():
    """The App's display names: its CFBundleDisplayName values in project.yml (also INFOPLIST_KEY_CFBundleDisplayName),
    else the top-level `name:`. Empty when project.yml has none (its alerts are not answered)."""
    path = os.environ.get("PROJECT_YML") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "project.yml")
    try:
        text = open(path).read()
    except OSError:
        return []
    def values(key):
        found = re.findall(rf'^\s*(?:INFOPLIST_KEY_)?{key}:[ \t]*(.+?)[ \t]*$', text, re.MULTILINE)
        return [v for v in (re.sub(r'\s+#.*$|^["\']|["\']$', "", v).strip("\"'") for v in found) if v]
    return values("CFBundleDisplayName") or re.findall(r'^name:[ \t]*["\']?([^"\'\n#]+?)["\']?[ \t]*(?:#.*)?$', text, re.MULTILINE)


def app_alerts():
    """{title: button to tap} of the alerts iOS raises for the App, titled with its display name."""
    return {title: button for n in display_names() for title, button in (
        (f"“{n}” Would Like to Send You Notifications", "Allow"), (f"Open in “{n}”?", "Open"))}


XCRUN = os.environ.get("XCRUN", "xcrun")
# the page copies on a tap (writeText needs one), then reads the clipboard back and shows it: the script compares
CLIP_PAGE = ("<!doctype html><meta name=viewport content='width=device-width'><body style='font-size:28px'>"
             "<button style='font-size:28px;padding:20px' onclick=go()>__BUTTON__</button><p id=o>idle</p>"
             "<script>var t=__TEXT__;function go(){navigator.clipboard.writeText(t).then(function(){"
             "return navigator.clipboard.readText()}).then(function(r){o.textContent='read:'+r},"
             "function(e){o.textContent='error:'+e})}</script>")


def serve(text, button):
    """Serves the clipboard page for text on 127.0.0.1 (a free port), on a thread; returns the server."""
    page = CLIP_PAGE.replace("__BUTTON__", button).replace("__TEXT__", json.dumps(text).replace("<", "\\u003c")).encode()

    class Page(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(page)))
            self.end_headers()
            self.wfile.write(page)

        def log_message(self, *args):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Page)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


NAMES = ("text", "label", "name", "identifier")  # what `tap` matches
FIELDS = ("TextField", "SecureTextField", "SearchField")
CONTROLS = ("Button", "Link", "Cell", *FIELDS, "Switch")  # `tap` prefers these
SETTLE = 10  # how long `tap` waits for its element to appear and come to rest
INSTALL_TIMEOUT = 60  # a first install took 25-45 s on an idle Mac
DAEMON_HOME = os.path.expanduser("~/.mobilecli-" + MOBILECLI.split("@")[1])  # one mobilecli daemon per version (G-SIM-8)
ENV = {**os.environ, "DO_NOT_TRACK": "1",  # mobile-mcp's telemetry off, whoever calls
       "MOBILECLI_HOME": os.environ.get("MOBILECLI_HOME") or DAEMON_HOME}
DEADLINE = 540  # the whole run; what may follow it (port check floor, kill graces) takes about 15 s, so the Bash call's 600 s always suffice

FAKE_SERVER = r'''
import json, os, sys
open(os.environ["FAKE_DIR"] + "/started", "w").close()
open(os.environ["FAKE_DIR"] + "/env", "a").write(f"{os.environ.get('DO_NOT_TRACK')}\n")
open(os.environ["FAKE_DIR"] + "/home", "a").write(f"{os.environ.get('MOBILECLI_HOME')}\n")
print("noise: not JSON", flush=True)
warmups = 0
mode = os.environ.get("FAKE_PROMPT_CASE")
prompts = os.environ.get("FAKE_PROMPTS", "").split(",") if os.environ.get("FAKE_PROMPTS") else []
delayed = False
title = "“Depot” Would Like to Send You Notifications"
alert = f'@e1 Alert label="{title}" at=41,344 size=320x214'
allow = '@e5 Button label="Allow" at=205,494 size=140x48'
openurl = '@e1 Alert label="Open in “Depot”?" at=41,388 size=320x126'  # a link into the App: iOS asks first
open_btn = '@e4 Button label="Open" at=205,450 size=140x48'
screens = {
    "notification": alert + "\n" + allow,
    "sheet": '@e1 Sheet label="Save Password?" at=41,315 size=320x272\n@e4 Button label="Not Now" at=57,523 size=140x48',
    "ipad": '@e1 Alert label="Save Password?" at=250,470 size=334x272\n@e4 Button label="Not Now" at=273,680 size=140x48',
    "static": f'@e1 StaticText label="{title}" at=41,344 size=320x214\n' + allow,
    "cc": alert.replace("Depot", "CC") + "\n" + allow,
    "quoted": alert.replace("Depot", "My App") + "\n" + allow,
    "other": alert.replace("Depot", "Other") + "\n" + allow,
    "missing": alert + '\n@e2 Button label="Allow" at=10,80 size=70x30',
    "openurl": openurl + "\n" + open_btn,
    "rechnungen": openurl.replace("Depot", "Rechnungen") + "\n" + open_btn,
    "webview": '@e1 WebView label="Depot" at=0,0 size=402x874',  # the App loading: one element at 0,0, as tall as the screen
    "statusbar": '@e1 StaticText label="14:42" at=25,7 size=38x17\n@e2 Image label="Wi-Fi" at=756,9 size=18x13',
}
centers = {"notification": (275, 518), "cc": (275, 518), "quoted": (275, 518), "openurl": (275, 474), "rechnungen": (275, 474), "sheet": (127, 547), "ipad": (343, 704)}
for line in sys.stdin:
    msg = json.loads(line)
    if "id" not in msg:
        continue
    if msg["method"] == "initialize":
        if os.environ.get("FAKE_INIT_HANG"):
            open(os.environ["FAKE_DIR"] + "/pids", "a").write(f"{os.getpid()}\n")
            import time; time.sleep(600)
        reply = {"result": {}}
    else:
        name, args = msg["params"]["name"], msg["params"]["arguments"]
        open(os.environ["FAKE_DIR"] + "/tools", "a").write(name + "\n")
        open(os.environ["FAKE_DIR"] + "/args", "a").write(json.dumps(args, sort_keys=True) + "\n")
        if name == "hang" or (name == "mobile_list_elements_on_screen" and os.environ.get("FAKE_WARMUP_HANG")):
            open(os.environ["FAKE_DIR"] + "/pids", "a").write(f"{os.getpid()}\n")
            import time; time.sleep(600)
        if name == "die":
            sys.stderr.write("boom\n")
            sys.exit(3)
        if name == "bad":
            reply = {"error": {"code": -1, "message": "nope"}}
        elif name == "iserr" or (name == "mobile_list_elements_on_screen" and warmups < int(os.environ.get("FAKE_WARMUP_FAILS", "0"))):
            warmups += 1
            reply = {"result": {"isError": True, "content": [{"type": "text", "text": "timed out waiting for WebDriverAgent"}]}}
        else:
            text = json.dumps(args, sort_keys=True)
            clip = os.environ.get("FAKE_CLIPBOARD")  # the clipboard page: its button, and after a click what it read
            if name == "mobile_click_on_screen_at_coordinates":
                open(os.environ["FAKE_DIR"] + "/clicked", "w").close()
            if clip is not None and args.get("format") == "json":
                import re
                page = open(os.environ["FAKE_DIR"] + "/page").read()
                box = {"x": 8, "y": 70, "width": 300, "height": 76}
                els = [{"ref": "@e4", "type": "Button", "coordinates": box, "label": re.search(r"onclick=go\(\)>(.*?)</button>", page).group(1)}]
                if clip != "never" and os.path.exists(os.environ["FAKE_DIR"] + "/clicked"):
                    els.append({"type": "StaticText", "coordinates": dict(box, y=175), "label": "read:" + clip})
                text = "Found these elements on screen: " + json.dumps(els)
            elif args.get("format") == "json":
                screens = os.environ["FAKE_ELEMENTS"].splitlines()
                n = open(os.environ["FAKE_DIR"] + "/lists", "a+")
                n.write("."); n.seek(0)
                text = "Found these elements on screen: " + screens[min(len(n.read()), len(screens)) - 1]
            elif name == "mobile_list_elements_on_screen" and prompts:
                text = screens[prompts[0]]
                if delayed:
                    delayed = False
                    prompts.pop(0)
            if name == "mobile_click_on_screen_at_coordinates" and prompts:
                point = (args.get("x"), args.get("y"))
                if point == centers.get(prompts[0]):
                    if mode == "delayed":
                        delayed = True  # one more read still sees the dismissing prompt
                    elif mode != "persistent":
                        prompts.pop(0)
                elif mode in ("queued", "delayed", "persistent"):
                    sys.exit("caller tapped while a prompt still covered the app")
            reply = {"result": {"content": [{"type": "text", "text": text}]}}
    print(json.dumps({"jsonrpc": "2.0", "id": msg["id"], **reply}), flush=True)
'''

# `xcrun simctl openurl <udid> <url>`: logs the call and saves the page it opens (or fails with $FAKE_XCRUN_FAIL)
FAKE_XCRUN = r'''#!%s
import os, sys, urllib.request
d = os.environ["FAKE_DIR"]
open(d + "/openurl", "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("FAKE_XCRUN_HANG"):
    import time; time.sleep(60)
if os.environ.get("FAKE_XCRUN_FAIL"):
    sys.stderr.write("Unable to boot\n"); sys.exit(1)
open(d + "/page", "wb").write(urllib.request.urlopen(sys.argv[4], timeout=10).read())
'''

# `agent install`: prints $FAKE_INSTALL and exits $FAKE_INSTALL_CODE; "hang" waits until SIGTERM, then prints
# what mobilecli prints then; "deaf" ignores SIGTERM; "slow" answers 3 s after mcp.py's first port check
FAKE_MOBILECLI = r'''
import os, signal, sys, time
d = os.environ["FAKE_DIR"]
open(d + "/mobilecli", "a").write(" ".join(sys.argv[1:]) + "\n")
open(d + "/env", "a").write(f"{os.environ.get('DO_NOT_TRACK')}\n")
open(d + "/home", "a").write(f"{os.environ.get('MOBILECLI_HOME')}\n")
out = os.environ.get("FAKE_INSTALL", '{"status":"ok"}')
if out == "hang":
    open(d + "/pids", "a").write(f"{os.getpid()}\n")
    signal.signal(signal.SIGTERM, lambda *_: (print('{"status":"error","error":"context canceled"}', flush=True), sys.exit(1)))
    time.sleep(600)
if out == "slow":  # still runs when mcp.py looks, however slowly it starts (a loaded Mac)
    end = time.monotonic() + 30
    while not os.path.exists(d + "/ports") and time.monotonic() < end:
        time.sleep(0.05)
    time.sleep(3)
if out == "deaf":
    open(d + "/pids", "a").write(f"{os.getpid()}\n")
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    time.sleep(600)
print(out)
sys.exit(int(os.environ.get("FAKE_INSTALL_CODE", "0")))
'''

# answers `port` with the next code of $FAKE_PORT after the next of $FAKE_PORT_SLEEP s (comma separated; the last
# one repeats)
FAKE_SIMULATOR = r'''#!%s
import os, sys, time
d = os.environ["FAKE_DIR"]
n = len(open(d + "/ports").read().splitlines()) if os.path.exists(d + "/ports") else 0
open(d + "/ports", "a").write(" ".join(sys.argv[1:]) + "\n")
codes = os.environ["FAKE_PORT"].split(",")
code = int(codes[min(n, len(codes) - 1)])
sleeps = os.environ.get("FAKE_PORT_SLEEP", "0").split(",")
time.sleep(float(sleeps[min(n, len(sleeps) - 1)]))
print({0: "port 13005, not shared", 1: "Port 13005 is shared: tap nothing. Terminate your own agent", 3: "No simulator",
       4: "No devicekit agent runs"}[code], file=sys.stdout if code == 0 else sys.stderr)
sys.exit(code)
'''


def self_test():
    with tempfile.TemporaryDirectory() as tmp:
        dev = f"SIM{os.getpid()}"  # its own: installs() looks Mac-wide, other Sessions run this test too
        fake = os.path.join(tmp, "fake.py")
        with open(fake, "w") as f:
            f.write(FAKE_SERVER)
        sim = os.path.join(tmp, "simulator")
        with open(sim, "w") as f:
            f.write(FAKE_SIMULATOR % sys.executable)
        os.chmod(sim, 0o755)
        xcrun = os.path.join(tmp, "xcrun")
        with open(xcrun, "w") as f:
            f.write(FAKE_XCRUN % sys.executable)
        os.chmod(xcrun, 0o755)
        cli = os.path.join(tmp, "mobilecli.py")
        with open(cli, "w") as f:
            f.write(FAKE_MOBILECLI)
        fake_cmd = f"{shlex.quote(sys.executable)} {shlex.quote(fake)}"
        yml = os.path.join(tmp, "project.yml")
        with open(yml, "w") as f:
            f.write('# an App\nname: Depot  # shown on the Home Screen\noptions:\n  name: Nested\n')
        wrapped = f"sh -c {shlex.quote(fake_cmd + '; exit $?')}"  # like npx: the server is a grandchild

        def read(name):
            path = os.path.join(tmp, name)
            return open(path).read().splitlines() if os.path.exists(path) else []

        def clear():
            for name in ("started", "tools", "args", "ports", "mobilecli", "pids", "env", "home", "lists", "openurl", "page", "clicked"):
                if os.path.exists(os.path.join(tmp, name)):
                    os.remove(os.path.join(tmp, name))

        def env_for(**extra):
            env = {**os.environ, "MCP_SERVER": fake_cmd, "MCP_DEVICE": dev, "FAKE_DIR": tmp, "SIMULATOR_BIN": sim,
                   "FAKE_PORT": "0", "PROJECT_YML": yml, "XCRUN": xcrun,
                   "MCP_MOBILECLI": f"{shlex.quote(sys.executable)} {shlex.quote(cli)}", **extra}
            return {k: v for k, v in env.items() if v is not None}

        def run(*args, server=fake_cmd, **env):
            clear()
            r = subprocess.run([sys.executable, __file__, *args], env=env_for(MCP_SERVER=server, **env),
                               capture_output=True, text=True, timeout=30)
            assert "Traceback" not in r.stderr + r.stdout, r
            return r

        click = "mobile_click_on_screen_at_coordinates"
        r = run("ok", '{"x": 1}', MOBILECLI_HOME="/odd/home")  # the caller's own folder wins
        assert read("home") == ["/odd/home"], read("home")
        r = run("ok", '{"x": 1}', DO_NOT_TRACK=None, MOBILECLI_HOME=None)  # both set for the server when the caller's env lacks them
        assert read("env") == ["1"], read("env")
        assert read("home") == [DAEMON_HOME], read("home")  # a folder named after the pinned mobilecli version
        assert r.returncode == 0 and r.stdout == f'[ok] {{"device": "{dev}", "x": 1}}\n' and read("ports") == [f"port {dev}"] * 2, r  # the prompt check, then the tool
        r = run("ok", "{}", FAKE_PORT="4")  # a read-only first call starts the agent too
        assert r.returncode == 4 and read("tools") == [LIST] and "[warm-up]" in r.stdout, r
        r = run("ok", "{}", "bad", "{}")
        assert r.returncode == 1 and "[ok] " in r.stdout and "[bad] ERROR" in r.stdout, r
        r = run("ok", "{}", "iserr", "{}")
        assert r.returncode == 1 and "[iserr] timed out" in r.stdout, r
        requested = '{"x": 9, "y": 8}'
        def trace():
            return [(tool, json.loads(args)) for tool, args in zip(read("tools"), read("args"))]
        def tap(x, y):
            return click, {"device": dev, "x": x, "y": y}
        screen = (LIST, {"device": dev})
        caller, allow, not_now, ipad_not_now = tap(9, 8), tap(275, 518), tap(127, 547), tap(343, 704)
        open_ = tap(275, 474)
        for port, prompts, mode, expected in (
                ("0", "notification", "", [screen, allow, screen, caller]),
                ("3", "notification", "", [screen, caller]),
                ("3", "sheet", "", [screen, not_now, screen, caller]),
                ("0", "sheet,notification", "queued", [screen, not_now, screen, allow, screen, caller]),
                ("0", "notification,ipad", "queued", [screen, allow, screen, ipad_not_now, screen, caller]),
                ("0", "sheet", "delayed", [screen, not_now, screen, screen, caller]),
                ("0", "static", "", [screen, caller]),
                ("0", "other", "", [screen, caller]),
                ("0", "openurl", "", [screen, open_, screen, caller]),
                ("3", "openurl", "", [screen, caller]),  # a real iPhone: not answered
                ("0", "openurl", "delayed", [screen, open_, screen, screen, caller])):
            r = run(click, requested, FAKE_PORT=port, FAKE_PROMPTS=prompts, FAKE_PROMPT_CASE=mode)
            assert r.returncode == 0 and trace() == expected, (r, trace())
            assert read("ports") == [f"port {dev}"] * (1 if port == "3" else len(expected)), r
        for port, expected in (("0,1", [screen]), ("0,0,1", [screen, allow])):
            r = run(click, requested, FAKE_PORT=port, FAKE_PROMPTS="notification")
            assert r.returncode == 1 and "shared" in r.stderr and trace() == expected, (r, trace())
            assert len(read("ports")) == len(expected) + 1, r
        r = run(click, requested, FAKE_PROMPTS="notification,statusbar")  # the iPad after Allow
        assert r.returncode == 1 and "Relaunch" in r.stderr and trace() == [screen, allow, screen], (r, trace())
        def display_yml(text):
            with open(os.path.join(tmp, "display.yml"), "w") as f:
                f.write(text)
        for prompts, text in (("cc", "name: CCiOS\ntargets:\n  CCiOS:\n    info:\n      properties:\n        CFBundleDisplayName: CC\n"),
                              ("quoted", "name: Depot\nsettings:\n  INFOPLIST_KEY_CFBundleDisplayName: \"My App\"  # shown\n")):
            display_yml(text)
            r = run(click, requested, FAKE_PROMPTS=prompts, PROJECT_YML=os.path.join(tmp, "display.yml"))
            assert r.returncode == 0 and trace() == [screen, allow, screen, caller], (prompts, r, trace())
        r = run(click, requested, FAKE_PROMPTS="notification", PROJECT_YML=os.path.join(tmp, "display.yml"))  # name: Depot is not the display name
        assert r.returncode == 0 and trace() == [screen, caller], (r, trace())
        r = run(click, requested, FAKE_PROMPTS="notification", PROJECT_YML=os.path.join(tmp, "none.yml"))  # no name: not answered
        assert r.returncode == 0 and trace() == [screen, caller], (r, trace())
        r = run(click, requested, FAKE_PROMPTS="missing")
        assert r.returncode == 1 and '"Allow"' in r.stderr and trace() == [screen], r
        r = run(click, requested, FAKE_PROMPTS="openurl,openurl", FAKE_PROMPT_CASE="queued")  # two links in a row: two Opens, then the App
        assert r.returncode == 0 and [t for t in trace() if t != screen] == [open_, open_, caller], (r, trace())
        assert r.stdout.count('answered Open in “Depot”? with "Open"') == 2 and trace()[-2:] == [screen, caller], (r, trace())
        for prompt, button in (("sheet", not_now), ("openurl", open_)):  # answered 3 times, then it is no queue but a stuck alert
            r = run(click, requested, FAKE_PROMPTS=prompt, FAKE_PROMPT_CASE="persistent")
            assert r.returncode == 1 and "persisted" in r.stderr and trace().count(button) == 3, (r, trace())
            assert trace()[:2] == [screen, button] and button not in trace()[-2:] and caller not in trace(), (r, trace())
        display_yml("name: DepotiOS\nsettings:\n  CFBundleDisplayName: Rechnungen\n")  # the display name differs from the project name
        r = run(click, requested, FAKE_PROMPTS="rechnungen", PROJECT_YML=os.path.join(tmp, "display.yml"))
        assert r.returncode == 0 and trace() == [screen, open_, screen, caller], (r, trace())
        r = run("mobile_take_screenshot", "{}", FAKE_PROMPTS="openurl")  # a read-only tool meets no prompt either
        assert r.returncode == 0 and 'answered Open in “Depot”? with "Open"' in r.stdout, r
        assert trace() == [screen, open_, screen, ("mobile_take_screenshot", {"device": dev})], (r, trace())
        for tool, args in ((click, requested), (LIST, "{}")):  # a WebView at 0,0 is no status-bar-only screen
            r = run(tool, args, FAKE_PROMPTS="openurl,webview")
            assert r.returncode == 0 and r.stdout.count('answered Open in “Depot”? with "Open"') == 1 and open_ in trace(), (r, trace())
        r = run("mobile_take_screenshot", "{}", FAKE_PROMPTS="statusbar")  # only a tap stops on a status-bar-only screen
        assert r.returncode == 0 and "Relaunch" not in r.stderr, r
        r = run(LIST, "{}", FAKE_PROMPTS="openurl")
        assert r.returncode == 0 and trace() == [screen, open_, screen, screen], (r, trace())
        r = run("tap", '{"label": "Open"}', FAKE_ELEMENTS="[]", FAKE_PROMPTS="openurl")  # tapped Open by hand after the answer
        assert r.returncode == 1 and 'answered Open in “Depot”? with "Open" already: drop the tap' in r.stderr, r
        r = run("tap", '{"label": "Open"}', FAKE_ELEMENTS="[]")  # nothing was answered: the plain message
        assert r.returncode == 1 and "no element has" in r.stderr and "drop the tap" not in r.stderr, r
        r = run("ok", "{}", "die", "{}")
        assert r.returncode == 1 and "server exited (code 3) before answering die" in r.stderr and "boom" in r.stderr, r
        r = run("ok", "{}", server="false")
        assert r.returncode == 1 and "server exited (code 1) before answering initialize" in r.stderr, r
        assert "Exception" not in r.stderr, r
        # arguments: all parsed before the server starts
        for bad in ('{"x": ', "[1]"):
            r = run("ok", "{}", click, bad)
            assert r.returncode == 1 and "argument 2" in r.stderr and read("started") == [], r
        r = run("ok", "{}", MCP_DEVICE=None)
        assert r.returncode == 1 and "Port guard" in r.stderr and read("started") == [], r
        r = run("ok", "{}", "dangling")
        assert r.returncode == 1 and "Port guard" in r.stderr and read("started") == [], r
        # port guard: checked before every tool
        r = run("ok", "{}", click, '{"x": 1}', "ok", "{}", click, "{}")
        assert r.returncode == 0 and read("tools") == [LIST, "ok", LIST, click, LIST, "ok", LIST, click], r
        assert read("ports") == [f"port {dev}"] * 8, read("ports")
        r = run("ok", "{}", "ok", "{}", FAKE_PORT="0,0,1")  # a tool mobile-mcp may add later is guarded too
        assert r.returncode == 1 and read("tools") == [LIST, "ok"] and "copy both blueprint scripts again" in r.stderr, r
        r = run(click, "{}", FAKE_PORT="1")
        assert r.returncode == 1 and "shared" in r.stderr and read("tools") == [], r
        r = run("ok", "{}", click, "{}", "ok", "{}", FAKE_PORT="0,0,1")
        assert r.returncode == 1 and "Terminate your own agent" in r.stderr and read("tools") == [LIST, "ok"], r
        r = run(click, "{}", FAKE_PORT="4")
        assert r.returncode == 4 and read("tools") == [LIST] and "[warm-up]" in r.stdout, r
        assert f"xcrun simctl launch {dev}" in r.stderr, r
        r = run(click, "{}", FAKE_PORT="4", FAKE_WARMUP_FAILS="1")
        assert r.returncode == 4 and read("tools") == [LIST, LIST], r
        r = run(click, "{}", FAKE_PORT="4", FAKE_WARMUP_FAILS="2", DO_NOT_TRACK=None, MOBILECLI_HOME=None)  # the agent won't start: mobilecli says why
        assert read("env") == ["1", "1"], read("env")  # the server's, then mobilecli's
        assert read("home") == [DAEMON_HOME, DAEMON_HOME], read("home")  # mobilecli's install uses the server's folder
        assert r.returncode == 1 and read("tools") == [LIST, LIST] and "Agent won't start" in r.stderr, r
        assert read("mobilecli") == [f"agent install --device {dev}"] and '{"status":"ok"}' in r.stderr, r
        assert f"MOBILECLI_HOME={shlex.quote(DAEMON_HOME)} " in r.stderr, r  # the printed command runs in the same folder
        assert read("ports") == [f"port {dev}", f"port {dev}"], r  # still no agent after the install
        r = run(click, "{}", FAKE_PORT="4,0", FAKE_WARMUP_FAILS="2")  # the install brought it up
        assert r.returncode == 4 and f"xcrun simctl launch {dev}" in r.stderr and read("mobilecli"), r
        r = run(click, "{}", FAKE_PORT="4,1", FAKE_WARMUP_FAILS="2")  # up after the install, but on a shared port
        assert r.returncode == 1 and "Terminate your own agent" in r.stderr and "won't start" not in r.stderr, r
        def element(ref, x, y, w, h, kind="x.Button", **names):
            return {"ref": ref, "type": kind, "coordinates": {"x": x, "y": y, "width": w, "height": h}, **names}

        listing = json.dumps([element("@e1", 0, 0, 300, 100, identifier="Save"), element("@e2", 10, 10, 40, 20, label="Save"),
                             element("@e3", 0, 200, 40, 20, text="Delete"), element("@e4", 0, 300, 40, 20, name="Delete"),
                             {"type": "Other", "coordinates": {"x": 0, "y": 400, "width": 11, "height": 21}, "label": "Bare"}])
        r = run("tap", '{"label": "Save"}', FAKE_ELEMENTS=listing)  # nested: the innermost, once it holds still
        assert r.returncode == 0 and '"ref": "@e2"' in r.stdout and read("tools") == [LIST] * 3 + [CLICK], r
        assert read("ports") == [f"port {dev}"] * 4, r  # guarded before the prompt check, each listing and the click
        r = run("tap", '{"label": "Save"}', FAKE_ELEMENTS=listing, FAKE_PROMPTS="sheet")  # tap answers Save Password? first
        assert r.returncode == 0 and trace()[:2] == [screen, not_now] and trace()[-1] == (click, {"device": dev, "ref": "@e2"}), (r, trace())
        r = run("tap", '{"label": "Save"}', FAKE_ELEMENTS=listing, FAKE_PROMPTS="notification,statusbar")  # then the iPad's status-bar-only screen
        assert r.returncode == 1 and "Relaunch" in r.stderr and trace() == [screen, allow, screen], (r, trace())
        r = run("tap", '{"label": "Bare"}', FAKE_ELEMENTS=listing)  # no ref: the frame's centre
        assert r.returncode == 0 and '"x": 5.5, "y": 410.5' in r.stdout, r
        sliding = [json.dumps([element(f"@e{x}", x, 0, 10, 10, label="Go")]) for x in (300, 100)]
        r = run("tap", '{"label": "Go"}', FAKE_ELEMENTS="\n".join(["[]", *sliding]))  # appears late, then moves
        assert r.returncode == 0 and '"ref": "@e100"' in r.stdout and read("tools") == [LIST] * 5 + [CLICK], r
        moving = "\n".join(json.dumps([element(f"@e{x}", x, 0, 10, 10, label="Go")]) for x in range(0, 600, 20))
        for screens, says in ((moving, "'Go' kept moving for 2 s: tapped nothing"), ("not json", "wasn't JSON: tapped nothing"),
                              ("[]", "(no named elements)")):
            r = run("tap", '{"label": "Go"}', FAKE_ELEMENTS=screens, MCP_TIMEOUT="2")
            assert r.returncode == 1 and says in r.stderr and set(read("tools")) == {LIST}, r
        for label, says in (("Sav", "no element"), ("Delete", "2 elements")):
            r = run("tap", json.dumps({"label": label}), "ok", "{}", FAKE_ELEMENTS=listing, MCP_TIMEOUT="2")
            assert r.returncode == 1 and says in r.stderr and "Delete" in r.stderr, r
            assert set(read("tools")) == {LIST}, r  # no click, no further tool
        def tapped(label, *els, by="label", timeout="2"):  # els: elements of one listing, or whole listings (lists) in turn
            listings = els if isinstance(els[0], list) else [list(els)]
            r = run("tap", json.dumps({by: label}), FAKE_ELEMENTS="\n".join(json.dumps(l) for l in listings), MCP_TIMEOUT=timeout)
            return r, r.returncode == 0

        r, ok = tapped("Sign in", element("@e1", 0, 0, 50, 20, "x.StaticText", label="Sign in"), element("@e2", 0, 200, 50, 20, label="Sign in"))
        assert ok and '"ref": "@e2"' in r.stdout, r  # a heading shares the button's name
        for name, kind in (("Email", "TextField"), ("Password", "SecureTextField")):
            r, ok = tapped(name, element("@e1", 0, 0, 50, 20, kind, value=name), by="field")
            assert ok and '"ref": "@e1"' in r.stdout, r  # an empty field, by its placeholder
            r, ok = tapped(name, element("@e1", 0, 0, 50, 20, kind, value=name))
            assert not ok and "no element" in r.stderr and f'"value": "{name}"' in r.stderr, r  # `label` never matches `value`
        r, ok = tapped("Email", element("@e1", 0, 0, 50, 20, "StaticText", value="Email"), by="field")
        assert not ok and "no element" in r.stderr, r  # `field` matches fields only
        r, ok = tapped("Save", element("@e1", 0, 0, 50, 20, label="Save"), element("@e2", 0, 200, 50, 20, label="Save"))
        assert not ok and "2 elements" in r.stderr, r  # two controls still refuse
        r, ok = tapped("Sign in", element("@e1", 0, 0, 90, 40, text="Sign in"), element("@e1", 0, 0, 50, 20, "x.StaticText", label="Sign in"),
                       element("@e2", 0, 200, 50, 20, label="Sign in"))
        assert not ok and "2 elements" in r.stderr, r  # a Button around its own text is still one control
        wifi = element("@e1", 0, 0, 50, 20, "SearchField", value="Wi-Fi")
        r, ok = tapped("Wi-Fi", [wifi], [wifi], [wifi], [wifi, element("@e2", 0, 100, 90, 40, "Cell", label="Wi-Fi")],
                         timeout="10")
        assert ok and '"ref": "@e2"' in r.stdout and read("tools") == [LIST] * 6 + [CLICK], r  # typed text is not a name: wait
        r, ok = tapped("Name", element("@e1", 0, 0, 50, 20, "TextField", value="Name"), element("@e2", 0, 200, 50, 20, "TextField", value="Name"), by="field")
        assert not ok and "2 elements" in r.stderr and r.stderr.count('"value": "Name"') == 2, r  # the listing shows placeholders
        r = run("tap", '{"label": "Save"}', FAKE_ELEMENTS=listing, FAKE_PORT="0,0,1")  # shared by the time of the click
        assert r.returncode == 1 and read("tools") == [LIST, LIST], r
        r = run("ok", "{}", "tap", '{"name": "Save"}')
        assert r.returncode == 1 and "argument 2" in r.stderr and read("started") == [], r
        for bad in ('{"label": ""}', '{"label": 1}', '{"label": "a", "b": 1}'):  # the tap guard
            r = run("ok", "{}", "tap", bad)
            assert r.returncode == 1 and "takes" in r.stderr and read("started") == [], (bad, r)
        r = run("ok", "{}", "tap", '{"field": "x"}', FAKE_ELEMENTS="[]", MCP_TIMEOUT="2")
        assert "takes" not in r.stderr and "no element has that name" in r.stderr, r  # accepted: it reached the listing
        r = run(click, "{}", MCP_TIMEOUT="soon")
        assert r.returncode == 1 and "MCP_TIMEOUT" in r.stderr and read("started") == [], r

        # clipboard: serves a page, opens it, taps its button, compares what the page read back with the text
        def clipboard(text, read, **env):
            return run("clipboard", json.dumps({"text": text}), FAKE_CLIPBOARD=read, MCP_TIMEOUT="5", **env)

        r = clipboard("stub-token_1", "stub-token_1")
        assert r.returncode == 0 and "[clipboard] 12 characters on the clipboard, read back and equal" in r.stdout, r
        assert re.fullmatch(rf"simctl openurl {dev} http://127\.0\.0\.1:\d+/", read("openurl")[0]) and len(read("openurl")) == 1, read("openurl")
        assert read("tools")[3:] == [click, LIST], read("tools")  # the prompt check, two settling listings, the tap, the read-back
        assert 'var t="stub-token_1";' in open(os.path.join(tmp, "page")).read()
        r = clipboard("a</script><b>", "a</script><b>")  # the text can't end the page's script
        page = open(os.path.join(tmp, "page")).read()
        assert r.returncode == 0 and page.count("</script>") == 1 and 'var t="a\\u003c/script>\\u003cb>";' in page, (r, page)
        r = clipboard("stub", "other")  # the page read something else: the clipboard is not set
        assert r.returncode == 1 and "the page read ['read:other'], not the text" in r.stdout, r
        r = clipboard("stub", "never")  # the page never answered
        assert r.returncode == 1 and "the page read nothing, not the text" in r.stdout, r
        r = clipboard("stub", "stub", FAKE_XCRUN_FAIL="1")  # openurl fails: no tap
        assert r.returncode == 1 and "openurl" in r.stderr and "Unable to boot" in r.stderr and read("tools") == [LIST], (r, read("tools"))
        r = clipboard("stub", "stub", FAKE_XCRUN_HANG="1")  # openurl hangs: stops at the limit, no tap
        assert r.returncode == 1 and "openurl" in r.stderr and "gave no answer within 5 s" in r.stderr and read("tools") == [LIST], (r, read("tools"))
        r = clipboard("stub", "stub", FAKE_XCRUN_HANG="1", MCP_DEADLINE="3")  # the run's cap ends it first
        assert r.returncode == 1 and "the run's 3 s ran out during openurl" in r.stderr and read("tools") == [LIST], (r, read("tools"))
        r = clipboard("stub", "stub", FAKE_PORT="3")  # a real iPhone has no openurl
        assert r.returncode == 1 and "simulators only" in r.stderr and read("openurl") == [], r
        for bad in ('{"text": "a b"}', '{"text": ""}', '{"text": 1}', '{"x": "a"}'):
            r = run("ok", "{}", "clipboard", bad)
            assert r.returncode == 1 and "takes" in r.stderr and read("started") == [], (bad, r)

        def alive(pid):
            try:
                os.kill(pid, 0)
                return True
            except ProcessLookupError:
                return False

        def left_alive(pids):
            """The pids still alive after up to 10 s: a SIGKILLed process stays an unreaped zombie, which kill(pid, 0) still
            finds, until launchd reaps it, slower under load."""
            deadline = time.monotonic() + 10
            while True:
                left = [int(pid) for pid in pids if alive(int(pid))]
                if not left or time.monotonic() >= deadline:
                    return left
                time.sleep(0.05)

        def timed(*args, cap, **env):
            start = time.monotonic()
            r = run(*args, **env)
            assert time.monotonic() - start < cap, (time.monotonic() - start, r)
            assert read("pids") and not left_alive(read("pids")), read("pids")  # no orphans
            return r

        # timeouts: a hang ends in time, and kills the server's whole process group
        r = timed("ok", "{}", "hang", "{}", "ok", "{}", MCP_TIMEOUT="2", cap=10, server=wrapped)
        assert r.returncode == 1 and "[hang] no answer within 2 s" in r.stdout and read("tools") == [LIST, "ok", LIST, "hang"], r
        r = timed(click, "{}", FAKE_PORT="4", FAKE_WARMUP_HANG="1", MCP_TIMEOUT="2", cap=10, server=wrapped)
        assert r.returncode == 1 and read("tools") == [LIST] and read("mobilecli"), r  # no retry after a timeout
        assert "[warm-up] no answer within 2 s" in r.stdout and "Agent won't start" in r.stderr, r
        r = run(click, "{}", FAKE_PORT="4", FAKE_WARMUP_FAILS="2", FAKE_INSTALL='{"status":"error"}',
                FAKE_INSTALL_CODE="1")
        assert r.returncode == 1 and 'exited 1:\n  {"status":"error"}' in r.stderr, r
        r = timed(click, "{}", FAKE_PORT="4", FAKE_WARMUP_HANG="1", FAKE_INSTALL="hang", MCP_TIMEOUT="2",
                  cap=14)  # SIGTERM lets mobilecli print its error
        assert r.returncode == 1 and "no answer within 2 s, so mcp.py stopped it" in r.stderr, r
        assert '"error":"context canceled"' in r.stderr and "mcp.py stopped it" in r.stderr, r
        r = timed("ok", "{}", FAKE_INIT_HANG="1", MCP_TIMEOUT="2", cap=10, server=wrapped)
        assert r.returncode == 1 and "didn't answer initialize within 2 s" in r.stderr and read("tools") == [], r
        # a signal to mcp.py (TaskStop, Ctrl-C) stops the server's process group, and an install that ignores SIGTERM
        wrap = shlex.quote(sys.executable) + ' ' + shlex.quote(cli) + ' "$@"; exit $?'  # no backslash inside an f-string: Python 3.9
        installing = {"FAKE_PORT": "4", "FAKE_WARMUP_HANG": "1", "MCP_TIMEOUT": "2", "FAKE_INSTALL": "deaf",
                      "MCP_MOBILECLI": f"sh -c {shlex.quote(wrap)} sh"}
        for sig, code, extra, n in ((signal.SIGTERM, 143, installing, 2), (signal.SIGINT, 130, {}, 1),
                                    (signal.SIGTERM, 143, {}, 1)):
            clear()
            p = subprocess.Popen([sys.executable, __file__, "hang", "{}"], env=env_for(MCP_SERVER=wrapped, **extra),
                                 stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            deadline = time.monotonic() + 10
            while len(read("pids")) < n and time.monotonic() < deadline:  # the server (the warm-up's), the install
                time.sleep(0.05)
            p.send_signal(sig)
            out, err = p.communicate(timeout=10)
            left = left_alive(read("pids"))
            for pid in left:
                os.kill(pid, signal.SIGKILL)  # a deaf one would linger: don't leave it behind
            assert p.returncode == code and "Traceback" not in err and len(read("pids")) == n, (sig, p.returncode, err)
            assert not left, (sig, left)
        # the run's cap: no tool starts after it, and a hang ends at it
        r = timed("ok", "{}", "hang", "{}", "ok", "{}", MCP_TIMEOUT="30", MCP_DEADLINE="3", cap=9, server=wrapped)
        assert r.returncode == 1 and "the run's 3 s ran out during hang" in r.stderr and read("tools") == [LIST, "ok", LIST, "hang"], r
        # the 2nd port check ends late; 2.5 s stays under port()'s 5 s floor
        r = run("ok", "{}", "ok", "{}", FAKE_PORT_SLEEP="0,2.5", MCP_DEADLINE="2.5")
        assert r.returncode == 1 and "ran out before ok" in r.stderr and read("tools") == [LIST], r
        r = run(click, "{}", FAKE_PORT_SLEEP="8", MCP_DEADLINE="1")
        assert r.returncode == 1 and "ran out during the port check" in r.stderr and read("tools") == [], r
        r = timed(click, "{}", FAKE_PORT="4", FAKE_WARMUP_HANG="1", MCP_TIMEOUT="30", MCP_DEADLINE="3", cap=9,
                  server=wrapped)
        assert r.returncode == 1 and "ran out during the warm-up" in r.stderr and read("mobilecli") == [], r
        r = timed(click, "{}", FAKE_PORT="4", FAKE_WARMUP_FAILS="2", FAKE_INSTALL="hang", MCP_TIMEOUT="30",
                  MCP_DEADLINE="3", cap=12)  # the install gets what is left of the run
        assert r.returncode == 1 and "mcp.py stopped it" in r.stderr and "within 30 s" not in r.stderr, r
        for bad in ("soon", "0", "-5"):
            r = run(click, "{}", MCP_DEADLINE=bad)
            assert r.returncode == 1 and "MCP_DEADLINE" in r.stderr and read("started") == [], r
        # an earlier call's install still runs for this device: wait for it, start no second one
        def earlier_install(mode):
            clear()
            q = subprocess.Popen([sys.executable, cli, "agent", "install", "--device", dev],
                                 env={**os.environ, "FAKE_DIR": tmp, "FAKE_INSTALL": mode}, stdout=subprocess.DEVNULL)
            deadline = time.monotonic() + 10
            while not read("mobilecli") and time.monotonic() < deadline:
                time.sleep(0.05)
            return q
        q = earlier_install("hang")
        r = run(click, "{}", FAKE_PORT="4", MCP_TIMEOUT="2")
        q.terminate(), q.wait()
        assert r.returncode == 1 and "still runs" in r.stderr and read("tools") == [], r
        assert read("mobilecli") == [], r  # run() cleared the earlier one's line: no second install
        q = earlier_install("slow")
        r = run(click, "{}", FAKE_PORT="4,0", MCP_TIMEOUT="15")
        q.wait()
        assert r.returncode == 0 and read("tools") == [LIST, click] and read("ports") == [f"port {dev}"] * 3, r
        r = run(click, "{}", click, "{}", FAKE_PORT="3")
        assert r.returncode == 0 and read("tools") == [LIST, click, LIST, click] and read("ports") == [f"port {dev}"], r
        plain = os.path.join(tmp, "simulator-644")  # a copy that lost its executable bit
        with open(plain, "w") as f:
            f.write(FAKE_SIMULATOR % sys.executable)
        r = run(click, "{}", SIMULATOR_BIN=plain)
        assert r.returncode == 0 and read("tools") == [LIST, click] and read("ports") == [f"port {dev}"] * 2, r
        r = run(click, "{}", SIMULATOR_BIN=os.path.join(tmp, "missing"))
        assert r.returncode == 1 and "missing" in r.stderr and read("tools") == [], r
    with tempfile.TemporaryDirectory() as empty:  # the script's own guard, run for real: no credential in reach
        for args, want in ((["--help"], 0), (["--no-such-option"], 2)):
            r = subprocess.run([sys.executable, os.path.abspath(__file__), *args], capture_output=True, text=True, cwd=empty,
                               env={**os.environ, "HOME": empty}, timeout=30)
            if r.returncode != want or (want == 0 and not r.stdout.strip()):
                raise AssertionError(f"{args}: exit {r.returncode}, stdout {r.stdout!r}")
    print("self-test OK")


def main():
    device = os.environ.get("MCP_DEVICE", "")
    argv = sys.argv[1:]
    if not argv or len(argv) % 2 or not device:
        sys.exit(__doc__)
    calls = []
    for n, (tool, raw) in enumerate(zip(argv[::2], argv[1::2]), 1):
        try:
            args = json.loads(raw)
        except ValueError as e:
            sys.exit(f"mcp.py: argument {n} ({tool}) is not JSON: {e}. Nothing was run.")
        if not isinstance(args, dict):
            sys.exit(f"mcp.py: argument {n} ({tool}) must be a JSON object, like '{{}}'. Nothing was run.")
        (key, value), = args.items() if len(args) == 1 else ((None, None),)
        if tool == "tap" and not (key in ("label", "field") and isinstance(value, str) and value):
            sys.exit(f"""mcp.py: argument {n} (tap) takes '{{"label": "…"}}' or '{{"field": "<placeholder>"}}'. Nothing was run.""")
        if tool == "clipboard" and not (key == "text" and isinstance(value, str) and re.fullmatch(r"\S+", value)):
            sys.exit(f"""mcp.py: argument {n} (clipboard) takes '{{"text": "<one word, no whitespace>"}}'. Nothing was run.""")
        calls.append((tool, args))
    simulator = os.environ.get("SIMULATOR_BIN") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "simulator")
    guard = True  # until `port` says this is no simulator
    try:
        limit = float(os.environ.get("MCP_TIMEOUT") or 60)
    except ValueError:
        sys.exit(f"mcp.py: $MCP_TIMEOUT must be a number of seconds, not {os.environ['MCP_TIMEOUT']!r}. Nothing was run.")
    try:
        total = min(DEADLINE, float(os.environ.get("MCP_DEADLINE") or DEADLINE))
    except ValueError:
        total = 0
    if total <= 0:
        sys.exit(f"mcp.py: $MCP_DEADLINE must be a positive number of seconds, not {os.environ['MCP_DEADLINE']!r}. "
                 f"Nothing was run.")
    end = time.monotonic() + total

    def until(seconds):
        """The deadline for a wait of seconds, within the run's cap."""
        return min(time.monotonic() + seconds, end)

    def over():
        return time.monotonic() >= end

    def ran_out(when):
        stop(1, f"mcp.py: the run's {total:g} s ran out {when}: ran no further tool. Split the tools across calls.")

    server = shlex.split(os.environ.get("MCP_SERVER", f"npx -y {MOBILE_MCP}"))
    log = tempfile.TemporaryFile("w+")
    # own process group: npx leaves mobile-mcp (node) behind otherwise, its agent start still in flight
    # (mobilecli's shared daemon runs in a session of its own, so it survives)
    proc = subprocess.Popen(server, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True,
                            start_new_session=True, env=ENV)
    lines = queue.Queue()  # the server's stdout, read on a thread so every wait can time out; None at EOF

    def pump():
        for l in proc.stdout:
            lines.put(l)
        lines.put(None)

    threading.Thread(target=pump, daemon=True).start()
    installing = []  # the mobilecli install, while it runs: a signal stops it too

    def killpg(p, sig):
        """Returns whether p's process group was still there."""
        try:
            os.killpg(p.pid, sig)
            return True
        except (ProcessLookupError, PermissionError):
            return False

    def on_signal(sig, _):
        # SIGKILL at once, no grace: TaskStop SIGKILLs this script about 1.5 s after its SIGTERM (G-SRV-5)
        for p in [proc, *installing]:
            killpg(p, signal.SIGKILL)
        sys.stdout.flush()
        print(f"mcp.py: stopped by {signal.Signals(sig).name}: killed the server and any agent install too.",
              file=sys.stderr)
        sys.exit(128 + sig)

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    def kill(p, grace):
        """SIGTERM to p's process group, SIGKILL after grace seconds."""
        killpg(p, signal.SIGTERM)  # the group may be gone: p may still need reaping
        try:
            p.wait(timeout=grace)
        except subprocess.TimeoutExpired:
            killpg(p, signal.SIGKILL) or p.kill()
            p.wait()

    def close_stdin():
        try:
            proc.stdin.close()
        except OSError:  # BrokenPipeError from flushing what a dead server never read
            pass

    def shutdown():
        close_stdin()
        kill(proc, 2)

    def stop(code, *lines):
        shutdown()
        sys.stdout.flush()  # the results so far come before the reason for stopping
        print(*lines, sep="\n", file=sys.stderr)
        sys.exit(code)

    def died(what):
        close_stdin()
        try:
            proc.wait(timeout=5)  # sets the exit code this message names
        except subprocess.TimeoutExpired:
            pass
        kill(proc, 2)  # npx may have exited and left mobile-mcp behind
        log.seek(0)
        tail = log.read().splitlines()[-20:]
        print(f"mcp.py: server exited (code {proc.returncode}) before answering {what}", *tail, sep="\n",
              file=sys.stderr)
        sys.exit(1)

    def call(id, method, params, what, deadline):
        """Returns the answer, or None when none came before deadline (time.monotonic())."""
        try:
            proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": id, "method": method, "params": params}) + "\n")
            proc.stdin.flush()
        except BrokenPipeError:
            died(what)
        while True:
            try:
                line = lines.get(timeout=max(0, deadline - time.monotonic()))
            except queue.Empty:
                return None
            if line is None:
                died(what)
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            if isinstance(msg, dict) and msg.get("id") == id:
                return msg

    ids = iter(range(1, 1 << 30))

    def tool_call(tool, args, label, deadline, texts=None):
        """Prints the result under [label] (or, on success, collects it in texts); returns whether it failed, or None
        when it timed out."""
        msg = call(next(ids), "tools/call", {"name": tool, "arguments": {"device": device, **args}}, tool, deadline)
        if msg is None:
            print(f"[{label}] no answer within {limit:g} s")
            return None
        if "error" in msg:
            print(f"[{label}] ERROR {msg['error']}")
            return True
        failed = bool(msg["result"].get("isError"))
        for part in msg["result"].get("content", []):
            text = part.get("text") or f"<{part.get('type')}>"
            if texts is None or failed:
                print(f"[{label}] {text}")
            else:
                texts.append(text)
        return failed

    def agent_wont_start():
        """Stops the server, asks mobilecli itself to install the agent, and stops with its answer."""
        shutdown()
        cli = shlex.split(os.environ.get("MCP_MOBILECLI", f"npx -y {MOBILECLI}")) + ["agent", "install", "--device", device]
        out = tempfile.TemporaryFile("w+")
        install_limit = round(max(1, min(INSTALL_TIMEOUT, limit, end - time.monotonic())), 1)
        p = subprocess.Popen(cli, stdout=out, stderr=subprocess.STDOUT, text=True, start_new_session=True, env=ENV)
        installing.append(p)
        try:
            p.wait(timeout=install_limit)
            result = f"exited {p.returncode}"
        except subprocess.TimeoutExpired:  # SIGTERM first: mobilecli then prints its error
            kill(p, 5)
            result = (f"gave no answer within {install_limit:g} s, so mcp.py stopped it (a \"context canceled\" "
                      f"below is that stop, not the cause)")
        installing.remove(p)
        out.seek(0)
        answer = out.read().strip().splitlines()[-10:]
        sys.stdout.flush()
        print(f"mcp.py: the warm-up failed: tapped nothing. "
              f"`MOBILECLI_HOME={shlex.quote(ENV['MOBILECLI_HOME'])} {shlex.join(cli)}` {result}:",
              *(f"  {l}" for l in answer or ["(no output)"]), sep="\n", file=sys.stderr)
        if p.returncode == 0:
            q = port()
            if q.returncode == 0:
                agent_started()
            if q.returncode != 4:
                port_failed(q)
        stop(1, "mcp.py: the agent won't start. Next: G-SIM-12, \"Agent won't start\" (skill ios-app-pipeline, reference/gotchas-simulator.md).")

    def agent_started():
        stop(4, f"mcp.py: the agent is up now, and its start left the App behind the Home Screen (G-SIM-1): "
                f"tapped nothing. Relaunch the App, then run this command again:",
             f"  xcrun simctl launch {device} <bundle id>")

    def port():
        try:  # through the interpreter: a copy that lost its executable bit still runs
            return subprocess.run([sys.executable, simulator, "port", device], capture_output=True, text=True,
                                  timeout=max(5, until(limit) - time.monotonic()))  # 5: it takes < 1 s
        except subprocess.TimeoutExpired:
            if over():
                ran_out("during the port check")
            stop(1, f"mcp.py: `{simulator} port {device}` took over {limit:g} s: tapped nothing, ran no further tool.")

    def port_failed(p):
        stop(1, p.stderr.strip() or p.stdout.strip(), f"mcp.py: `{simulator} port {device}` exited {p.returncode}: "
                                                      f"tapped nothing, ran no further tool. If your bin/simulator predates "
                                                      f"exit 4, copy both blueprint scripts again (devices.md, Simulators).")

    def installs():
        """PIDs of an `agent install` for this device (mobile-mcp's or an earlier mcp.py's) still running."""
        return subprocess.run(["pgrep", "-f", f"agent install --device {device}( |$)"], capture_output=True,
                              text=True).stdout.split()

    def check_port():
        """Returns False on a real device (no more checks needed); stops on anything but a clear port."""
        if not os.path.exists(simulator):
            stop(1, f"mcp.py: {simulator} is missing, so the port can't be checked: tapped nothing. Copy the "
                    f"blueprint's files/bin/simulator next to mcp.py (skill ios-app-pipeline, devices.md).")
        p = port()
        if p.returncode == 0:
            return True
        if p.returncode == 3:
            return False
        if p.returncode == 4 and installs():
            deadline = until(limit)
            while installs() and time.monotonic() < deadline:
                time.sleep(0.5)
            if pids := installs():
                stop(1, f"mcp.py: an `agent install` for {device} that an earlier call left running (pid "
                        f"{', '.join(pids)}) still runs: tapped nothing, started no second one. Run this command "
                        f"again once it has ended.")
            return check_port()
        if p.returncode == 4:
            deadline = until(limit)  # both tries share it
            result = tool_call(LIST, {}, "warm-up", deadline)
            if result is True:  # an error answer gets one retry; a timeout (None) does not
                result = tool_call(LIST, {}, "warm-up", deadline)
            if result is None and over():
                ran_out("during the warm-up")
            if result is not False:  # still failing, or no answer in time
                agent_wont_start()
            agent_started()
        port_failed(p)

    handled = {}  # button -> title of the prompt this run answered with it

    def before_tool(tool):
        nonlocal guard
        if guard:
            guard = check_port()
        if over():
            ran_out(f"before {tool}")

    def answer_prompts(taps):
        """Answers known prompts until the screen is clear, before every tool; before a tap (taps) it also stops on a
        status-bar-only screen."""
        answered = {}  # title -> times answered in this call
        settle_by = 0
        while True:
            before_tool(LIST)
            msg = call(next(ids), "tools/call", {"name": LIST, "arguments": {"device": device}}, LIST,
                       until(limit))
            if msg is None:
                stop(1, f"mcp.py: checking for an iOS prompt gave no answer within {limit:g} s: tapped nothing.")
            if "error" in msg or msg["result"].get("isError"):
                stop(1, "mcp.py: checking for an iOS prompt failed: tapped nothing.")
            elements = "\n".join(part.get("text", "") for part in msg["result"].get("content", []))
            # mobile-mcp lists the active modal first and its controls in screen coordinates.
            modal = re.search(r'^@\S+ (Sheet|Alert) label="([^"]*)"([^\n]*)', elements, re.MULTILINE)
            if not modal:
                bottoms = [int(y) + int(h) for y, h in re.findall(r'^@\S+ .* at=-?\d+,(-?\d+) size=\d+x(\d+)', elements, re.MULTILINE)]
                if taps and bottoms and max(bottoms) < 50:  # only the status bar (a full-screen WebView at 0,0 reaches lower): the iPad after an alert, where taps are lost
                    stop(1, f"mcp.py: the screen lists only the status bar, so the App takes no taps: tapped nothing. "
                            f"Relaunch it (`xcrun simctl terminate {device} <bundle id>`, then launch) and run this "
                            f"command again.")
                return
            kind, title, row = modal.groups()
            if title == "Save Password?":
                action = "Not Now"
            elif guard and kind == "Alert" and title in (alerts := app_alerts()):
                action = alerts[title]
            else:
                return
            if answered.get(title):
                if time.monotonic() < settle_by:  # maybe still dismissing: read again
                    time.sleep(0.25)
                    continue
                if answered[title] >= 3:  # two links in a row queue two alerts; a third answer means it won't go
                    stop(1, f'mcp.py: {title} persisted after "{action}": ran no further tool.')
            frame = r' at=(-?\d+),(-?\d+) size=(\d+)x(\d+)'
            bounds = re.search(frame, row)
            controls = re.split(r'^@\S+ (?:Alert|Sheet) ', elements[modal.end():], maxsplit=1, flags=re.MULTILINE)[0]
            targets = []
            if bounds:
                left, top, width, height = map(int, bounds.groups())
                for button in re.finditer(rf'^@\S+ Button label="{action}".*{frame}', controls, re.MULTILINE):
                    x, y, w, h = map(int, button.groups())
                    if left <= x and top <= y and x + w <= left + width and y + h <= top + height:
                        targets.append({"x": x + w // 2, "y": y + h // 2})
            if len(targets) != 1:
                stop(1, f'mcp.py: could not locate one "{action}" button inside {title}: requested tap withheld.')
            before_tool(action)
            dismissed = tool_call(CLICK, targets[0], action, until(limit))
            if dismissed is not False:
                stop(1, f'mcp.py: could not answer {title}: ran no further tool.')
            print(f'mcp.py: answered {title} with "{action}".')
            answered[title] = answered.get(title, 0) + 1
            handled[action] = title
            settle_by = until(2)
            time.sleep(0.5)

    def run_tool(tool, args, texts=None):
        """One guarded tool call; stops when the run or the answer's time is up."""
        before_tool(tool)  # before every tool: whatever call starts the agent hides the App (G-SIM-1), and any tool may tap
        result = tool_call(tool, args, tool, until(limit), texts)
        if result is None and over():
            ran_out(f"during {tool}")
        if result is None:
            stop(1, f"mcp.py: {tool} gave no answer within {limit:g} s: ran no further tool. Raise $MCP_TIMEOUT "
                    f"only for a tool that is slow by nature.")
        return result

    def screen(what, tail):
        """The screen's elements (mobile-mcp's JSON listing); stops with tail when it can't be read."""
        texts = []
        if run_tool(LIST, {"format": "json"}, texts):
            stop(1, f"mcp.py: {what}: the screen couldn't be listed: {tail}")
        try:
            return json.loads(texts[0][texts[0].index("["):])
        except (ValueError, IndexError):
            stop(1, f"mcp.py: {what}: the screen listing wasn't JSON: {tail} It began: {''.join(texts)[:200]!r}")

    def tap(by, label, settle=SETTLE):
        """Taps the element of that name (`by` is "label", or "field" for an empty text field's placeholder); returns whether the click failed."""
        def spot(e):
            c = e["coordinates"]
            return c["x"] + c["width"] / 2, c["y"] + c["height"] / 2

        def holds(e, point):
            c = e["coordinates"]
            return 0 <= point[0] - c["x"] <= c["width"] and 0 <= point[1] - c["y"] <= c["height"]

        def kind(e):
            return str(e.get("type")).rsplit(".", 1)[-1]

        def keys(e):  # what the listing shows: a field's `value` too, so the caller sees what to pass as `field`
            return NAMES + ("value",) if kind(e) in FIELDS else NAMES

        def matches(elements):
            def named(e):
                return label == e.get("value") if by == "field" else label in [e.get(k) for k in NAMES]

            every = sorted((e for e in elements if named(e) and (by == "label" or kind(e) in FIELDS)),
                           key=lambda e: e["coordinates"]["width"] * e["coordinates"]["height"])
            found = []  # smallest first: an element around one already found is the same control
            for e in every:
                if not any(holds(e, spot(f)) for f in found):
                    found.append(e)
            # a heading may share its button's name; a control holding the match makes it one too
            controls = [f for f in found if any(kind(m) in CONTROLS and holds(m, spot(f)) for m in every)]
            return controls if len(found) > 1 and len(controls) == 1 else found

        deadline, last = until(min(limit, settle)), None
        while True:
            elements = screen(f"tap {label!r}", "tapped nothing, ran no further tool.")
            found = matches(elements)
            now = spot(found[0]) if len(found) == 1 else None
            still = now is not None and now == last
            # a moving match gets a second listing even when the first one outlasted the deadline
            if still or time.monotonic() >= deadline and (now is None or last is not None):
                break
            last = now
            time.sleep(0.5)
        if len(found) != 1:
            there = [f"  {e['type']} {json.dumps({k: e[k] for k in keys(e) if e.get(k)}, ensure_ascii=False)} at "
                     f"{spot(e)[0]:g},{spot(e)[1]:g}" for e in found or elements if any(e.get(k) for k in keys(e))]
            head = f"{len(found)} elements apart have" if found else "no element has"
            if not found and label in handled:  # tapped Open by hand after `simctl openurl`
                head = f'answered {handled[label]} with "{label}" already: drop the tap. No element has'
            stop(1, f"mcp.py: tap {label!r}: {head} that name: tapped nothing, ran no further tool. "
                    f"{'They are' if found else 'On screen'}:", *there or ["  (no named elements)"])
        if not still:
            stop(1, f"mcp.py: tap: {label!r} kept moving for {min(limit, settle):g} s: tapped nothing, ran no further "
                    f"tool.")
        x, y = spot(found[0])
        print(f"[tap] {label!r}: {found[0]['type']} at {x:g},{y:g}")
        return run_tool(CLICK, {"ref": found[0]["ref"]} if found[0].get("ref") else {"x": x, "y": y})

    def clipboard(text):
        """Puts text on the simulator's clipboard through a page in Safari and checks it; returns whether it failed."""
        if not guard:
            stop(1, "mcp.py: clipboard works on simulators only (it opens Safari with `xcrun simctl openurl`): ran nothing.")
        button = f"Copy to clipboard {os.urandom(2).hex()}"  # the page's one button, plus a code per run: the last run's page may still be up
        server = serve(text, button)
        try:
            url = f"http://127.0.0.1:{server.server_port}/"
            if over():
                ran_out("before the clipboard page was opened")
            wait = until(limit) - time.monotonic()  # within the run's cap, never longer
            try:
                opened = subprocess.run([XCRUN, "simctl", "openurl", device, url], capture_output=True, text=True,
                                        timeout=wait)
            except subprocess.TimeoutExpired:
                if over():
                    ran_out("during openurl")
                stop(1, f"mcp.py: `xcrun simctl openurl {device}` gave no answer within {wait:.0f} s: ran no further tool.")
            if opened.returncode:
                stop(1, f"mcp.py: `xcrun simctl openurl {device} {url}` failed: {opened.stderr.strip()}",
                     "ran no further tool.")
            if tap("label", button, settle=60):  # Safari moves the page once while it loads, and a listing takes 7-20 s then
                return True
            deadline, shown = until(min(limit, SETTLE)), set()
            while not shown and time.monotonic() < deadline:  # the page answers a moment after the tap
                time.sleep(0.5)
                shown = {str(e[k]) for e in screen("clipboard", "ran no further tool.") for k in NAMES
                         if str(e.get(k, "")).startswith(("read:", "error:"))}
        finally:
            server.shutdown()
        if shown == {"read:" + text}:
            print(f"[clipboard] {len(text)} characters on the clipboard, read back and equal")
            return False
        print(f"[clipboard] the page read {sorted(shown) or 'nothing'}, not the text: the clipboard is not set")
        return True

    if call(0, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                              "clientInfo": {"name": "mcp.py", "version": "0"}}, "initialize",
            until(limit)) is None:
        stop(1, f"mcp.py: the server didn't answer initialize within {limit:g} s: ran no tool.")
    try:
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
    except BrokenPipeError:
        died("notifications/initialized")

    failed = False
    for tool, args in calls:
        answer_prompts(tool in TAP_TOOLS or tool in ("tap", "clipboard"))
        if tool == "tap":
            failed |= tap(*args.popitem())
        elif tool == "clipboard":
            failed |= clipboard(args["text"])
        else:
            failed |= run_tool(tool, args)

    shutdown()
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    if sys.argv[1:2] in (["--help"], ["-h"]):  # before anything runs: an unknown option must never start the real work
        sys.exit(print(__doc__.strip()))
    if sys.argv[1:2] and sys.argv[1].startswith("-") and sys.argv[1] != "--self-test":
        sys.exit(print(f"{sys.argv[0]}: unknown option {sys.argv[1]}; see --help", file=sys.stderr) or 2)
    self_test() if sys.argv[1:] == ["--self-test"] else main()
