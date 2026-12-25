#!/usr/bin/env python3
"""The part every App's bin/stub-server shares: start, port, sign-ins that outlive a restart, a PDF, --help.

    bin/stub_base.py --self-test    # in a temp folder, on free ports

A copy from the ios-app-pipeline blueprint, kept current by its `catch-up`: a change goes into the blueprint, the App's
pages into its bin/stub-server, which starts from this:

    #!/usr/bin/env python3
    \"\"\"What it plays, its paths and its switches: --help prints this.\"\"\"
    import sys
    sys.dont_write_bytecode = True  # before the import: no bin/__pycache__
    import stub_base
    from stub_base import ROOT, TURBO, sessions
    PORT = 0

    class Handler(stub_base.Handler):
        def do_GET(self): ...

    def serve(port):
        global PORT
        server = stub_base.serve(port, Handler)
        PORT = server.server_address[1]
        return server

    if __name__ == "__main__":
        stub_base.main(__doc__, serve, lambda: f"Stub <App> on http://127.0.0.1:{PORT}", self_test)

Python 3.9 compatible, standard library only (a CI runner has no ~/.claude/skills).
"""
import glob, os, socket, socketserver, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # the App's repo


def gem_js(gem, file):
    """A gem's JavaScript file on this Mac, Homebrew's Ruby first, or None."""
    tail = f"lib/ruby/gems/*/gems/{gem}-*/app/assets/javascripts/{file}"
    return next((p for base in ("/opt/homebrew", os.path.expanduser("~/.local/share/mise/installs/ruby/*"))
                 for p in sorted(glob.glob(f"{base}/{tail}"), reverse=True)), None)


TURBO = os.environ.get("TURBO_JS") or gem_js("turbo-rails", "turbo.min.js")


class Sessions:
    """The sign-ins given out: a set (`add`, `discard`, `clear`, `in`) that main() keeps in tmp/stub-tokens, one per line,
    so a restart keeps the app signed in. Until load() it lives in memory only: a self-test never touches that file."""

    def __init__(self):
        self.path, self.tokens, self.lock = None, set(), threading.Lock()

    def load(self, path):
        self.path = path
        if os.path.exists(path):
            with open(path) as f:
                self.tokens = set(f.read().split())

    def write(self, mode, tokens):
        if self.path:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
            with open(self.path, mode) as f:
                f.writelines(f"{t}\n" for t in tokens)

    def add(self, token):
        with self.lock:
            self.tokens.add(token)
            self.write("a", [token])  # appended: a second stub's sign-ins in this checkout stay in the file, until either stub signs someone out

    def discard(self, token):
        with self.lock:
            self.tokens.discard(token)
            self.write("w", self.tokens)

    def clear(self):
        with self.lock:
            self.tokens.clear()
            self.write("w", [])

    def __contains__(self, token):
        return token in self.tokens


sessions = Sessions()


class Handler(BaseHTTPRequestHandler):
    """Plumbing only; the App's subclass has do_GET and do_POST, and overrides what its site answers differently."""

    def log_message(self, fmt, *args):
        host = getattr(self, "headers", {}).get("Host")  # a malformed request line is logged before there are headers
        sys.stdout.write(f"{time.strftime('%H:%M:%S')} {host} {fmt % args}\n")  # one write: threads don't mix lines
        sys.stdout.flush()

    def send(self, status, body=b"", type="text/html; charset=utf-8", headers=()):
        self.send_response(status)
        for k, v in headers:
            self.send_header(k, v)
        if body:
            self.send_header("Content-Type", type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def redirect(self, location, headers=(), status=None):
        self.send(status or (303 if self.command == "POST" else 302), headers=[("Location", location), *headers])

    @property
    def cookies(self):
        return dict(c.strip().split("=", 1) for c in self.headers.get("Cookie", "").split(";") if "=" in c)


def make_pdf(text):
    """A one-page PDF with a correct xref table: Quick Look shows a blank page without one."""
    stream = f"BT /F1 18 Tf 20 70 Td ({text}) Tj ET".encode()
    objs = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
            b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 144]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>",
            b"<</Length %d>>stream\n%s\nendstream" % (len(stream), stream), b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"]
    out, offsets = b"%PDF-1.4\n", []
    for i, obj in enumerate(objs, 1):
        offsets.append(len(out))
        out += b"%d 0 obj%sendobj\n" % (i, obj)
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % o for o in offsets)
    return out + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)


