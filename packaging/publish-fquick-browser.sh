#!/usr/bin/env bash
# Publish FQuick Browser's GitHub release and quickopen.ai listing.
#
#   packaging/publish-fquick-browser.sh
#
# Same route as quick-browser/packaging/publish-quick-browser.sh (native-engine
# apps do not go through publish-app.sh). The apt channel is published
# separately with ca/scripts/build-apt-repo.sh --add <deb> --publish (both
# streams); this script covers GitHub release -> R2 -> portal project, release,
# icon and screenshots. The .deb is the only artifact: installation is
# `apt install quickopen-fquick-browser`.
#
# Credentials are read from files, never from this repo:
#   QUICKOPEN_ADMIN_EMAIL_FILE / QUICKOPEN_ADMIN_PASSWORD_FILE   portal admin
#   R2_ENV_FILE                                                  R2 keys
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
ROOT="$(cd "$REPO/../.." && pwd)"
API="${QUICKOPEN_API:-https://api.quickpod.org/quickopen}"
SECRETS="${QUICKOPEN_SECRETS_DIR:-$HOME/.secrets}"
EMAIL_FILE="${QUICKOPEN_ADMIN_EMAIL_FILE:-$SECRETS/quickopen-admin-email}"
PW_FILE="${QUICKOPEN_ADMIN_PASSWORD_FILE:-$SECRETS/quickopen-admin-password}"
R2_ENV="${R2_ENV_FILE:-$SECRETS/r2-publish.env}"
SLUG=fquick-browser
NAME="FQuick Browser"
VER="$(awk -F= '/^firefox_version=/{print $2}' "$REPO/pin.txt" | tr -d ' \r')"
TAG="v$VER"
DEB="$(ls "$REPO"/dist/quickopen-fquick-browser_${VER}-*_amd64.deb | sort -V | tail -1)"
SHOTS="${SHOTS_DIR:-$ROOT/publish/screenshots/$SLUG}"
ICON="$REPO/fquick-browser.png"

getv(){ awk -F= -v k="$1" '$1==k{v=substr($0,index($0,"=")+1); gsub(/\r/,"",v); print v}' "$R2_ENV" | tail -1; }
say(){ printf '== %s\n' "$*"; }
[ -f "$DEB" ] || { echo "missing deb (run packaging/build-deb.sh)"; exit 1; }
for f in "$EMAIL_FILE" "$PW_FILE" "$R2_ENV" "$ICON"; do [ -s "$f" ] || { echo "missing $f"; exit 1; }; done
say "$NAME $TAG  ($(basename "$DEB"), $(du -h "$DEB" | cut -f1))"

# curl, not urllib: the API edge refuses Python's default client (HTTP 403).
# The body goes through a private temp file so the password is never in argv.
LOGIN="$(mktemp)"; chmod 600 "$LOGIN"
python3 - "$EMAIL_FILE" "$PW_FILE" > "$LOGIN" <<'PY'
import json, sys
print(json.dumps({"email": open(sys.argv[1]).read().strip(), "password": open(sys.argv[2]).read().strip()}))
PY
AT="$(curl -sS -X POST "$API/update/auth/login" -H 'Content-Type: application/json' -d @"$LOGIN" \
      | python3 -c "import json,sys;print(json.load(sys.stdin).get('authToken',''))")"
rm -f "$LOGIN"
[ -n "$AT" ] || { echo "portal login failed"; exit 1; }

# 1. GitHub release (the repo itself is pushed by hand: push is a public act)
NOTES="Quick OS 1.0.3+ / Ubuntu 24.04+: \`sudo apt update && sudo apt install quickopen-fquick-browser\` from the AIQuick repository, or install the attached .deb.

Built from the Firefox ESR $VER open-source project (MPL-2.0) with every Mozilla contact removed; the SecureVault Autofill extension is preinstalled. Not Firefox, and neither produced nor endorsed by Mozilla."
SUMS="$(mktemp -d)/SHA256SUMS"
( cd "$(dirname "$DEB")" && sha256sum "$(basename "$DEB")" ) > "$SUMS"
gh release view "$TAG" --repo "quick-open/$SLUG" >/dev/null 2>&1 \
  && gh release upload "$TAG" "$DEB" "$SUMS" --repo "quick-open/$SLUG" --clobber >/dev/null \
  || gh release create "$TAG" "$DEB" "$SUMS" --repo "quick-open/$SLUG" \
       --title "$NAME $VER" --notes "$NOTES" >/dev/null
echo "   github release ok"

