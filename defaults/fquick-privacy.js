
// ===========================================================================
// FQuick Browser defaults — appended to browser/app/profile/firefox.js by
// patches/apply-patches.py, so they are compiled into the application and win
// over upstream's values (a later pref() in the same file replaces an earlier
// one). Owner rule 2026-11-18: no contact with Mozilla, automatic or promoted.
//
// Every address below that upstream points at a Mozilla or Google service is
// either emptied or pointed at a name under ".invalid", which can never
// resolve (RFC 2606). The compiled network guard (patch "netguard") is the
// second layer: even if a pref here is changed, the browser's own background
// requests to those services are refused.
// ===========================================================================

// ---- telemetry, studies, crash reports ------------------------------------
pref("toolkit.telemetry.enabled", false);
pref("toolkit.telemetry.unified", false);
pref("toolkit.telemetry.server", "data:,");
pref("toolkit.telemetry.archive.enabled", false);
pref("toolkit.telemetry.newProfilePing.enabled", false);
pref("toolkit.telemetry.shutdownPingSender.enabled", false);
pref("toolkit.telemetry.firstShutdownPing.enabled", false);
pref("toolkit.telemetry.updatePing.enabled", false);
pref("toolkit.telemetry.bhrPing.enabled", false);
pref("toolkit.telemetry.coverage.opt-out", true);
pref("toolkit.coverage.opt-out", true);
pref("toolkit.coverage.endpoint.base", "");
pref("toolkit.telemetry.dap.helper.url", "");
pref("toolkit.telemetry.dap.leader.url", "");
pref("dap.ohttp.relayURL", "");
pref("dap.ohttp.hpkeURL", "");
pref("toolkit.telemetry.dap_enabled", false);
pref("toolkit.telemetry.dap_task1_enabled", false);
pref("toolkit.telemetry.dap_visit_counting_enabled", false);
pref("datareporting.healthreport.uploadEnabled", false);
pref("datareporting.policy.dataSubmissionEnabled", false);
pref("datareporting.policy.dataSubmissionPolicyBypassNotification", true);
pref("datareporting.usage.uploadEnabled", false);
pref("telemetry.fog.test.localhost_port", -1);
pref("app.shield.optoutstudies.enabled", false);
pref("app.normandy.enabled", false);
pref("app.normandy.api_url", "");
pref("messaging-system.rsexperimentloader.enabled", false);
pref("nimbus.rollouts.enabled", false);
pref("browser.tabs.crashReporting.sendReport", false);
pref("browser.crashReports.unsubmittedCheck.enabled", false);
pref("browser.crashReports.unsubmittedCheck.autoSubmit2", false);
pref("breakpad.reportURL", "");
pref("browser.ping-centre.telemetry", false);
pref("browser.discovery.enabled", false);
pref("app.feedback.baseURL", "");
pref("toolkit.aboutlogging.uploadProfileUrl", "");
pref("browser.search.serpEventTelemetryCategorization.enabled", false);

// ---- application update, system add-ons, plugins -----------------------------
pref("app.update.auto", false);
pref("app.update.url.manual", "https://quickopen.ai/");
pref("app.update.url.details", "https://quickopen.ai/");
pref("extensions.systemAddon.update.enabled", false);
pref("extensions.systemAddon.update.url", "");
pref("browser.newtabpage.trainhopAddon.xpiBaseURL", "");
// OpenH264 / Widevine are downloaded from Mozilla's update service: off.
pref("media.gmp-provider.enabled", false);
pref("media.gmp-manager.url", "data:text/plain,");
pref("media.gmp-manager.chromium-update-url", "");
pref("media.gmp-gmpopenh264.enabled", false);
pref("media.gmp-gmpopenh264.autoupdate", false);
pref("media.gmp-widevinecdm.enabled", false);
pref("media.gmp-widevinecdm.visible", false);
pref("media.eme.enabled", false);
pref("browser.eme.ui.enabled", false);

