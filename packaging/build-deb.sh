#!/usr/bin/env bash
# build-deb.sh — package the built FQuick Browser as quickopen-fquick-browser.
#
#   packaging/build-deb.sh [outdir] [distdir]
#
#   outdir   default <repo>/dist
#   distdir  default <src>/obj-fquickbrowser/dist   (run build.sh first)
#
# SHAPE (same as quickopen-quick-mail)
#   quickopen-fquick-browser  Architecture: amd64
#     /opt/fquick-browser/...                 the built application
#     /opt/fquick-browser/distribution/policies.json     managed privacy policy
#     /opt/fquick-browser/browser/extensions/securevault@quickopen.ai.xpi
#     /usr/lib/mozilla/native-messaging-hosts/com.securevault.autofill.json
#     /usr/bin/fquick-browser                 launcher wrapper
#     /usr/share/applications/fquick-browser.desktop
#     /usr/share/icons/hicolor/<size>/apps/{fquick-browser,quickopen-fquick-browser}.png
#     /usr/share/doc/quickopen-fquick-browser/{NOTICE,LICENSING.md,licenses/}
#
# Depends are computed with dpkg-shlibdeps against the real binary, never
# hand-written (see quick-mail/packaging/build-deb.sh for why).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
OUT="${1:-$REPO/dist}"

VER="$(awk -F= '/^firefox_version=/{print $2}' "$REPO/pin.txt" | tr -d ' \r')"
[ -n "$VER" ] || { echo "no firefox_version in pin.txt" >&2; exit 1; }
SRC="$REPO/../../gecko/firefox-${VER%esr}"
DIST="${2:-$SRC/obj-fquickbrowser/dist}"
# The upstream release IS the product version — a browser's version number
# is a security claim, so it must name the release its fixes came from. REV
# distinguishes a repackage of the same source.
REV="${FQUICK_BROWSER_DEB_REV:-1}"
DEB_VERSION="${VER}-${REV}"
PKG="quickopen-fquick-browser"

command -v dpkg-deb >/dev/null || { echo "dpkg-deb missing (apt install dpkg-dev)" >&2; exit 1; }
# `mach package` output (dist/fquickbrowser) is the canonical shippable tree:
# stripped, omni.ja built, dev-only binaries dropped — 276 MB. dist/bin is the
# raw build tree: 2.7 GB, unstripped libxul, no omni.ja at all, and carrying
# xpcshell/certutil/ssltunnel that must never reach a user. Prefer the packaged
# tree; fall back to dist/bin only if `mach package` was not run.
APPDIR="$DIST/fquickbrowser"
[ -x "$APPDIR/fquickbrowser" ] && PKGSRC="mach package tree" || {
  APPDIR="$DIST/bin"; PKGSRC="raw build tree (run ./mach package for a smaller deb)"; }
[ -x "$APPDIR/fquickbrowser" ] || {
  echo "no built app at $DIST/{fquickbrowser,bin}/fquickbrowser — run ./build.sh first" >&2; exit 1; }

echo "== $PKG $DEB_VERSION"
echo "   from $APPDIR ($PKGSRC)"

STAGE="$OUT/stage"
rm -rf "$STAGE"
OPT="$STAGE/opt/fquick-browser"
mkdir -p "$OPT" "$STAGE/DEBIAN" "$STAGE/usr/bin" \
         "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/doc/$PKG" \
         "$STAGE/usr/share/icons/hicolor/scalable/apps"

# ---------------------------------------------------------------- the payload
# The packaged tree is the runnable application (binary, omni.ja, libxul, the
# gtk/wayland glue). Copy it wholesale rather than allow-listing: an allow-list
# would silently drop a component on the next ESR. Note omni.ja exists ONLY
# after `mach package` — in dist/bin the chrome is still unpacked, which is why
# that fallback path yields a far bigger, non-canonical package.
cp -a "$APPDIR/." "$OPT/"
# strip the staged binaries, never the ones in the build tree
if command -v strip >/dev/null; then
  find "$OPT" -maxdepth 1 -type f \( -name 'fquickbrowser' -o -name '*.so' \) \
    -exec strip --strip-unneeded {} + 2>/dev/null || true
