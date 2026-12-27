// Fixed packaged frame script, loaded only when the app's "Block adverts"
// option is on. It cancels requests to well-known advertising servers and
// hides the spaces they leave empty. It reads no page content, cookies or
// files and sends nothing anywhere.
(function () {
    "use strict";
    // Registrable domains; their subdomains are covered too.
    var HOSTS = (
        "doubleclick.net googlesyndication.com googleadservices.com googletagservices.com adservice.google.com " +
        "pagead2.googlesyndication.com 2mdn.net admob.com adsense.com imasdk.googleapis.com " +
        "amazon-adsystem.com adnxs.com adnxs-simple.com adsrvr.org criteo.com criteo.net rubiconproject.com " +
        "pubmatic.com openx.net casalemedia.com indexww.com smartadserver.com sascdn.com teads.tv " +
        "taboola.com taboolasyndication.com outbrain.com outbrainimg.com zemanta.com moatads.com " +
        "adform.net adition.com yieldlab.net appnexus.com bidswitch.net contextweb.com 33across.com " +
        "sharethrough.com triplelift.com 3lift.com lijit.com sovrn.com gumgum.com media.net " +
        "advertising.com adtechus.com adtech.de yieldmo.com improvedigital.com 360yield.com " +
        "smaato.net inmobi.com mopub.com applovin.com unityads.unity3d.com vungle.com chartboost.com " +
        "adcolony.com spotxchange.com spotx.tv springserve.com freewheel.tv fwmrm.net tremorhub.com " +
        "stickyadstv.com adswizz.com tritondigital.com rhythmone.com 1rx.io undertone.com " +
        "emxdgt.com richaudience.com seedtag.com adyoulike.com omnitagjs.com ayads.co sublime.xyz " +
        "ligatus.com ligadx.com weborama.fr weborama.com mediarithmics.com sirdata.com " +
        "pbstck.com pubstack.io id5-sync.com liveramp.com rlcdn.com pippio.com crwdcntrl.net " +
        "bluekai.com krxd.net demdex.net everesttech.net agkn.com exelator.com eyeota.net " +
        "adsymptotic.com tapad.com quantserve.com quantcount.com scorecardresearch.com " +
        "zedo.com revcontent.com mgid.com adblade.com content.ad nativo.com ntv.io " +
        "bidr.io onetag-sys.com onetag.com smilewanted.com nexx360.io missena.io impactify.io " +
        "viously.com digiteka.net ultimedia.com dailymotion-ads.com adhese.com adocean.pl " +
        "yahoo-inc-ads.com ads.yahoo.com adtelligent.com vidazoo.com connatix.com primis.tech " +
        "sekindo.com kargo.com justpremium.com gammaplatform.com adkernel.com admixer.net " +
        "betweendigital.com adriver.ru an.yandex.ru yandexadexchange.net adfox.ru " +
        "ads-twitter.com ads.linkedin.com ads.pinterest.com ads.tiktok.com bat.bing.com " +
        "adsafeprotected.com doubleverify.com flashtalking.com serving-sys.com sizmek.com " +
        "mathtag.com turn.com rfihub.com simpli.fi creativecdn.com rtbhouse.com " +
        "adroll.com steelhousemedia.com dotomi.com conversantmedia.com mfadsrvr.com " +
        "zeotap.com permutive.com permutive.app nuggad.net adscale.de ad4m.at " +
        "ownpage.fr poool.fr kameleoon.eu kameleoon.com ads.tf1.fr prismamediadigital.com"
    ).split(" ");
    var SELECTORS = [
        ".adsbygoogle", "[id^=\"div-gpt-ad\"]", "[id^=\"google_ads_iframe\"]", "[data-google-query-id]",
        ".dfp-slot", ".dfp__container", ".ad-slot", ".adslot", ".ds-ad-slot", ".ds-area--pub", ".ds-home__pub",
        ".OUTBRAIN", ".ob-widget", "[id^=\"taboola-\"]", ".trc_related_container", "[id^=\"sas_\"]", "[class^=\"teads-\"]"
    ];
    var blocked = Object.create(null);
    HOSTS.forEach(function (host) { blocked[host] = true; });
    function listed(host) {
        host = String(host).toLowerCase();
        for (;;) {
            if (blocked[host]) return true;
            var dot = host.indexOf(".");
            if (dot < 0) return false;
            host = host.slice(dot + 1);
        }
    }

    var Ci = Components.interfaces;
    var observers = null;
    try {
        observers = typeof Services !== "undefined" && Services.obs ? Services.obs
            : Components.classes["@mozilla.org/observer-service;1"].getService(Ci.nsIObserverService);
    } catch (e) { /* No request blocking; the page works as before. */ }
    var watcher = {
        observe: function (subject, topic) {
            if (topic !== "http-on-modify-request") return;
            try {
                var channel = subject.QueryInterface(Ci.nsIHttpChannel);
                // A page the user opens is never cancelled, only what pages fetch.
                var info = channel.loadInfo;
                if (info && info.externalContentPolicyType === Ci.nsIContentPolicy.TYPE_DOCUMENT) return;
                if (listed(channel.URI.host)) channel.cancel(Components.results.NS_ERROR_ABORT);
            } catch (e) { /* Leave the request alone. */ }
        }
    };
    try {
        if (typeof ChromeUtils !== "undefined" && ChromeUtils.generateQI)
            watcher.QueryInterface = ChromeUtils.generateQI(["nsIObserver"]);
    } catch (e) { /* A plain object is accepted too. */ }
    if (observers) {
        try {
            observers.addObserver(watcher, "http-on-modify-request", false);
            addEventListener("unload", function (event) {
                if (event.target !== this) return;
                try { observers.removeObserver(watcher, "http-on-modify-request"); } catch (e) { /* Already gone. */ }
            }, false);
        } catch (e) { /* No request blocking. */ }
    }

    // Hide the empty spaces. A user style sheet is not subject to the page's
    // content security policy and cannot be removed by the page.
    var sheet = "data:text/css;charset=utf-8," + encodeURIComponent(SELECTORS.join(",") + "{display:none!important}");
    addEventListener("DOMWindowCreated", function (event) {
        try {
            var win = event.target.defaultView;
            if (!win || !/^https?:$/.test(win.location.protocol)) return;
            win.windowUtils.loadSheetUsingURIString(sheet, Ci.nsIDOMWindowUtils.USER_SHEET);
        } catch (e) { /* The requests are still blocked. */ }
    }, false);
})();
