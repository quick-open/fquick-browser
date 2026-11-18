#!/usr/bin/env bash
# build.sh — build FQuick Browser from the pinned Firefox ESR source.
#
#   build.sh [srcdir]        default ../../gecko/firefox-<ver>
#
# Run fetch-source.sh first. Same rule as quick-mail/build.sh: this script is
# the ONLY thing that writes into the source tree, and everything of ours in it
# (branding, mozconfig, patches, default prefs) is installed FROM this repo on
# every run, so re-extracting the tarball loses nothing.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

VER="$(awk -F= '/^firefox_version=/{print $2}' "$HERE/pin.txt" | tr -d ' \r')"
[ -n "$VER" ] || { echo "no firefox_version in pin.txt" >&2; exit 1; }
SRC="${1:-$HERE/../../gecko/firefox-${VER%esr}}"
[ -f "$SRC/browser/moz.configure" ] || { echo "not a Firefox tree: $SRC (run fetch-source.sh)" >&2; exit 1; }
SRC="$(cd "$SRC" && pwd)"

export MOZBUILD_STATE_PATH="${MOZBUILD_STATE_PATH:-$(cd "$SRC/.." && pwd)/.mozbuild}"
export SHELL="${SHELL:-/bin/bash}"
# Rust from Ubuntu's archive (pin.txt rust_apt_packages); everything else is
# found in MOZBUILD_STATE_PATH. mach must not try to download toolchains or
# Python packages: the build box proxy would refuse, and a build that depends
# on a download is not reproducible anyway.
RUSTDIR="$(ls -d /usr/lib/rust-1.91/bin 2>/dev/null || true)"
[ -x "$RUSTDIR/rustc" ] || { echo "rustc-1.91 not installed (see pin.txt)" >&2; exit 1; }
export PATH="$RUSTDIR:$MOZBUILD_STATE_PATH/cbindgen:$MOZBUILD_STATE_PATH/node/bin:$MOZBUILD_STATE_PATH/nasm:$PATH"
export MACH_BUILD_PYTHON_NATIVE_PACKAGE_SOURCE=none
export MOZ_NOSPAM=1 MOZ_AUTOMATION_NO_TELEMETRY=1 DISABLE_TELEMETRY=1

echo "== FQuick Browser build =="
echo "   source:   $SRC"
echo "   mozbuild: $MOZBUILD_STATE_PATH"
echo "   rustc:    $(rustc --version)"

echo "== installing branding =="
python3 "$HERE/branding/make-branding.py" "$SRC"

echo "== installing mozconfig =="
cp "$HERE/mozconfig" "$SRC/mozconfig"
grep -q "with-app-name=fquickbrowser" "$SRC/mozconfig" \
  || { echo "mozconfig lost --with-app-name=fquickbrowser" >&2; exit 1; }

echo "== applying patches =="
python3 "$HERE/patches/apply-patches.py" "$SRC"

echo "== mach build (this is the long one) =="
cd "$SRC"
./mach build
./mach package

# Assert on the BUILT ARTIFACT, not on the config we passed in.
OBJ="$SRC/obj-fquickbrowser"
APP="$OBJ/dist/fquickbrowser"
[ -x "$APP/fquickbrowser" ] || { echo "no packaged app at $APP" >&2; exit 1; }
grep -q '^Vendor=QuickOpen$' "$APP/application.ini" || { echo "application.ini vendor is not QuickOpen" >&2; exit 1; }
grep -q '^Name=FQuickBrowser$' "$APP/application.ini" || { echo "application.ini name is not FQuickBrowser" >&2; exit 1; }
echo "== built: $APP ($(du -sh "$APP" | cut -f1)) =="
echo
echo "Next:  packaging/build-deb.sh     # -> dist/quickopen-fquick-browser_*.deb"