fi
# build leftovers that are not part of a shipped app
rm -rf "$OPT/gtest" "$OPT/tests" "$OPT"/*.chk

# ------------------------------------------------------- managed privacy policy
# Second layer behind the compiled-in defaults (and in front of the network
# guard): the policy engine reads <appdir>/distribution/policies.json.
mkdir -p "$OPT/distribution"
install -m 0644 "$REPO/distribution/policies.json" "$OPT/distribution/policies.json"
python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$OPT/distribution/policies.json" \
  || { echo "policies.json does not parse" >&2; exit 1; }

# ------------------------------------------------ the SecureVault extension
"$HERE/stage-securevault-extension.sh" "$STAGE"

# ------------------------------------------------------------ release gates
# Assert on the PACKAGED application, not on what the build was asked to do.
command -v unzip >/dev/null || { echo "unzip missing" >&2; exit 1; }
GATE="$(mktemp -d)"
( cd "$GATE" && { unzip -qq -o "$OPT/omni.ja" 'modules/AppConstants.sys.mjs' 2>/dev/null || true; } \
  && { unzip -qq -o "$OPT/browser/omni.ja" 'defaults/preferences/firefox.js' 2>/dev/null || true; } )
AC="$GATE/modules/AppConstants.sys.mjs"; FJ="$GATE/defaults/preferences/firefox.js"
[ -s "$AC" ] && [ -s "$FJ" ] || { echo "!! could not read AppConstants / firefox.js from omni.ja" >&2; exit 1; }
gate() { grep -q -- "$2" "$1" || { echo "!! release gate failed: $3" >&2; exit 1; }; }
gate "$AC" 'remote-settings.invalid'              "Remote Settings server is still compiled in"
gate "$AC" 'MOZ_UNSIGNED_APP_SCOPE: true'         "app-scope add-ons would need a Mozilla signature"
# MOZ_DATA_REPORTING is "telemetry or health report or crash reporter or
# Normandy" (toolkit/moz.configure), so false here proves all four are off.
gate "$AC" 'MOZ_DATA_REPORTING: false'            "data reporting is compiled in"
gate "$AC" 'MOZ_NORMANDY: false'                  "Normandy (remote experiments) is compiled in"
gate "$AC" 'MOZ_UPDATER: false'                   "the self-updater is compiled in"
gate "$AC" 'MOZ_CRASHREPORTER: false'             "the crash reporter is compiled in"
gate "$FJ" 'fquick.addons.allow_mozilla_updates'  "FQuick default prefs are not in firefox.js"
if grep -q 'firefox.settings.services.mozilla.com' "$AC"; then
  echo "!! release gate failed: AppConstants still names Mozilla's settings server" >&2; exit 1; fi
grep -q 'FQuickGuard\|fquick.addons.allow_mozilla_updates' "$OPT/libxul.so" \
  || { echo "!! release gate failed: network guard is not in libxul.so" >&2; exit 1; }
rm -rf "$GATE"
echo "   release gates ok (no settings server, no reporting, guard present)"

# ---------------------------------------------------------- AppArmor profile
# Ubuntu 24.04+ sets kernel.apparmor_restrict_unprivileged_userns=1, and Gecko
# builds its content-process sandbox from unprivileged user namespaces. Without
# a profile granting `userns` the browser still starts but logs
# "CanCreateUserNamespace() unshare: EPERM" and runs with a weaker sandbox
# (seen on the build box, 2026-11-18). Same shape as Ubuntu's own
# /etc/apparmor.d/firefox: unconfined, plus the one permission. Shipped in the
# package (not only by the OS build) so machines that get FQuick Browser
# through apt are covered too; postinst loads it.
mkdir -p "$STAGE/etc/apparmor.d"
cat > "$STAGE/etc/apparmor.d/fquick-browser" <<'AA'
# FQuick Browser: allow the content sandbox to create user namespaces.
abi <abi/4.0>,
include <tunables/global>

profile fquick-browser /opt/fquick-browser/fquickbrowser flags=(unconfined) {
  userns,

  include if exists <local/fquick-browser>
}
AA
chmod 0644 "$STAGE/etc/apparmor.d/fquick-browser"
echo "/etc/apparmor.d/fquick-browser" > "$STAGE/DEBIAN/conffiles"
cat > "$STAGE/DEBIAN/postinst" <<'POSTINST'
#!/bin/sh
set -e
if [ "$1" = configure ] && command -v apparmor_parser >/dev/null 2>&1 \
   && [ -d /sys/kernel/security/apparmor ]; then
  apparmor_parser -r -T -W /etc/apparmor.d/fquick-browser 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications 2>/dev/null || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
fi
exit 0
POSTINST
cat > "$STAGE/DEBIAN/postrm" <<'POSTRM'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
  if command -v apparmor_parser >/dev/null 2>&1 && [ -f /etc/apparmor.d/fquick-browser ]; then
    apparmor_parser -R /etc/apparmor.d/fquick-browser 2>/dev/null || true
  fi
fi
exit 0
POSTRM
chmod 0755 "$STAGE/DEBIAN/postinst" "$STAGE/DEBIAN/postrm"

# ---------------------------------------------------------------- the wrapper
cat > "$STAGE/usr/bin/fquick-browser" <<'WRAP'
#!/bin/sh
# FQuick Browser launcher
exec /opt/fquick-browser/fquickbrowser "$@"
WRAP
chmod 0755 "$STAGE/usr/bin/fquick-browser"

# ------------------------------------------------------- desktop entry + icons
install -m 0644 "$REPO/applications/fquick-browser.desktop" \
        "$STAGE/usr/share/applications/fquick-browser.desktop"

# The full hicolor ladder, under BOTH names. The desktop entry uses the themed
# quickopen-* name; the OS build used to sed that in after install, so a package
# upgrade silently reverted it — ship the alias here instead.
for size in 16 24 32 48 64 128 256; do
  d="$STAGE/usr/share/icons/hicolor/${size}x${size}/apps"
  mkdir -p "$d"
  python3 - "$REPO/fquick-browser.png" "$d" "$size" <<'PY'
import sys
from PIL import Image
src, d, size = sys.argv[1], sys.argv[2], int(sys.argv[3])
im = Image.open(src).convert("RGBA").resize((size, size), Image.LANCZOS)
for n in ("fquick-browser", "quickopen-fquick-browser"):
    im.save(f"{d}/{n}.png")
PY
done
# A scalable SVG is mandatory: with only Fixed-size raster dirs the icon is
# unresolvable at any size the theme does not declare — every custom panel
# height and HiDPI scale (field defect H). Quick Mail once shipped with no
# SVG anywhere, which is why it was still a lightning bolt.
for n in fquick-browser quickopen-fquick-browser; do
  install -m 0644 "$REPO/fquick-browser.svg" \
    "$STAGE/usr/share/icons/hicolor/scalable/apps/$n.svg"
done

# ---------------------------------------------------------------- the licences
# Installed TWICE, deliberately. AIQuick OS ships path-exclude=/usr/share/doc/*
# in /etc/dpkg/dpkg.cfg.d, which strips all of /usr/share/doc at unpack time. A
# licence file the target OS deletes on install is not shipped — so the
# authoritative copy lives beside the binary in /opt, which no path-exclude
# touches, and the /usr/share/doc copy stays for Debian convention elsewhere.
# MPL-2.0 obliges us to carry these; do not drop them.
for f in NOTICE LICENSING.md; do
  install -m 0644 "$REPO/$f" "$STAGE/usr/share/doc/$PKG/$f"
  install -m 0644 "$REPO/$f" "$OPT/$f"
done
cp -a "$REPO/licenses" "$STAGE/usr/share/doc/$PKG/licenses"
cp -a "$REPO/licenses" "$OPT/licenses"

# ---------------------------------------------------------------- the control
echo "   computing Depends with dpkg-shlibdeps"
SHLIBDEPS=""
if command -v dpkg-shlibdeps >/dev/null; then
  TMPD="$(mktemp -d)"
  mkdir -p "$TMPD/debian"
  printf 'Source: %s\nPackage: %s\nArchitecture: amd64\n' "$PKG" "$PKG" \
    > "$TMPD/debian/control"
  : > "$TMPD/debian/substvars"
  # EVERY shipped object gets analyzed, not just the launcher. `fquickbrowser` is a
  # ~570 KB stub that dlopens libxul via dependentlibs.list, so on its own it
  # yields "libc6, libgcc-s1, libstdc++6" — a package that installs on stock
  # noble and then will not start. GTK, NSS, pango and the X libraries are all
  # reached through libxul.so.
  #
  # -l points at the staged app dir so the bundled libs resolve each other
  # (libsoftokn3 -> libmozsqlite3); without it dpkg-shlibdeps errors out
  # entirely and SHLIBDEPS silently ends up short.
  #
  # This needs the RUNTIME libraries installed on the packaging host: the build
  # links against the sysroot in .mozbuild, so a headless box can BUILD FQuick
  # Browser and still be unable to resolve libgtk-3.so.0 to a package. If Depends
  # comes back suspiciously thin, that is the cause — install libgtk-3-0t64.
  ( cd "$TMPD" && dpkg-shlibdeps -O --ignore-missing-info -l"$OPT" \
      "$OPT/fquickbrowser" "$OPT"/*.so 2>/dev/null ) > "$TMPD/out" || true
  SHLIBDEPS="$(sed -n 's/^shlibs:Depends=//p' "$TMPD/out" | head -1)"
  rm -rf "$TMPD"
fi
# A non-empty answer is not a correct answer. The failure that actually happened
# was a SHORT list, not an empty one, and short sails straight past an empty
# check into a package that installs and then will not start. A browser that
# cannot resolve GTK is not shippable, so treat a toolkit-less result as no
# result at all.
case "$SHLIBDEPS" in
  *libgtk-3-0*) : ;;
  *) [ -z "$SHLIBDEPS" ] || echo "   !! Depends has no GTK — packaging host is missing runtime libs"
     SHLIBDEPS="" ;;
esac
if [ -z "$SHLIBDEPS" ]; then
  echo "   !! dpkg-shlibdeps produced nothing usable — falling back to a static list"
  echo "      (verify with: dpkg -I <deb> and a test install on stock noble)"
  SHLIBDEPS="libc6, libstdc++6, libgcc-s1, libglib2.0-0t64, libnss3, libnspr4, libdbus-1-3, libgtk-3-0t64, libx11-6, libxext6, libxdamage1, libxfixes3, libxcomposite1, libxrandr2, libpango-1.0-0, libcairo2, libfreetype6, libfontconfig1, libasound2t64"
fi

INSTALLED_SIZE=$(du -sk "$STAGE" | cut -f1)
TAGLINE="$(python3 -c "import json;print(json.load(open('$REPO/.quickopen.json'))['tagline'])")"

cat > "$STAGE/DEBIAN/control" <<EOF
Package: $PKG
Version: $DEB_VERSION
Section: web
Priority: optional
Architecture: amd64
Maintainer: QuickOpen <help@quickpod.io>
Depends: $SHLIBDEPS
Installed-Size: $INSTALLED_SIZE
Recommends: quickopen-securevault
Provides: www-browser, gnome-www-browser
Description: FQuick Browser — private web browser
 $TAGLINE
 .
 Built from the Firefox open-source project (MPL-2.0). Not Firefox, and
 neither produced nor endorsed by Mozilla.
EOF

mkdir -p "$OUT"
DEB="$OUT/${PKG}_${DEB_VERSION}_amd64.deb"
chmod -R go-w "$STAGE"   # never ship group/other-writable files, whatever the source tree or umask was
fakeroot dpkg-deb --build "$STAGE" "$DEB" >/dev/null 2>&1 \
  || dpkg-deb --build --root-owner-group "$STAGE" "$DEB" >/dev/null
rm -rf "$STAGE"
echo "   built $(basename "$DEB") ($(du -h "$DEB" | cut -f1))"

echo
echo "Next:"
echo "  packaging/verify-egress.py $DEB     # PROVE a fresh profile contacts nobody"