# 2. R2 + release record
export R2_ACCOUNT_ID="$(getv R2_ACCOUNT_ID)" AWS_ACCESS_KEY_ID="$(getv R2_ACCESS_KEY_ID)" AWS_SECRET_ACCESS_KEY="$(getv R2_SECRET_ACCESS_KEY)"
REL="$(mktemp)"
python3 - "$DEB" "$SLUG" "$NAME" "$VER" "$REL" <<'PY'
import hashlib, json, os, sys
import boto3
from botocore.config import Config
deb, slug, name, ver, rel = sys.argv[1:6]
tag = "v" + ver
s3 = boto3.client("s3", endpoint_url=f"https://{os.environ['R2_ACCOUNT_ID']}.r2.cloudflarestorage.com",
                  region_name="auto", config=Config(signature_version="s3v4"))
fn = os.path.basename(deb)
body = open(deb, "rb").read()
key = f"{slug}/{tag}/{fn}"
s3.put_object(Bucket="quickopen-artifacts", Key=key, Body=body, ContentType="application/octet-stream")
print(f"   R2: {fn} ({len(body)//1048576} MB)")
json.dump({"tag": tag, "name": f"{name} {ver}",
           "notes": "Quick OS 1.0.3+ / Ubuntu 24.04+: `sudo apt update && sudo apt install "
                    "quickopen-fquick-browser` from the AIQuick repository, or install the .deb. "
                    "Built from the Firefox ESR open-source project (MPL-2.0) with every Mozilla "
                    "contact removed; SecureVault Autofill is preinstalled. Not Firefox, and neither "
                    "produced nor endorsed by Mozilla.",
           "prerelease": False,
           "artifacts": [{"filename": fn, "platform": "linux", "arch": "x64", "sizeBytes": len(body),
                          "sha256": hashlib.sha256(body).hexdigest(), "r2Key": key, "primary": True}]},
          open(rel, "w"))
PY
PAYLOAD="$(python3 -c "
import json
m = json.load(open('$REPO/.quickopen.json'))
print(json.dumps({'slug': m['slug'], 'name': m['name'], 'tagline': m['tagline'],
  'description': m['description'], 'categorySlug': m['categorySlug'],
  'license': m['license'], 'githubOwner': 'quick-open', 'githubRepo': m['slug'],
  'defaultBranch': 'main', 'website': 'https://github.com/quick-open/' + m['slug'],
  'aiStack': m['aiStack']}))")"
post(){ curl -sS -o /tmp/fq-resp.json -w '%{http_code}' -X POST "$API$1" -H "Authorization: Bearer $AT" "${@:2}"; }
echo "   project:  HTTP $(post /update/admin/projects -H 'Content-Type: application/json' -d "$PAYLOAD")"
echo "   release:  HTTP $(post /update/admin/projects/$SLUG/releases -H 'Content-Type: application/json' -d @"$REL")"
echo "   status:   HTTP $(post /update/admin/projects/$SLUG/status -H 'Content-Type: application/json' -d '{"status":"published"}')"
echo "   icon:     HTTP $(post /update/admin/projects/$SLUG/icon -F "file=@$ICON")"

# 3. screenshots: replace the set (shot-N-dark / shot-N-light carry the variant)
if ls "$SHOTS"/shot-*.png >/dev/null 2>&1; then
  for id in $(curl -s "$API/v1/projects/$SLUG/screenshots" | python3 -c "
import json,sys
d=json.load(sys.stdin); items=d if isinstance(d,list) else d.get('items',[])
print(' '.join(s['id'] for s in items))"); do
    curl -s -X DELETE "$API/update/admin/screenshots/$id" -H "Authorization: Bearer $AT" >/dev/null
  done
  for f in "$SHOTS"/shot-*.png; do
    case "$(basename "$f" .png)" in *-dark) v=dark;; *-light) v=light;; *) v="";; esac
    echo "   shot $(basename "$f"): HTTP $(post /update/admin/projects/$SLUG/screenshots -F "file=@$f" -F "variant=$v")"
  done
else
  echo "   !! no screenshots in $SHOTS (run shots/capture-fquick-browser.py)"
fi

curl -s "$API/v1/projects/$SLUG" | python3 -c "
import json,sys
p=json.load(sys.stdin)
print('   portal:', p.get('status'), p.get('latestVersion'), 'icon' if p.get('iconUrl') else 'NO ICON', len(p.get('screenshots') or []), 'screenshots')"
echo "   https://quickopen.ai/projects/$SLUG"