// ---- add-ons ---------------------------------------------------------------
// Installing an add-on is the user's own action and still works (signatures
// are verified locally). What is off is everything the browser does by itself
// against addons.mozilla.org: update checks, metadata, recommendations.
pref("extensions.update.enabled", false);
pref("extensions.update.autoUpdateDefault", false);
// The one opt-in: set this AND extensions.update.enabled to true to let
// add-on update checks reach addons.mozilla.org (see the network guard).
pref("fquick.addons.allow_mozilla_updates", false);
pref("extensions.getAddons.cache.enabled", false);
pref("extensions.getAddons.get.url", "");
pref("extensions.getAddons.langpacks.url", "");
pref("extensions.getAddons.discovery.api_url", "");
pref("extensions.getAddons.browserMappings.url", "");
pref("extensions.getAddons.showPane", false);
pref("extensions.htmlaboutaddons.recommendations.enabled", false);
pref("extensions.addonAbuseReport.url", "");
pref("extensions.abuseReport.enabled", false);
pref("extensions.blocklist.enabled", false);
pref("extensions.webextensions.restrictedDomains", "");
pref("webextensions.storage.sync.serverURL", "");
pref("browser.dictionaries.download.url", "");
pref("devtools.remote.adb.extensionURL", "");
// Add-ons shipped inside the application directory (the SecureVault extension)
// are enabled without a prompt and re-read at every start, so a package update
// of the extension takes effect immediately. 11 = profile | user | system.
pref("extensions.autoDisableScopes", 11);
pref("extensions.startupScanScopes", 4);

// ---- remote settings, experiments, messaging ------------------------------
// The server address itself is compiled out (patch "remotesettings"); these
// only stop the timers and the consumers.
pref("services.settings.server", "https://remote-settings.invalid/v1");
pref("services.settings.poll_interval", 31536000);
pref("browser.region.update.enabled", false);
pref("browser.region.network.url", "");
pref("browser.region.local-geocoding", false);
pref("browser.search.region", "US");
pref("security.certerrors.mitm.priming.enabled", false);
pref("security.certerrors.mitm.priming.endpoint", "");
pref("browser.aboutwelcome.enabled", false);
pref("browser.messaging-system.whatsNewPanel.enabled", false);
pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons", false);
pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features", false);
pref("browser.newtabpage.activity-stream.asrouter.providers.cfr", "null");
pref("browser.newtabpage.activity-stream.asrouter.providers.message-groups", "null");
pref("browser.newtabpage.activity-stream.asrouter.providers.messaging-experiments", "null");
pref("browser.newtabpage.activity-stream.asrouter.providers.onboarding", "null");
pref("browser.preferences.moreFromMozilla", false);
pref("browser.uitour.enabled", false);
pref("browser.uitour.url", "");
pref("startup.homepage_override_url", "");
pref("startup.homepage_welcome_url", "");
pref("startup.homepage_welcome_url.additional", "");
pref("browser.startup.homepage_override.mstone", "ignore");
pref("browser.shell.checkDefaultBrowser", false);
pref("browser.promo.focus.enabled", false);
pref("browser.promo.pin.enabled", false);
pref("browser.vpn_promo.enabled", false);
pref("browser.contentblocking.report.lockwise.enabled", false);
pref("browser.contentblocking.report.monitor.enabled", false);
pref("browser.contentblocking.report.vpn.enabled", false);
pref("browser.contentblocking.report.proxy.enabled", false);
pref("browser.contentblocking.report.endpoint_url", "");
pref("browser.ipProtection.enabled", false);
pref("browser.ipProtection.guardian.endpoint", "");

