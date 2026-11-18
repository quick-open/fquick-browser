#!/usr/bin/env python3
"""Apply FQuick Browser's source patches to a pinned Firefox ESR tree.

    apply-patches.py <srcdir>

House style (quick-mail, quick-browser): exact-string replacement with hard
assertions, so an ESR bump that moves the code FAILS LOUDLY here instead of
silently shipping an unpatched binary. Each patch stamps a marker so re-runs
are no-ops. The first run keeps a pristine copy of every file it touches
(<file>.fquick-orig); later runs patch from that copy, so editing a patch here
and re-running refreshes the tree without re-extracting the tarball, and a file
is only rewritten when its content really changes (no needless recompiles).

  configure       product identity + build out Health Report and Normandy
  netguard        compiled-in refusal of the browser's own background requests
                  to Mozilla / Google service hosts
  remotesettings  no Remote Settings server, no polling
  prefs           defaults/fquick-privacy.js appended to firefox.js
  aboutdialog     About dialog links no longer lead to Mozilla
"""
import pathlib
import re
import sys

MARK = "fquick-patched"
HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent


def load(f: pathlib.Path) -> str:
    """Upstream's text of f, whatever state the tree is in."""
    orig = f.with_name(f.name + ".fquick-orig")
    if orig.exists():
        return orig.read_text()
    text = f.read_text()
    assert MARK not in text, f"{f} is patched but has no pristine copy — re-extract it"
    orig.write_text(text)
    return text


def store(f: pathlib.Path, text: str) -> bool:
    assert MARK in text, f"{f}: patched text carries no marker"
    if f.read_text() == text:
        return False
    f.write_text(text)
    return True


def sub1(text: str, old: str, new: str, what: str) -> str:
    assert text.count(old) == 1, f"{what}: anchor found {text.count(old)}x — repin the patch"
    return text.replace(old, new, 1)


def patch_configure(src: pathlib.Path) -> None:
    """Identity and the project flags a mozconfig cannot set.

    MOZ_SERVICES_HEALTHREPORT / MOZ_NORMANDY / MOZ_APP_VENDOR are
    project_flag()s: values are accepted only from imply_option() in the
    application's own moz.configure. Turning Health Report off also drops
    MOZ_DATA_REPORTING, so the data-reporting code is not compiled in rather
    than switched off by a pref a profile could flip back; Normandy is the
    remote experiments/"studies" client.

    MOZ_APP_PROFILE is deliberately NOT set. With it, 153 keeps the profile out
    of the XDG directories and creates a visible ~/fquickbrowser folder (seen
    in testing, nsXREDirProvider::GetLegacyOrXDGHomePath). Without it the
    profile lives in ~/.config/quickopen/fquickbrowser (vendor/app name), which
    cannot collide with a Firefox profile either.

    MOZ_APP_ID is deliberately left alone: add-ons declare compatibility with
    that ID, and changing it would make every extension refuse to install.
    """
    f = src / "browser/moz.configure"
    text = load(f)
    text = sub1(text, 'imply_option("MOZ_SERVICES_HEALTHREPORT", True)',
                f'# {MARK}: no data reporting compiled in\n'
                'imply_option("MOZ_SERVICES_HEALTHREPORT", False)', "healthreport")
    text = sub1(text, 'imply_option("MOZ_NORMANDY", True)',
                'imply_option("MOZ_NORMANDY", False)', "normandy")
    text = sub1(text, 'imply_option("MOZ_APP_VENDOR", "Mozilla")',
                'imply_option("MOZ_APP_VENDOR", "QuickOpen")', "vendor")
    store(f, text)
    print("configure: vendor QuickOpen, no healthreport/normandy")


GUARD_FN = r'''
// fquick-patched: FQuick Browser network guard.
// Requests the browser makes on its own behalf (system principal, anything
// that is not a page the user navigates to) are refused when they target a
// Mozilla service host or one of the Google service endpoints upstream calls
// in the background. Pages the user opens are untouched: typing a mozilla.org
// address or installing an add-on from a web page still works, because those
// are document loads or loads made by the page itself. This is the second
// layer behind the default prefs, and unlike a pref it cannot be flipped from
// a profile.
//
// One opt-in exists. Add-on update checks go to addons.mozilla.org, so they
// are off by default like everything else; a user who installs add-ons from
// there and wants them kept current can set
// fquick.addons.allow_mozilla_updates (and extensions.update.enabled) to true,
// which lets exactly the add-on hosts through.
static bool FQuickGuardBlocksHost(const nsACString& aHost) {
  if (aHost.IsEmpty()) {
    return false;
  }
  nsAutoCString host(aHost);
  ToLowerCase(host);
  if ((host.EqualsLiteral("addons.mozilla.org") ||
       StringEndsWith(host, ".addons.mozilla.org"_ns)) &&
      Preferences::GetBool("fquick.addons.allow_mozilla_updates", false)) {
    return false;
  }
  if (FindInReadable("mozilla"_ns, host)) {
    return true;  // *.mozilla.org/.com/.net and the Mozilla relay hosts
  }
  static const nsLiteralCString kSuffixes[] = {
      "firefox.com"_ns,           "mozaws.net"_ns,
      "mozgcp.net"_ns,            "firefoxusercontent.com"_ns,
      "invalid"_ns,               "safebrowsing.google.com"_ns,
      "safebrowsing.googleapis.com"_ns, "sb-ssl.google.com"_ns,
      "www.googleapis.com"_ns,    "update.googleapis.com"_ns,
  };
  for (const auto& suffix : kSuffixes) {
    if (host.Equals(suffix)) {
      return true;
    }
    if (host.Length() > suffix.Length() && StringEndsWith(host, suffix) &&
        host.CharAt(host.Length() - suffix.Length() - 1) == '.') {
      return true;
    }
  }
  return false;
}

'''