class Server(ThreadingHTTPServer):
    def server_bind(self):  # HTTPServer's looks the name up with socket.getfqdn, which took 35 s on a Mac (harness-gotchas G-SRV-6)
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


class ServerV6(Server):
    address_family = socket.AF_INET6


def serve(port, handler, ipv6=False):
    """The bound server on 127.0.0.1 (port 0: a free one), for the caller's serve_forever(). `ipv6`: a stub that also plays
    Cloudflare Access answers on ::1 at the same port too, already running (rails-hotwire-native/reference/ios.md, "The
    stub's address is `127.0.0.1`"). A port that an address refuses ends the stub."""
    try:
        server = Server(("127.0.0.1", port), handler)
        port = server.server_address[1]
        if ipv6:
            threading.Thread(target=ServerV6(("::1", port), handler).serve_forever, daemon=True).start()
        return server
    except OSError as e:
        sys.exit(f"port {port} is taken ({e.strerror})")


def main(doc, serve, first_line, self_test=None):
    """The command line. `serve(port)` returns the bound server; `first_line()`, called after it, names the URL: the check
    docs read the port from the first line of output."""
    args = sys.argv[1:]
    if args in (["--help"], ["-h"]):
        print(doc.strip())
    elif args == ["--self-test"]:
        if not self_test:
            sys.exit("this stub-server has no self-test")
        self_test()
    elif serve and (not args or (len(args) == 1 and args[0].isdecimal() and int(args[0]) < 65536)):
        sessions.load(os.path.join(ROOT, "tmp", "stub-tokens"))
        server = serve(int(args[0]) if args else 0)
        print(first_line(), flush=True)
        if not TURBO:
            print("warning: no turbo.min.js found; set TURBO_JS", flush=True)
        server.serve_forever()
    else:
        print("usage: bin/stub-server [port] | --self-test | --help", file=sys.stderr)
        sys.exit(2)


# An App's stub-server as small as it gets, for self_test().
SELF_TEST_APP = '''#!/usr/bin/env python3
"""The App's own docstring."""
import sys
sys.dont_write_bytecode = True
import stub_base
from stub_base import sessions

class Handler(stub_base.Handler):
    def do_GET(self):
        token = self.cookies.get("session_id")
        if self.path == "/__logout":
            sessions.clear()
        elif self.path == "/sign-out":
            sessions.discard(token)
        elif token not in sessions:
            return self.redirect("/session/new")
        self.send(200, b"ok")

    def do_POST(self):
        token = self.path.strip("/")
        sessions.add(token)
        self.redirect("/", [("Set-Cookie", f"session_id={token}")])

def self_test():
    sessions.add("from-the-self-test")

if __name__ == "__main__":
    port = []
    def serve(wanted):
        server = stub_base.serve(wanted, Handler, ipv6=IPV6)
        port.append(server.server_address[1])
        return server
    stub_base.main(__doc__, serve, lambda: f"http://127.0.0.1:{port[0]}", self_test)
'''


