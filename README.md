# FQuick Browser

A private web browser on the Gecko engine, built from the Firefox ESR
open-source project by [QuickOpen](https://quickopen.ai). It is the second
browser in Quick OS beside Quick Browser (Chromium engine).

Built from the Firefox open-source project. Not Firefox, and neither produced
nor endorsed by Mozilla. See [LICENSING.md](LICENSING.md) and [NOTICE](NOTICE).

## Install

Quick OS 1.0.3 or later, or Ubuntu 24.04+ with the AIQuick apt repository:

```
sudo apt update && sudo apt install quickopen-fquick-browser
```

Updates arrive through apt. There is no self-updater.

## What is different from Firefox

- **No contact with Mozilla.** Telemetry, Health Report, remote experiments,
  the crash reporter, the self-updater and the default-browser agent are not
  compiled in. Remote Settings has no server and never polls.
- **Defaults** (`defaults/fquick-privacy.js`) switch off and unpoint accounts
  and Sync, sponsored content, suggestions, recommendations, plugin downloads,
  connectivity probes, push, Safe Browsing and location lookups.
- **Network guard** (`patches/apply-patches.py`, "netguard"): the browser's own
  background requests to Mozilla service hosts, and to the Google endpoints
  upstream calls, are refused in compiled code. Pages you open yourself are not
  affected.
- **SecureVault Autofill is preinstalled** from the package and talks only to
  the SecureVault app on the same machine. Pairing needs the PIN shown by the
  SecureVault app.

What that costs:

- Add-ons you install do not update by themselves. To allow update checks
  against addons.mozilla.org, set `fquick.addons.allow_mozilla_updates` and
  `extensions.update.enabled` to `true` in `about:config`.
- Tracker blocklists and Safe Browsing lists are not downloaded. Total Cookie
  Protection and HTTPS-only mode stay on.
- Certificate revocation and add-on blocklist data are as of each release.
- No DRM video (Widevine) and no OpenH264 download.

## Build from source

```
./fetch-source.sh          # pinned ESR tarball, verified; build tools
./build.sh                 # branding, mozconfig, patches, mach build + package
packaging/build-deb.sh     # dist/quickopen-fquick-browser_<ver>_amd64.deb
packaging/verify-egress.py dist/quickopen-fquick-browser_*.deb
```

`verify-egress.py` runs the packaged browser on a fresh profile behind a
logging proxy, forces every background timer, and fails if any host other than
the page it was told to open is contacted.

## License

MPL-2.0, the engine's licence (see `LICENSE` and `licenses/`).
