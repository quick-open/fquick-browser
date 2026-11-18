#!/usr/bin/env python3
"""Dual-theme screenshots of FQuick Browser for the portal listing.

    shots/capture-fquick-browser.py [deb-or-appdir] [outdir]

Same X-level approach as quick-browser/shots/capture-quick-browser.py (Xvfb,
no window manager, screen = window size, grab with `import`). What differs:

  * THEME IS A PREF. ui.systemUsesDarkTheme in the throwaway profile makes the
    default theme and the pages follow dark or light.
  * about: PAGES CAN BE PASSED ON THE COMMAND LINE, so nothing is typed.
  * THE PACKAGED APPLICATION IS PHOTOGRAPHED: a .deb argument is extracted and
    run from there, with its policies and the preinstalled SecureVault button,
    so the listing shows what users get.

about:license earns its place for the same reason chrome://credits does in
Quick Browser: a reachable licence page is how the MPL attribution is met.
The web scene is quickopen.ai, our own property, reached through the build
box proxy when one is set.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse

REPO = pathlib.Path(__file__).resolve().parent.parent
DISPLAY = ":95"
WIN_W, WIN_H = 1600, 1000
SCENES = [("1", "https://quickopen.ai/"),
          ("2", "about:addons"),
          ("3", "about:license")]


def main() -> int:
    target = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else
                          sorted((REPO / "dist").glob("quickopen-fquick-browser_*_amd64.deb"))[-1]).resolve()
    out = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else
                       REPO / "../../publish/screenshots/fquick-browser").resolve()
    out.mkdir(parents=True, exist_ok=True)
    work = pathlib.Path(tempfile.mkdtemp(prefix="fquick-shots-"))
    if target.suffix == ".deb":
        subprocess.run(["dpkg-deb", "-x", str(target), str(work / "root")], check=True)
        app = work / "root/opt/fquick-browser"
    else:
        app = target
    binary = app / "fquickbrowser"
    assert binary.is_file(), binary

    xvfb = subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", f"{WIN_W}x{WIN_H}x24", "-dpi", "96"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(2)
    proxy = os.environ.get("https_proxy") or os.environ.get("HTTPS_PROXY") or ""
    env = {k: v for k, v in os.environ.items() if "proxy" not in k.lower()}
    env.update(DISPLAY=DISPLAY, LANG="en_US.UTF-8", MOZ_ENABLE_WAYLAND="0")
    env.pop("WAYLAND_DISPLAY", None)
    rc = 0
    try:
        for scene, url in SCENES:
            for theme in ("light", "dark"):
                home = work / f"home-{scene}-{theme}"
                prof = home / "profile"
                prof.mkdir(parents=True)
                prefs = [('ui.systemUsesDarkTheme', 1 if theme == "dark" else 0),
                         ('browser.shell.checkDefaultBrowser', False),
                         ('browser.tabs.warnOnClose', False),
                         ('datareporting.policy.dataSubmissionPolicyBypassNotification', True)]
                if proxy:
                    u = urllib.parse.urlsplit(proxy)
                    prefs += [('network.proxy.type', 1),
                              ('network.proxy.http', u.hostname), ('network.proxy.http_port', u.port or 3128),
                              ('network.proxy.ssl', u.hostname), ('network.proxy.ssl_port', u.port or 3128)]
                def js(v):
                    return str(v).lower() if isinstance(v, bool) else (str(v) if isinstance(v, int) else f'"{v}"')
                (prof / "user.js").write_text("".join(f'user_pref("{k}", {js(v)});\n' for k, v in prefs))
                e = dict(env, HOME=str(home), XDG_CONFIG_HOME=str(home / ".config"),
                         XDG_CACHE_HOME=str(home / ".cache"))
                proc = subprocess.Popen([str(binary), "--no-remote", "--profile", str(prof),
                                         "--width", str(WIN_W), "--height", str(WIN_H), url],
                                        env=e, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                wid, last, stable = None, None, 0
                end = time.time() + 90
                while time.time() < end:
                    r = subprocess.run(["xdotool", "search", "--onlyvisible", "--class", "fquickbrowser"],
                                       capture_output=True, text=True, env=e)
                    ids = r.stdout.split()
                    if ids:
                        g = subprocess.run(["xdotool", "getwindowgeometry", ids[-1]],
                                           capture_output=True, text=True, env=e).stdout
                        stable = stable + 1 if g == last and g.strip() else 0
                        last = g
                        if stable >= 3:
                            wid = ids[-1]
                            break
                    time.sleep(1)
                if wid:
                    subprocess.run(["xdotool", "windowmove", wid, "0", "0"], env=e, capture_output=True)
                    subprocess.run(["xdotool", "windowsize", wid, str(WIN_W), str(WIN_H)], env=e, capture_output=True)
                    time.sleep(12)
                    dest = out / f"shot-{scene}-{theme}.png"
                    g = subprocess.run(["import", "-display", DISPLAY, "-window", "root", str(dest)],
                                       capture_output=True, text=True)
                    if g.returncode == 0 and dest.is_file():
                        print(f"  wrote {dest.name} ({url})", flush=True)
                    else:
                        print("  !! grab failed", scene, theme, g.stderr[:120]); rc = 1
                else:
                    print("  !! no window for scene", scene, theme); rc = 1
                proc.terminate()
                try:
                    proc.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    proc.kill()
    finally:
        xvfb.terminate()
        shutil.rmtree(work, ignore_errors=True)
    return rc


if __name__ == "__main__":
    sys.exit(main())
