#!/usr/bin/env bash
# Fetch the pinned Firefox ESR source and the build tools for FQuick Browser.
#
#   fetch-source.sh [workdir]     default ../../gecko
#
# Verified against the SHA256SUMS published beside the tarball. Same shape as
# quick-mail/fetch-source.sh.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${1:-$HERE/../../gecko}"
mkdir -p "$WORK"; WORK="$(cd "$WORK" && pwd)"
pin() { awk -F= -v k="$1" '$1==k{print substr($0,length(k)+2)}' "$HERE/pin.txt" | tr -d '\r'; }

VER="$(pin firefox_version)"; URL="$(pin source_url)"
[ -n "$VER" ] && [ -n "$URL" ] || { echo "pin.txt incomplete"; exit 1; }
TAR="$WORK/firefox-$VER.source.tar.xz"
SRC="$WORK/firefox-${VER%esr}"   # the tarball top dir drops the esr suffix

echo "== FQuick Browser source: $VER"
if [ ! -s "$TAR" ]; then
  echo "== downloading $(basename "$TAR")"
  curl -fL --retry 3 -A quickopen-build -o "$TAR.part" "$URL"
  mv "$TAR.part" "$TAR"
fi
echo "== verifying against upstream SHA256SUMS"
curl -fsSL --retry 3 -A quickopen-build -o "$WORK/SHA256SUMS" "${URL%/source/*}/SHA256SUMS"
WANT="$(grep "source/$(basename "$TAR")\$" "$WORK/SHA256SUMS" | awk '{print $1}' | head -1)"
[ -n "$WANT" ] || { echo "tarball not in SHA256SUMS"; exit 1; }
GOT="$(sha256sum "$TAR" | awk '{print $1}')"
[ "$WANT" = "$GOT" ] || { echo "SHA256 MISMATCH: want $WANT got $GOT"; exit 1; }
echo "   sha256 ok"
if [ ! -d "$SRC" ]; then
  echo "== extracting (~5 GB)"
  tar -xJf "$TAR" -C "$WORK"
fi
[ -f "$SRC/browser/moz.configure" ] || { echo "not a Firefox source tree: $SRC"; exit 1; }

# ---- build tools -------------------------------------------------------------
# clang, node, nasm, pkgconf and the two sysroots are the ones Quick Mail's
# build already bootstrapped (../../mail/.mozbuild); they are copied, not
# shared, so each product keeps a reproducible tool set.
MB="$WORK/.mozbuild"; MAILMB="$WORK/../mail/.mozbuild"
mkdir -p "$MB/cbindgen"
for d in clang node nasm pkgconf sysroot-wasm32-wasi dump_syms; do
  [ -e "$MB/$d" ] && continue
  [ -e "$MAILMB/$d" ] || { echo "missing tool $d (no $MAILMB/$d)"; exit 1; }
  cp -a "$MAILMB/$d" "$MB/$d"
done
CB="$MB/cbindgen/cbindgen"
if ! "$CB" --version 2>/dev/null | grep -q " $(pin cbindgen_version)\$"; then
  curl -fsSL --retry 3 -o "$CB.part" "$(pin cbindgen_url)"
  echo "$(pin cbindgen_sha256)  $CB.part" | sha256sum -c >/dev/null
  mv "$CB.part" "$CB"; chmod +x "$CB"
fi
for p in $(pin rust_apt_packages); do
  dpkg -s "$p" >/dev/null 2>&1 || { echo "install the Rust toolchain first: sudo apt-get install $(pin rust_apt_packages)"; exit 1; }
done
echo "== source ready: $SRC"
echo "== tools ready:  $MB (+ $(pin rust_apt_packages) from apt)"