// ---- new tab page: no sponsored tiles, stories, weather or ads -------------
pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
pref("browser.newtabpage.activity-stream.telemetry", false);
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
pref("browser.newtabpage.activity-stream.feeds.system.topstories", false);
pref("browser.newtabpage.activity-stream.feeds.topsites", false);
pref("browser.newtabpage.activity-stream.feeds.system.topsites", false);
pref("browser.newtabpage.activity-stream.feeds.snippets", false);
pref("browser.newtabpage.activity-stream.feeds.discoverystreamfeed", false);
pref("browser.newtabpage.activity-stream.feeds.weatherfeed", false);
pref("browser.newtabpage.activity-stream.showSponsored", false);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
pref("browser.newtabpage.activity-stream.showSponsoredCheckboxes", false);
pref("browser.newtabpage.activity-stream.showWeather", false);
pref("browser.newtabpage.activity-stream.system.showWeather", false);
pref("browser.newtabpage.activity-stream.discoverystream.enabled", false);
pref("browser.newtabpage.activity-stream.discoverystream.merino-provider.endpoint", "");
pref("browser.newtabpage.activity-stream.discoverystream.ohttp.configURL", "");
pref("browser.newtabpage.activity-stream.discoverystream.ohttp.relayURL", "");
pref("browser.newtabpage.activity-stream.unifiedAds.endpoint", "");
pref("browser.newtabpage.activity-stream.unifiedAds.adsFeed.enabled", false);
pref("browser.newtabpage.activity-stream.unifiedAds.spocs.enabled", false);
pref("browser.newtabpage.activity-stream.unifiedAds.tiles.enabled", false);
pref("browser.newtabpage.activity-stream.fxaccounts.endpoint", "");
pref("browser.newtabpage.activity-stream.default.sites", "");
pref("browser.newtabpage.activity-stream.improvesearch.topSiteSearchShortcuts", false);
pref("browser.topsites.contile.enabled", false);
pref("browser.topsites.contile.endpoint", "");
pref("browser.partnerlink.attributionURL", "");
pref("browser.partnerlink.campaign.topsites", "");

// ---- address bar: nothing typed leaves the machine before Enter ------------
pref("browser.urlbar.quicksuggest.enabled", false);
pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
pref("browser.urlbar.suggest.quicksuggest.sponsored", false);
pref("browser.urlbar.suggest.quicksuggest.all", false);
pref("browser.urlbar.quicksuggest.dataCollection.enabled", false);
pref("browser.urlbar.merino.endpointURL", "");
pref("browser.urlbar.merino.ohttpConfigURL", "");
pref("browser.urlbar.merino.ohttpRelayURL", "");
pref("browser.urlbar.merino.weather.hourlyEndpointURL", "");
pref("browser.urlbar.merino.weather.reportEndpointURL", "");
pref("browser.urlbar.suggest.weather", false);
pref("browser.urlbar.suggest.trending", false);
pref("browser.urlbar.trending.featureGate", false);
pref("browser.urlbar.addons.featureGate", false);
pref("browser.urlbar.mdn.featureGate", false);
pref("browser.urlbar.yelp.featureGate", false);
pref("browser.urlbar.amp.featureGate", false);
pref("browser.urlbar.wikipedia.featureGate", false);
pref("browser.urlbar.fakespot.featureGate", false);
pref("browser.urlbar.speculativeConnect.enabled", false);
pref("browser.search.suggest.enabled", false);
pref("browser.urlbar.suggest.searches", false);
pref("browser.search.update", false);
pref("browser.search.searchEnginesURL", "");

// ---- Mozilla accounts, Sync, Relay, Monitor, VPN, AI services ---------------
pref("identity.fxaccounts.enabled", false);
pref("identity.fxaccounts.auth.uri", "");
pref("identity.fxaccounts.remote.root", "");
pref("identity.fxaccounts.remote.oauth.uri", "");
pref("identity.fxaccounts.remote.profile.uri", "");
pref("identity.fxaccounts.remote.pairing.uri", "");
pref("identity.sync.tokenserver.uri", "");
pref("identity.fxaccounts.toolbar.enabled", false);
pref("signon.firefoxRelay.feature", "disabled");
pref("signon.firefoxRelay.base_url", "");
pref("signon.management.page.breach-alerts.enabled", false);
pref("signon.management.page.breachAlertUrl", "");
pref("browser.ml.enable", false);
pref("browser.ml.chat.enabled", false);
pref("browser.ml.linkPreview.enabled", false);
pref("browser.ml.modelHubRootUrl", "");
pref("browser.smartwindow.enabled", false);
pref("browser.smartwindow.endpoint", "");
pref("browser.smartwindow.worldcup.endpointURL", "");
pref("browser.tabs.groups.smart.enabled", false);
pref("extensions.ml.enabled", false);
pref("browser.translations.enable", false);
pref("browser.shopping.experience2023.enabled", false);
pref("toolkit.shopping.ohttpConfigURL", "");
pref("toolkit.shopping.ohttpRelayURL", "");
pref("extensions.pocket.enabled", false);
pref("browser.backup.enabled", false);
pref("browser.backup.archive.enabled", false);
pref("browser.backup.restore.enabled", false);