GUARD_CALL = r'''
  {  // fquick-patched: see FQuickGuardBlocksHost above
    nsCOMPtr<nsIPrincipal> fqTrigger = aLoadInfo->TriggeringPrincipal();
    ExtContentPolicyType fqType = aLoadInfo->GetExternalContentPolicyType();
    if (fqTrigger && fqTrigger->IsSystemPrincipal() &&
        fqType != ExtContentPolicy::TYPE_DOCUMENT &&
        fqType != ExtContentPolicy::TYPE_SUBDOCUMENT) {
      nsAutoCString fqHost;
      if (NS_SUCCEEDED(aURI->GetAsciiHost(fqHost)) &&
          FQuickGuardBlocksHost(fqHost)) {
        return NS_ERROR_UNKNOWN_HOST;
      }
    }
  }
'''


def patch_netguard(src: pathlib.Path) -> None:
    f = src / "netwerk/base/nsIOService.cpp"
    text = load(f)
    head = ("nsresult nsIOService::NewChannelFromURIWithProxyFlagsInternal(\n"
            "    nsIURI* aURI, nsIURI* aProxyURI, uint32_t aProxyFlags,\n"
            "    nsILoadInfo* aLoadInfo, nsIChannel** result) {\n")
    body = ("  // all channel creations must provide a valid loadinfo\n"
            '  MOZ_ASSERT(aLoadInfo, "can not create channel without aLoadInfo");\n'
            "  NS_ENSURE_ARG_POINTER(aLoadInfo);\n")
    assert text.count(head) == 1, "netguard: channel factory signature moved — repin"
    i = text.index(head)
    assert text.count(body, i, i + 1200) == 1, "netguard: loadinfo check moved — repin"
    text = text.replace(head, GUARD_FN.lstrip("\n") + head, 1)
    j = text.index(body, text.index(head)) + len(body)
    text = text[:j] + GUARD_CALL + text[j:]
    store(f, text)
    print("netguard: nsIOService channel factory")


def patch_remotesettings(src: pathlib.Path) -> None:
    """Remote Settings: no server, no polling.

    On release/ESR builds upstream IGNORES the services.settings.server pref
    (Utils.sys.mjs, allowServerURL) and always uses the address compiled into
    AppConstants — so a pref alone does not stop the daily poll. The address is
    therefore replaced at the source, and pollChanges() returns immediately.
    Collections keep working from the data packaged with the release (search
    configuration, certificate revocation, add-on blocklist as of the ESR
    build); they refresh with each FQuick Browser release.
    """
    f = src / "toolkit/modules/AppConstants.sys.mjs"
    text = sub1(
        load(f),
        '    [ "https://firefox.settings.services.mozilla.com/v1", "https://firefox.settings.services.mozilla.com/v2" ],',
        f'    // {MARK}: no Remote Settings server\n'
        '    [ "https://remote-settings.invalid/v1" ],',
        "remotesettings url")
    store(f, text)
    f = src / "services/settings/remote-settings.sys.mjs"
    old = ("    // eslint-disable-next-line complexity\n"
           "  } = {}) => {\n"
           "    if (lazy.Utils.shouldSkipRemoteActivity) {\n")
    new = ("    // eslint-disable-next-line complexity\n"
           "  } = {}) => {\n"
           f"    // {MARK}: never poll a settings server\n"
           "    if (true || lazy.Utils.shouldSkipRemoteActivity) {\n")
    store(f, sub1(load(f), old, new, "remotesettings poll"))
    print("remotesettings: no server, no poll")


def patch_prefs(src: pathlib.Path) -> None:
    f = src / "browser/app/profile/firefox.js"
    ours = (REPO / "defaults/fquick-privacy.js").read_text()
    text = load(f).rstrip("\n") + f"\n\n// {MARK}-begin\n" + ours + f"// {MARK}-end\n"
    store(f, text)
    print(f"prefs: {ours.count('pref(')} defaults appended to firefox.js")


def patch_aboutdialog(src: pathlib.Path) -> None:
    f = src / "browser/base/content/aboutDialog.xhtml"
    text = load(f)
    text, n = re.subn(r'href="https://(?:www\.|foundation\.)?mozilla\.org/[^"]*"',
                      'href="https://quickopen.ai/"', text)
    assert n >= 5, f"aboutdialog: only {n} Mozilla links found — repin"
    text = text.replace("<window ", f"<!-- {MARK} -->\n<window ", 1)
    store(f, text)
    print(f"aboutdialog: {n} links repointed")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    src = pathlib.Path(sys.argv[1]).resolve()
    assert (src / "browser/moz.configure").is_file(), f"not a Firefox tree: {src}"
    patch_configure(src)
    patch_netguard(src)
    patch_remotesettings(src)
    patch_prefs(src)
    patch_aboutdialog(src)


if __name__ == "__main__":
    main()
