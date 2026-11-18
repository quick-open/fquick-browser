#!/usr/bin/env python3
"""Create browser/branding/fquickbrowser in a Firefox tree.

    make-branding.py <srcdir>

The directory starts as a copy of upstream's `unofficial` branding (the
build-system files: moz.build, jar.mn, installer scripts) and then every piece
of identity in it is replaced with ours: name strings, the icon ladder and the
About artwork, all rendered from ../fquick-browser.svg. Nothing from Mozilla's
official branding (browser/branding/official) is read.
"""
import pathlib
import shutil
import subprocess
import sys

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent
NAME = "FQuick Browser"
MPL = ("# This Source Code Form is subject to the terms of the Mozilla Public\n"
       "# License, v. 2.0. If a copy of the MPL was not distributed with this\n"
       "# file, You can obtain one at http://mozilla.org/MPL/2.0/.\n\n")


def main() -> None:
    src = pathlib.Path(sys.argv[1]).resolve()
    base = src / "browser/branding/unofficial"
    dest = src / "browser/branding/fquickbrowser"
    assert base.is_dir(), f"no {base}"
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(base, dest)

    svg = REPO / "fquick-browser.svg"
    master = dest / ".master.png"
    subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", str(svg), "-o", str(master)], check=True)
    icon = Image.open(master).convert("RGBA")
    n = 0
    for png in sorted(dest.rglob("*.png")):
        if png == master:
            continue
        w, h = Image.open(png).size
        side = min(w, h)
        canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        canvas.paste(icon.resize((side, side), Image.LANCZOS), ((w - side) // 2, (h - side) // 2))
        canvas.save(png)
        n += 1
    master.unlink()

    (dest / "content/about-logo.svg").write_text(svg.read_text())
    wordmark = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 372 99">'
                '<text x="0" y="70" font-family="sans-serif" font-weight="700" '
                'font-size="60" fill="context-fill #20123a">FQuick</text></svg>\n')
    (dest / "content/about-wordmark.svg").write_text(wordmark)
    (dest / "content/firefox-wordmark.svg").write_text(wordmark)

    (dest / "configure.sh").write_text(
        MPL + f'MOZ_APP_DISPLAYNAME="{NAME}"\nMOZ_MACBUNDLE_ID="fquickbrowser"\n')
    en = dest / "locales/en-US"
    (en / "brand.ftl").write_text(
        MPL +
        "## FQuick Browser brand names. Built from the Firefox open-source\n"
        "## project; not Firefox, and not produced or endorsed by Mozilla.\n\n"
        "-brand-shorter-name = FQuick\n"
        f"-brand-short-name = {NAME}\n"
        f"-brand-shortcut-name = {NAME}\n"
        f"-brand-full-name = {NAME}\n"
        f"-brand-product-name = {NAME}\n"
        "-vendor-short-name = QuickOpen\n"
        'trademarkInfo = { " " }\n')
    (en / "brand.properties").write_text(
        MPL + f"brandShorterName=FQuick\nbrandShortName={NAME}\nbrandFullName={NAME}\n")
    pref = dest / "pref/firefox-branding.js"
    text = pref.read_text()
    assert "nightly.mozilla.org" in text, "branding prefs changed upstream"
    pref.write_text(text.replace("https://nightly.mozilla.org", "https://quickopen.ai/"))
    left = [str(p.relative_to(dest)) for p in dest.rglob("*")
            if p.is_file() and p.suffix in {".js", ".ftl", ".properties", ".sh"}
            and "mozilla.org" in p.read_text(errors="ignore").replace("mozilla.org/MPL", "")]
    assert not left, f"Mozilla addresses left in branding: {left}"
    print(f"branding: {dest.relative_to(src)} ({n} images re-rendered)")


if __name__ == "__main__":
    main()
