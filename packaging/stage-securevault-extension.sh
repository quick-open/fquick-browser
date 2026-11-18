#!/usr/bin/env bash
# stage-securevault-extension.sh — pre-install the SecureVault Autofill
# extension into an fquick-browser package stage.
#
#   packaging/stage-securevault-extension.sh <stage-root>
#
# Installs, into <stage-root>:
#   /opt/fquick-browser/browser/extensions/securevault@quickopen.ai.xpi
#   /usr/lib/mozilla/native-messaging-hosts/com.securevault.autofill.json
#
# WHY THIS SHAPE. The extension is the same code Quick Browser ships
# (repos/securevault/extension); only the manifest differs, because Gecko
# identifies an extension by an ID string in the manifest instead of a public
# key, and runs the background script as an event page instead of a service
# worker. It is TRUSTED BY PLACEMENT: the browser is built with
# --with-unsigned-addon-scopes=app, so an add-on inside the application's own
# directory needs no Mozilla signature, is enabled without a prompt and cannot
# be replaced from a profile. That directory is written only by this package,
# and the package is authenticated by the signed apt repository. Add-ons a user
# installs still need a valid signature.
#
# The native-messaging host manifest names exactly this extension ID, so the
# SecureVault app answers this extension and no other. Gecko reads system host
# manifests from /usr/lib/mozilla/native-messaging-hosts whatever the product
# is called (the directory name is compiled in; nothing is contacted). The
# host itself (/opt/quickopen/securevault/nativehost/svhost) comes from the
# quickopen-securevault package. Pairing with the vault is unchanged and still
# needs the PIN shown by the SecureVault app: reaching the host is not
# permission to read from the vault.
#
# PUBLISH GATE (fails the build, never warns): the ID in the extension
# manifest, the XPI file name and the host manifest's allowed_extensions must
# be identical.
set -euo pipefail

STAGE="${1:?usage: stage-securevault-extension.sh <stage-root>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPOS="$(cd "$HERE/../.." && pwd)"
EXT_SRC="$REPOS/securevault/extension"
EXT_ID="securevault@quickopen.ai"
HOST_PATH="/opt/quickopen/securevault/nativehost/svhost"

[ -f "$EXT_SRC/manifest.json" ] || { echo "no extension source at $EXT_SRC"; exit 1; }
command -v zip >/dev/null || { echo "zip missing (apt install zip)" >&2; exit 1; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp -a "$EXT_SRC/." "$WORK/"
find "$WORK" \( -name '__pycache__' -o -name '*.pyc' \) -prune -exec rm -rf {} +

python3 - "$WORK/manifest.json" "$EXT_ID" <<'PY'
import json, sys
path, ext_id = sys.argv[1], sys.argv[2]
m = json.load(open(path))
assert m["manifest_version"] == 3, "extension is no longer MV3 — review the Gecko variant"
assert m["background"] == {"service_worker": "background.js"}, "background entry changed"
m.pop("key", None)                     # Chromium's ID mechanism
m.pop("minimum_chrome_version", None)
m["background"] = {"scripts": ["background.js"]}   # Gecko: event page
m["browser_specific_settings"] = {"gecko": {
    "id": ext_id,
    "strict_min_version": "140.0",
    "data_collection_permissions": {"required": ["none"]},
}}
json.dump(m, open(path, "w"), indent=2)
print(f"   gecko manifest: {m['name']} {m['version']} id={ext_id}")
PY

DEST="$STAGE/opt/fquick-browser/browser/extensions"
mkdir -p "$DEST" "$STAGE/usr/lib/mozilla/native-messaging-hosts"
XPI="$DEST/$EXT_ID.xpi"
rm -f "$XPI"
# deterministic archive: fixed order and timestamps, no extra fields
( cd "$WORK" && find . -type f | LC_ALL=C sort | TZ=UTC xargs touch -d '2026-01-01 00:00:00' \
  && find . -type f | LC_ALL=C sort | sed 's|^\./||' | TZ=UTC zip -X -q -9 "$XPI" -@ )

HOSTM="$STAGE/usr/lib/mozilla/native-messaging-hosts/com.securevault.autofill.json"
cat > "$HOSTM" <<JSON
{
  "name": "com.securevault.autofill",
  "description": "SecureVault Autofill host",
  "path": "$HOST_PATH",
  "type": "stdio",
  "allowed_extensions": [
    "$EXT_ID"
  ]
}
JSON
chmod 0644 "$XPI" "$HOSTM"

# ---- gate: one ID everywhere
python3 - "$XPI" "$HOSTM" "$EXT_ID" <<'PY'
import json, sys, zipfile
xpi, hostm, ext_id = sys.argv[1:4]
m = json.loads(zipfile.ZipFile(xpi).read("manifest.json"))
got = m["browser_specific_settings"]["gecko"]["id"]
assert got == ext_id, f"manifest id {got!r} != {ext_id!r}"
assert xpi.endswith(f"/{ext_id}.xpi"), "xpi file name does not match the id"
h = json.load(open(hostm))
assert h["allowed_extensions"] == [ext_id], f"host manifest allows {h['allowed_extensions']}"
assert "allowed_origins" not in h, "allowed_origins is the Chromium key"
names = zipfile.ZipFile(xpi).namelist()
for need in ("manifest.json", "background.js", "content.js", "popup.html", "popup.js"):
    assert need in names, f"{need} missing from the xpi"
print(f"   gate ok: {ext_id} v{m['version']} ({len(names)} files), host manifest pins it")
PY