// ---- push, connectivity probes, captive portal ------------------------------
pref("dom.push.connection.enabled", false);
pref("dom.push.serverURL", "");
pref("network.captive-portal-service.enabled", false);
pref("captivedetect.canonicalURL", "");
pref("network.connectivity-service.enabled", false);
pref("network.connectivity-service.IPv4.url", "");
pref("network.connectivity-service.IPv6.url", "");
pref("network.connectivity-service.DNS_HTTPS.domain", "");
pref("network.connectivity-service.DNSv4.domain", "");
pref("network.connectivity-service.DNSv6.domain", "");
// DNS-over-HTTPS is never switched on behind the user's back (upstream rolls
// it out per region to a Mozilla-contracted resolver). It stays available in
// Settings. 5 = off by choice.
pref("network.trr.mode", 5);
pref("network.trr.uri", "");
pref("network.trr.default_provider_uri", "");
pref("doh-rollout.enabled", false);
pref("doh-rollout.disable-heuristics", true);
pref("network.prefetch-next", false);
pref("network.dns.disablePrefetch", true);
pref("network.http.speculative-parallel-limit", 0);
pref("network.predictor.enabled", false);
pref("browser.places.speculativeConnect.enabled", false);

// ---- Google services --------------------------------------------------------
// Same position as Quick Browser: no Safe Browsing callbacks, no Google
// location service. Tracker lists come from a Mozilla server, so the list
// download is off as well; Total Cookie Protection (which needs no list) and
// HTTPS-only upgrades stay on.
pref("browser.safebrowsing.malware.enabled", false);
pref("browser.safebrowsing.phishing.enabled", false);
pref("browser.safebrowsing.downloads.enabled", false);
pref("browser.safebrowsing.downloads.remote.enabled", false);
pref("browser.safebrowsing.downloads.remote.url", "");
pref("browser.safebrowsing.blockedURIs.enabled", false);
pref("browser.safebrowsing.provider.google.updateURL", "");
pref("browser.safebrowsing.provider.google.gethashURL", "");
pref("browser.safebrowsing.provider.google.reportURL", "");
pref("browser.safebrowsing.provider.google4.updateURL", "");
pref("browser.safebrowsing.provider.google4.gethashURL", "");
pref("browser.safebrowsing.provider.google4.dataSharingURL", "");
pref("browser.safebrowsing.provider.google4.reportURL", "");
pref("browser.safebrowsing.provider.google5.updateURL", "");
pref("browser.safebrowsing.provider.google5.gethashURL", "");
pref("browser.safebrowsing.provider.google5.reportURL", "");
pref("browser.safebrowsing.provider.google5.enabled", false);
pref("browser.safebrowsing.provider.mozilla.updateURL", "");
pref("browser.safebrowsing.provider.mozilla.gethashURL", "");
pref("browser.safebrowsing.reportPhishURL", "");
pref("geo.provider.network.url", "");
pref("geo.provider.use_geoclue", false);
pref("permissions.default.geo", 2);

// ---- sensible private defaults ---------------------------------------------
pref("browser.contentblocking.category", "strict");
pref("privacy.globalprivacycontrol.enabled", true);
pref("dom.security.https_only_mode", true);
pref("browser.send_pings", false);
pref("beacon.enabled", false);
pref("dom.private-attribution.submission.enabled", false);
pref("privacy.trackingprotection.emailtracking.data_collection.enabled", false);
pref("browser.startup.homepage", "about:home");
pref("browser.aboutConfig.showWarning", false);
pref("app.support.baseURL", "https://quickopen.ai/");
// ============================ end FQuick defaults ===========================
