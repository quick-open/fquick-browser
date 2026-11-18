#!/usr/bin/env python3
"""verify-egress.py — PROVE a fresh FQuick Browser profile contacts nobody.

    packaging/verify-egress.py <appdir-or-deb> [--minutes N] [--visit URL]

Runs the packaged browser headless on a brand-new profile whose only way out is
a logging proxy on 127.0.0.1 started by this script. Every host the browser
tries to reach is recorded. The run FAILS if any host other than the page we
ask it to visit shows up.

Two things make a few minutes stand in for days of use:
  * the update-timer manager is told to fire every registered background timer
    within seconds (add-on updates, blocklist, settings sync, telemetry pings
    and the rest all hang off it);
  * a page is visited, so first-navigation triggers (region lookup, captive
    portal, Safe Browsing, favicon and suggestion services) get their chance.

It also checks the profile afterwards: the SecureVault extension must be
installed from the application directory, enabled, and holding its site access.

The proxy forwards ONLY the visited host (through $https_proxy if the box has
one) and refuses everything else, so a failing build cannot actually reach a
third party from the build box while it is being caught.
"""
import argparse
import json
import os
import pathlib
import select
import shutil
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse

EXT_ID = "securevault@quickopen.ai"
seen: dict[str, int] = {}
lock = threading.Lock()
ALLOW: set[str] = set()
UPSTREAM = None


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        try:
            line = self.rfile.readline(65536).decode("latin1").strip()
            parts = line.split()
            if len(parts) < 2:
                return
            method, target = parts[0], parts[1]
            headers = []
            while True:
                h = self.rfile.readline(65536)
                if h in (b"\r\n", b"\n", b""):
                    break
                headers.append(h)
            if method == "CONNECT":
                host, _, port = target.rpartition(":")
            else:
                u = urllib.parse.urlsplit(target)
                host, port = u.hostname or "", str(u.port or 80)
            host = host.strip("[]").lower()
            with lock:
                seen[host] = seen.get(host, 0) + 1
            if host not in ALLOW or method != "CONNECT":
                self.wfile.write(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
                return
            if UPSTREAM:
                up = socket.create_connection(UPSTREAM, timeout=20)
                up.sendall(f"CONNECT {host}:{port} HTTP/1.1\r\nHost: {host}:{port}\r\n\r\n".encode())
                resp = b""
                while b"\r\n\r\n" not in resp:
                    chunk = up.recv(4096)
                    if not chunk:
                        break
                    resp += chunk
                if b" 200" not in resp.split(b"\r\n", 1)[0]:
                    self.wfile.write(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n")
                    return
            else:
                up = socket.create_connection((host, int(port)), timeout=20)
            self.wfile.write(b"HTTP/1.1 200 Connection established\r\n\r\n")
            self.wfile.flush()
            a, b = self.connection, up
            while True:
                r, _, _ = select.select([a, b], [], [], 60)
                if not r:
                    break
                for s in r:
                    data = s.recv(65536)
                    if not data:
                        return
                    (b if s is a else a).sendall(data)
        except Exception:
            pass


class Proxy(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def main() -> int:
    global UPSTREAM
    ap = argparse.ArgumentParser()
    ap.add_argument("target")
    ap.add_argument("--minutes", type=float, default=4)
    ap.add_argument("--visit", default="https://quickopen.ai/robots.txt",
                    help="a page with no third-party resources of its own")
    args = ap.parse_args()

    work = pathlib.Path(tempfile.mkdtemp(prefix="fquick-egress-"))
    target = pathlib.Path(args.target).resolve()
    root = pathlib.Path("/")
    if target.suffix == ".deb":
        subprocess.run(["dpkg-deb", "-x", str(target), str(work / "root")], check=True)
        root = work / "root"
        app = root / "opt/fquick-browser"
    else:
        app = target
    binary = app / "fquickbrowser"
    assert binary.is_file(), f"no browser at {binary}"

    visit_host = urllib.parse.urlsplit(args.visit).hostname
    ALLOW.add(visit_host)
    up = os.environ.get("https_proxy") or os.environ.get("HTTPS_PROXY")
    if up:
        u = urllib.parse.urlsplit(up)
        UPSTREAM = (u.hostname, u.port or 3128)

    srv = Proxy(("127.0.0.1", 0), Handler)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()

    profile = work / "profile"
    profile.mkdir()
    (profile / "user.js").write_text(f'''
user_pref("network.proxy.type", 1);
user_pref("network.proxy.http", "127.0.0.1");
user_pref("network.proxy.http_port", {port});
user_pref("network.proxy.ssl", "127.0.0.1");
user_pref("network.proxy.ssl_port", {port});
user_pref("network.proxy.no_proxies_on", "");
user_pref("network.proxy.allow_hijacking_localhost", true);
user_pref("app.update.timerFirstInterval", 3000);
user_pref("app.update.timerMinimumDelay", 3);
user_pref("browser.shell.checkDefaultBrowser", false);
''')
    home = work / "home"
    home.mkdir()
    env = {k: v for k, v in os.environ.items() if "proxy" not in k.lower()}
    env.update(HOME=str(home), MOZ_HEADLESS="1", XDG_CONFIG_HOME=str(home / ".config"),
               XDG_CACHE_HOME=str(home / ".cache"))
    log = open(work / "browser.log", "wb")
    proc = subprocess.Popen([str(binary), "--headless", "--no-remote", "--profile", str(profile), args.visit],
                            env=env, stdout=log, stderr=subprocess.STDOUT)
    print(f"== running {binary} for {args.minutes} min (proxy 127.0.0.1:{port}, visiting {args.visit})")
    deadline = time.time() + args.minutes * 60
    while time.time() < deadline and proc.poll() is None:
        time.sleep(2)
    crashed = proc.poll() is not None
    if not crashed:
        proc.terminate()
        try:
            proc.wait(20)
        except subprocess.TimeoutExpired:
            proc.kill()
    srv.shutdown()

    ok = True
    if crashed:
        print(f"!! the browser exited by itself (code {proc.returncode}); log: {work/'browser.log'}")
        ok = False
    print("== hosts the browser tried to reach:")
    for h, n in sorted(seen.items()):
        flag = "ok (the visited page)" if h in ALLOW else "UNEXPECTED"
        print(f"   {h:50s} {n:4d}  {flag}")
        ok &= h in ALLOW
    if visit_host not in seen:
        print(f"!! the visited page {visit_host} never reached the proxy — the test did not exercise the network")
        ok = False

    # ---- the SecureVault extension
    try:
        db = json.loads((profile / "extensions.json").read_text())
        sv = [a for a in db["addons"] if a["id"] == EXT_ID]
        assert sv, "not installed"
        a = sv[0]
        assert a["location"] == "app-global", f"location {a['location']}"
        assert a["active"] and not a["userDisabled"] and not a["appDisabled"], \
            f"active={a['active']} userDisabled={a['userDisabled']} appDisabled={a['appDisabled']}"
        print(f"== SecureVault extension: v{a['version']} from {a['location']}, enabled, signedState={a.get('signedState')}")
        perms = a.get("userPermissions") or {}
        origins = set(perms.get("origins") or [])
        ep = profile / "extension-preferences.json"
        if ep.exists():
            origins |= set((json.loads(ep.read_text()).get(EXT_ID) or {}).get("origins") or [])
        if not any(o.startswith("https://") for o in origins):
            print(f"!! SecureVault extension has no site access granted (origins: {sorted(origins)})")
            ok = False
        else:
            print(f"   site access granted: {sorted(origins)}")
    except Exception as ex:
        print(f"!! SecureVault extension check failed: {ex}")
        ok = False

    print("== PASS" if ok else f"== FAIL (work dir kept: {work})")
    if ok:
        shutil.rmtree(work, ignore_errors=True)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