def self_test():
    import contextlib, http.client, re, shutil, subprocess, tempfile
    with tempfile.TemporaryDirectory() as app:
        os.makedirs(os.path.join(app, "bin"))
        shutil.copy(os.path.abspath(__file__), os.path.join(app, "bin", "stub_base.py"))
        for name, ipv6 in (("stub-server", False), ("stub-access", True)):
            with open(os.path.join(app, "bin", name), "w") as f:
                f.write(SELF_TEST_APP.replace("IPV6", str(ipv6)))
        # without it Python writes no bytecode in any case, and the check at the end proves nothing
        env = {k: v for k, v in os.environ.items() if k != "PYTHONDONTWRITEBYTECODE"}
        cmd = lambda *args, name="stub-server": [sys.executable, os.path.join(app, "bin", name), *map(str, args)]
        run = lambda *args, **kw: subprocess.run(cmd(*args, **kw), capture_output=True, text=True, timeout=30, env=env)

        @contextlib.contextmanager
        def started(*args, **kw):
            stub = subprocess.Popen(cmd(*args, **kw), stdout=subprocess.PIPE, text=True, env=env)
            try:
                first = stub.stdout.readline()
                m = re.search(r"127\.0\.0\.1:(\d+)", first)
                assert m, f"the first line names no port: {first!r}"
                yield int(m[1])
            finally:
                stub.terminate()
                stub.communicate()

        def ask(port, path, token="", method="GET", host="127.0.0.1"):
            conn = http.client.HTTPConnection(host, port, timeout=10)
            conn.request(method, path, headers={"Cookie": f"theme=x; session_id={token}"})
            answer = conn.getresponse()
            answer.read()
            conn.close()
            return answer.status

        r = run("--help")
        assert r.returncode == 0 and r.stdout == "The App's own docstring.\n", r
        assert run("--bogus").returncode == 2 and "usage:" in run("70000").stderr and run("²").returncode == 2
        assert run("--self-test").returncode == 0 and not os.path.exists(os.path.join(app, "tmp")), "a self-test wrote the App's sign-ins"

        with started() as port:  # no tmp/ yet
            with socket.create_connection(("127.0.0.1", port), timeout=10) as c:
                c.sendall(b"FOO\r\n\r\n")
                assert b"400" in c.makefile("rb").read(), "a malformed request line gets no 400"
            assert ask(port, "/", "a") == 302, "a page without a sign-in redirects"
            assert [ask(port, f"/{t}", method="POST") for t in "abc"] == [303] * 3 and ask(port, "/", "a") == 200
        with started(port) as again:  # the same port, at once
            assert again == port and ask(port, "/", "a") == ask(port, "/", "b") == 200, "a restart dropped a sign-in"
            r = run(port)
            assert r.returncode != 0 and f"port {port} is taken" in r.stderr and "Traceback" not in r.stderr, r
            ask(port, "/sign-out", "b")
        with started() as port:
            assert ask(port, "/", "b") == 302 and ask(port, "/", "a") == 200, "one sign-out ends that sign-in alone, also after a restart"
            ask(port, "/__logout")
            assert ask(port, "/", "a") == 302, "the logout left a sign-in"
        with started() as port:
            assert ask(port, "/", "a") == 302, "a sign-in came back after the logout and a restart"

        with started(name="stub-access") as port:
            assert ask(port, "/", host="127.0.0.1") == ask(port, "/", host="::1") == 302, "::1 doesn't answer"
        with socket.socket(socket.AF_INET6) as holder:
            holder.bind(("::1", 0))
            holder.listen()
            port = holder.getsockname()[1]
            r = run(port, name="stub-access")
            assert r.returncode != 0 and f"port {port} is taken" in r.stderr, r
        assert os.listdir(os.path.join(app, "bin")).count("__pycache__") == 0, "bin/__pycache__ was written"

    lookup, socket.getfqdn = socket.getfqdn, lambda *a: sys.exit("server_bind looked a name up (G-SRV-6)")
    try:
        server = serve(0, Handler)
        server.server_close()
        assert server.server_address[0] == "127.0.0.1", "the stub listens on more than 127.0.0.1"
    finally:
        socket.getfqdn = lookup

    pdf = make_pdf("Stub")
    start = int(re.search(rb"startxref\n(\d+)\n%%EOF\n$", pdf)[1])
    assert pdf[start:].startswith(b"xref\n0 6\n"), "startxref"
    offsets = [int(o) for o in re.findall(rb"(\d{10}) 00000 n ", pdf)]
    assert len(offsets) == 5 and all(pdf[o:].startswith(b"%d 0 obj" % i) for i, o in enumerate(offsets, 1)), offsets
    print("ok  stub_base self-test")


if __name__ == "__main__":
    main(__doc__, None, None, self_test)  # no server of its own: a port gets the usage
