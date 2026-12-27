import QtQuick 2.0
import Sailfish.Silica 1.0
import SailfishNext153.WebView 1.0
import SailfishNext153.WebEngine 1.0

WebViewPage {
    id: page
    // Sailfish 5.x exposes physical display cutout geometry. Reserve that
    // strip instead of allowing site headers to disappear under the camera.
    cutoutMode: siteNotch ? CutoutMode.AvoidLandscapeCutout : CutoutMode.FullScreen
    property real cutoutHeight: siteNotch && Screen.hasCutouts && Screen.topCutout ? Math.max(0, Screen.topCutout.height) : 0
    property real safeTop: orientation === Orientation.Portrait ? cutoutHeight : 0
    property real safeBottom: orientation === Orientation.PortraitInverted ? cutoutHeight : 0
    readonly property string foreignHost: siteAllowExternal && !browserActions.sameSite(String(web.url),siteUrl) ? browserActions.httpsHostLabel(String(web.url)) : ""
    function allowedInside(target) { return browserActions.canNavigateInside(String(target),siteUrl,siteAllowExternal) }
    // "visible": always shown; "auto": hidden while scrolling; "hidden": never
    // shown, navigation through the pull-down menu only.
    property string toolbarMode: siteToolbarMode
    readonly property bool autoHide: toolbarMode === "auto"
    // Reserve actual viewport space whenever navigation is visible. Let the
    // native WebView handle the keyboard inset; do not subtract it twice.
    property bool keyboardOpen: Qt.inputMethod.visible
    property bool showToolbar: !keyboardOpen && toolbarMode !== "hidden" && (toolbarMode === "visible" || web.chrome || menuOpen)
    // Only a permanently visible toolbar takes viewport space. Resizing the
    // Gecko viewport each time an auto-hiding toolbar appears or disappears
    // reflows the page and makes scrolling jerky, so that toolbar overlays.
    readonly property bool reserveToolbar: showToolbar && toolbarMode === "visible"
    onKeyboardOpenChanged: if (keyboardOpen) menuOpen = false
    property string notice: ""
    property bool failed: false
    property bool settingsReady: false
    readonly property var nativeStack: findNativeStack()
    function findNativeStack() {
        var ancestor = page
        while (ancestor) {
            if (ancestor.hasOwnProperty("pageStack") && ancestor.pageStack) return ancestor.pageStack
            if (ancestor.hasOwnProperty("webnestRuntimeStack") && ancestor.webnestRuntimeStack) return ancestor.webnestRuntimeStack
            ancestor = ancestor.parent
        }
        try { return pageStack } catch (e) { return null }
    }
    readonly property bool foreground: status === PageStatus.Active && Qt.application.state === Qt.ApplicationActive
    function syncForeground() {
        if (sitePickerCompatibility && foreground) restoreFocus.restart()
    }
    Timer {
        id: restoreFocus; interval: 100; repeat: false
        onTriggered: if (page.foreground && !page.menuOpen && !page.navigationBlocked && !page.pendingShare && web.visible) web.forceActiveFocus()
    }
    onStatusChanged: if (settingsReady) syncForeground()
    Connections { target: Qt.application; onStateChanged: if (page.settingsReady) page.syncForeground() }
    function receiveLinkMessage(topic, payload) {
        if (topic === "webnest:externalLink" && payload && typeof payload.url === "string" && page.foreground && browserActions.canOpenBrowser(payload.url)) {
            page.confirmExternal(payload.url,false,false)
        }
    }
    Timer { id: firstLoad; interval: 100; repeat: false; onTriggered: web.url = siteUrl }
    property bool menuOpen: false
    property int pageZoomPercent: sitePageZoom
    property int textZoomPercent: siteTextZoom
    property real basePixelRatio: 0
    property var shareAction: null
    property string pendingExternal: ""
    property string pendingShare: ""
    property string lastLocalUrl: ""
    property bool navigationBlocked: false
    property bool restoreAfterExternal: false
    property string blockedNotice: ""
    readonly property string initialDocument: "data:text/html;charset=utf-8," + encodeURIComponent("<!doctype html><meta charset='utf-8'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'\"><p>" + qsTranslate("Browser", "Opening web app...") + "</p>")
    function applyPageZoom(percent) {
        pageZoomPercent = Math.max(50,Math.min(200,percent))
        if (basePixelRatio>0) WebEngineSettings.pixelRatio = basePixelRatio*pageZoomPercent/100
    }
    function applyTextZoom(percent) {
        textZoomPercent = Math.max(50,Math.min(200,percent))
        if (page.settingsReady && web.loaded) {
            // Sailfish's built-in TextZoomController installs this frame-message handler.
            // 100% follows the native theme's default when the base size is available.
            var nativeScale = Theme.fontSizeMediumBase > 0 ? Math.pow(Theme.fontSizeMedium/Theme.fontSizeMediumBase,1.25) : 1
            web.sendAsyncMessage("embedui:textZoom", {"zoom": nativeScale*textZoomPercent/100})
        }
    }
    function confirmExternal(target, restore, manual) {
        if (!page.settingsReady || !target || (!manual && page.allowedInside(target))) return
        if(page.navigationBlocked) { if(restore) {page.restoreAfterExternal=true; web.stop()} return }
        page.navigationBlocked=true; page.restoreAfterExternal=restore; page.menuOpen=false; page.pendingShare=""
        if(browserActions.canOpenBrowser(target)) { page.pendingExternal=target; page.blockedNotice=manual ? qsTranslate("Browser", "Open this page in the system browser?") : qsTranslate("Browser", "This link leaves the app's website.") }
        else { page.pendingExternal=""; page.blockedNotice=qsTranslate("Browser", "Navigation outside the app's HTTPS website was stopped.") }
        if(restore) web.stop()
    }
    function checkNavigation() {
        if (!page.settingsReady) return
        var target=String(web.url)
        if (!target || browserActions.sameDocument(target,page.initialDocument) || target==="about:blank") return
        // Fallback for redirects and programmatic top-level navigation. This
        // signal can arrive after a request starts; it is not a firewall.
        if (!page.allowedInside(target)) page.confirmExternal(target,true)
    }
    function returnToSite() {
        var restore=page.restoreAfterExternal
        page.pendingExternal=""; page.blockedNotice=""
        page.navigationBlocked=false; page.restoreAfterExternal=false
        if(restore && !page.allowedInside(String(web.url))) web.url=page.lastLocalUrl || siteUrl
    }
    function dispatchExternal() {
        var target=page.pendingExternal
        if (!page.foreground || !browserActions.canOpenBrowser(target)) return
        var accepted=false
        try { accepted=Qt.openUrlExternally(target) } catch(e) { accepted=false }
        if (accepted) page.returnToSite()
        else page.blockedNotice=qsTranslate("Browser", "System browser could not be opened. You can cancel or copy the link.")
    }
    function shareCurrent() {
        var target=browserActions.shareUrl(String(web.url))
        if(!target) { page.notice=qsTranslate("Browser", "No HTTPS page to share"); noticeTimer.restart(); return }
        page.menuOpen=false; page.pendingShare=target
    }
    function dispatchShare() {
        var target=page.pendingShare; page.pendingShare=""
        try {
            // Lazy-load the optional native share module so a missing module
            // does not prevent ordinary browsing. No page text becomes code.
            if(!page.shareAction) page.shareAction=Qt.createQmlObject('import QtQuick 2.0; import Sailfish.Share 1.0; ShareAction {}',page,"WebNestShareAction")
            page.shareAction.title=qsTranslate("Browser", "Share page link")
            page.shareAction.mimeType="text/x-url"
            page.shareAction.resources=[{"type":"text/x-url","name":qsTranslate("Browser", "Page link"),"data":target,"status":target,"linkTitle":siteTitle}]
            page.shareAction.trigger()
        } catch(e) { page.notice=qsTranslate("Browser", "Native sharing unavailable on this device"); noticeTimer.restart() }
    }
    Timer { id: textZoomTimer; interval: 150; onTriggered: if(web.loaded) page.applyTextZoom(page.textZoomPercent) }
    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: page.safeTop; z: 5; color: "black" }
    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: page.safeBottom; z: 5; color: "black" }
    Timer { id: noticeTimer; interval: 2000; onTriggered: page.notice = "" }
    Timer { id: failureTimer; interval: 1800; onTriggered: page.failed = page.settingsReady && !web.loading && !web.loaded }
    function setToolbarMode(mode) {
        page.toolbarMode = mode
        web.chrome = true
        page.menuOpen = false
    }

    // Keep one WebView, without animation, repaint loop or injected page script.
    Item {
        id: toolbar
        z: 3
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.bottomMargin: page.safeBottom
        height: Theme.itemSizeSmall
        visible: page.showToolbar
        Rectangle { anchors.fill: parent; color: "#24292e" }
        Row {
            anchors.fill: parent
            IconButton {
                width: parent.width/5; height: parent.height
                icon.source: "image://theme/icon-m-left"
                Accessible.name: qsTranslate("Browser", "Back")
                enabled: page.settingsReady && web.canGoBack && !web.loading
                onClicked: web.goBack()
            }
            IconButton {
                width: parent.width/5; height: parent.height
                icon.source: "image://theme/icon-m-right"
                Accessible.name: qsTranslate("Browser", "Forward")
                enabled: page.settingsReady && web.canGoForward && !web.loading
                onClicked: web.goForward()
            }
            IconButton {
                width: parent.width/5; height: parent.height
                icon.source: "image://theme/icon-m-home"
                Accessible.name: qsTranslate("Browser", "Home")
                enabled: page.settingsReady
                onClicked: web.url = siteUrl
            }
            IconButton {
                width: parent.width/5; height: parent.height
                icon.source: web.loading ? "image://theme/icon-m-stop" : "image://theme/icon-m-refresh"
                Accessible.name: web.loading ? qsTranslate("Browser", "Stop loading") : qsTranslate("Browser", "Reload")
                enabled: page.settingsReady
                onClicked: { if (web.loading) web.stop(); else web.reload() }
            }
            IconButton {
                width: parent.width/5; height: parent.height
                icon.source: "image://theme/icon-m-menu"
                Accessible.name: qsTranslate("Browser", "Menu")
                onClicked: page.menuOpen = !page.menuOpen
            }
        }
    }
    // Optional automatic hiding uses Gecko's own chrome gesture. The small
    // restore button is the only intentional overlay in immersive mode.
    IconButton {
        z: 4; visible: page.toolbarMode === "auto" && !page.showToolbar && !page.keyboardOpen; width: Theme.itemSizeSmall; height: width
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.bottomMargin: page.safeBottom
        icon.source: "image://theme/icon-m-menu"; Accessible.name: qsTranslate("Browser", "Show navigation")
        Rectangle { z: -1; anchors.fill: parent; radius: width/2; color: "#b024292e" }
        onClicked: { web.chrome = true; page.menuOpen = true }
    }
    Rectangle {
        z: 4; visible: page.failed; anchors.centerIn: viewHost; width: Math.min(web.width-2*Theme.paddingLarge,Theme.itemSizeLarge*4); height: failureCol.height+2*Theme.paddingMedium; radius: Theme.paddingSmall; color: "#24292e"
        Column { id: failureCol; x: Theme.paddingMedium; y: Theme.paddingMedium; width: parent.width-2*x; spacing: Theme.paddingSmall
            Label { width: parent.width; color: "white"; wrapMode: Text.WordWrap; text: qsTranslate("Browser", "Page did not finish loading. Check your connection and retry.") }
            Button { width: parent.width; text: qsTranslate("Browser", "Retry"); onClicked: { page.failed=false; web.reload() } }
            Button { width: parent.width; text: qsTranslate("Browser", "Dismiss"); onClicked: page.failed=false }
        }
    }
    Rectangle {
        z: 5; visible: page.notice.length>0; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: toolbar.top; width: Math.min(parent.width-2*Theme.paddingMedium, noticeText.implicitWidth+2*Theme.paddingMedium); height: Theme.itemSizeSmall; radius: Theme.paddingSmall; color: "#24292e"
        Label { id: noticeText; anchors.centerIn: parent; width: parent.width-2*Theme.paddingSmall; color: "white"; horizontalAlignment: Text.AlignHCenter; text: page.notice; font.pixelSize: Theme.fontSizeSmall }
    }
    // A fixed-height progress line overlays the edge rather than resizing the web view.
    Rectangle {
        z: 2; anchors.bottom: page.showToolbar ? toolbar.top : parent.bottom; anchors.bottomMargin: page.showToolbar ? 0 : page.safeBottom; anchors.left: parent.left
        width: parent.width * Math.max(0, Math.min(100, web.loadProgress))/100
        height: Math.max(2, Theme.paddingSmall/4)
        color: Theme.highlightColor; visible: web.loading && web.loadProgress<100 && page.settingsReady
    }
    Rectangle {
        z: 20; anchors.fill: parent; visible: page.navigationBlocked || page.pendingShare.length>0
        color: "#24292e"
        MouseArea { anchors.fill: parent }
        SilicaFlickable {
            anchors.fill: parent; contentHeight: confirmCol.y + confirmCol.height + Theme.paddingLarge + page.safeBottom; clip: true
            Column {
                id: confirmCol; x: Theme.horizontalPageMargin; y: Math.max(Theme.paddingLarge,page.safeTop+Theme.paddingMedium); width: parent.width-2*x; spacing: Theme.paddingMedium
                Label { width: parent.width; color: "white"; wrapMode: Text.WordWrap; text: page.navigationBlocked ? page.blockedNotice : qsTranslate("Browser", "Share this page link?"); font.pixelSize: Theme.fontSizeLarge }
                Label { width: parent.width; color: "#d9e1e6"; wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText; text: page.navigationBlocked ? page.pendingExternal : page.pendingShare; font.pixelSize: Theme.fontSizeSmall }
                Label { width: parent.width; color: "#bcc6cd"; wrapMode: Text.WordWrap; text: page.navigationBlocked ? qsTranslate("Browser", "The destination will open in your system browser, with its own cookies and permissions.") : qsTranslate("Browser", "The full URL may include private query parameters. Only share it with an intended recipient.") }
                Button { anchors.horizontalCenter: parent.horizontalCenter; visible: !page.navigationBlocked || page.pendingExternal.length>0; text: page.navigationBlocked ? qsTranslate("Browser", "Open in browser") : qsTranslate("Browser", "Share"); onClicked: { if(page.navigationBlocked) page.dispatchExternal(); else page.dispatchShare() } }
                Button { anchors.horizontalCenter: parent.horizontalCenter; visible: page.navigationBlocked && page.pendingExternal.indexOf("https://") === 0; text: qsTranslate("Browser", "Copy HTTPS link (no query)"); onClicked: { if (browserActions.copyUrl(page.pendingExternal)) page.blockedNotice=qsTranslate("Browser", "Link copied without query or fragment. Open it manually in your browser.") } }
                Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Browser", "Cancel"); onClicked: { if(page.navigationBlocked) page.returnToSite(); else page.pendingShare="" } }
            }
        }
    }
    Item {
        id: menuLayer
        z: 4; visible: page.menuOpen
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: parent.top; anchors.topMargin: page.safeTop
        anchors.bottom: page.showToolbar ? toolbar.top : parent.bottom; anchors.bottomMargin: page.showToolbar ? 0 : page.safeBottom
        Rectangle { anchors.fill: parent; color: "#66000000" }
        MouseArea { anchors.fill: parent; onClicked: page.menuOpen = false }
        Rectangle {
            id: menuPanel
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: Math.min(parent.height, menuCol.height + 2*Theme.paddingMedium)
            color: "#24292e"
            MouseArea { anchors.fill: parent }
            SilicaFlickable {
                anchors.fill: parent; clip: true
                contentHeight: menuCol.height + 2*Theme.paddingMedium
                Column {
                    id: menuCol
                    x: Theme.horizontalPageMargin; width: parent.width-2*x; y: Theme.paddingMedium
                    spacing: Theme.paddingSmall
                    Label { width: parent.width; color: "white"; text: siteTitle; textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: Theme.fontSizeMedium }
                    Label { width: parent.width; color: "#bcc6cd"; text: String(web.url).split(/[?#]/)[0]; textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: Theme.fontSizeExtraSmall }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: page.toolbarMode === "visible" ? qsTranslate("Browser", "Auto-hide toolbar") : qsTranslate("Browser", "Keep toolbar visible"); onClicked: page.setToolbarMode(page.toolbarMode === "visible" ? "auto" : "visible") }
                    Button { visible: page.toolbarMode !== "hidden"; width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: qsTranslate("Browser", "Always hide toolbar (use the pull-down menu)"); onClicked: page.setToolbarMode("hidden") }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: qsTranslate("Browser", "Copy page link"); onClicked: { page.menuOpen=false; page.notice=browserActions.copyUrl(String(web.url)) ? qsTranslate("Browser", "Link copied (without query or fragment)") : qsTranslate("Browser", "No HTTPS link to copy"); noticeTimer.restart() } }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: web.desktopMode ? qsTranslate("Browser", "Request mobile site") : qsTranslate("Browser", "Request desktop site"); onClicked: { page.menuOpen=false; web.desktopMode=!web.desktopMode; web.reload() } }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: qsTranslate("Browser", "Open current page in browser"); enabled: browserActions.canOpenBrowser(String(web.url)); onClicked: page.confirmExternal(String(web.url),false,true) }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: qsTranslate("Browser", "Share page link"); onClicked: page.shareCurrent() }
                    Label { width: parent.width; color: "#bcc6cd"; wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Browser", "Rendering rate: %1 · Set in WebNest").arg(siteFrameRate<0 ? qsTranslate("Browser", "Max (display default)") : qsTranslate("Browser", "%1 FPS").arg(siteFrameRate)) }
                    Label { width: parent.width; color: "#bcc6cd"; text: (page.basePixelRatio<=0 ? qsTranslate("Browser", "Page scale: %1% (unavailable)") : qsTranslate("Browser", "Page scale: %1%")).arg(page.pageZoomPercent) }
                    Row { width: parent.width; spacing: Theme.paddingSmall
                        Button { width: (parent.width-2*parent.spacing)/3; text: "−"; enabled: page.basePixelRatio>0; onClicked: page.applyPageZoom(page.pageZoomPercent-10) }
                        Button { width: (parent.width-2*parent.spacing)/3; text: "100%"; enabled: page.basePixelRatio>0; onClicked: page.applyPageZoom(100) }
                        Button { width: (parent.width-2*parent.spacing)/3; text: "+"; enabled: page.basePixelRatio>0; onClicked: page.applyPageZoom(page.pageZoomPercent+10) }
                    }
                    Label { width: parent.width; color: "#bcc6cd"; text: qsTranslate("Browser", "Text size: %1%").arg(page.textZoomPercent) }
                    Row { width: parent.width; spacing: Theme.paddingSmall
                        Button { width: (parent.width-2*parent.spacing)/3; text: "−"; onClicked: page.applyTextZoom(page.textZoomPercent-10) }
                        Button { width: (parent.width-2*parent.spacing)/3; text: "100%"; onClicked: page.applyTextZoom(100) }
                        Button { width: (parent.width-2*parent.spacing)/3; text: "+"; onClicked: page.applyTextZoom(page.textZoomPercent+10) }
                    }
                    Label { width: parent.width; color: "#bcc6cd"; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WordWrap; text: qsTranslate("Browser", "Zoom changes here are for this session. Save defaults in WebNest.") }
                    Label { width: parent.width; color: "#bcc6cd"; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WordWrap; text: siteDownloads ? qsTranslate("Browser", "Downloads enabled. Use the website's download action or long-press a link/image.") : qsTranslate("Browser", "Downloads disabled. Enable in WebNest's app settings.") }
                    Button { width: parent.width; color: "white"; backgroundColor: "#434a50"; highlightColor: "white"; highlightBackgroundColor: "#626a72"; text: qsTranslate("Browser", "Close menu"); onClicked: page.menuOpen = false }
                }
            }
        }
    }
    // Foreign HTTPS host indicator: plain text, no query or fragment; reserve
    // real viewport space so the indicator never covers the web content.
    Rectangle {
        id: domainStrip
        z: 3; visible: page.foreignHost.length > 0
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: parent.top; anchors.topMargin: page.safeTop
        height: domainLabel.implicitHeight + 2*Theme.paddingSmall
        color: "#24292e"
        Label {
            id: domainLabel; anchors.verticalCenter: parent.verticalCenter
            x: Theme.paddingMedium; width: parent.width-2*x
            color: "white"; textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WrapAnywhere
            text: qsTranslate("Browser", "Other website: %1").arg(page.foreignHost)
        }
    }
    // Same structure as Sailfish's WebViewFlickable: a non-scrolling
    // SilicaFlickable around the WebView, so that pulling down at the top of
    // the page opens the native Sailfish pull-down menu.
    SilicaFlickable {
        id: viewHost
        property var pageStack: page.nativeStack
        anchors.top: parent.top; anchors.topMargin: page.safeTop + (domainStrip.visible ? domainStrip.height : 0)
        anchors.bottom: parent.bottom; anchors.bottomMargin: page.safeBottom + (page.reserveToolbar ? toolbar.height : 0)
        anchors.left: parent.left; anchors.right: parent.right
        contentWidth: width; contentHeight: height
        quickScrollEnabled: false
        pressDelay: 0
        interactive: !web.textSelectionActive
        PullDownMenu {
            enabled: page.settingsReady && !page.navigationBlocked
            MenuItem { text: qsTranslate("Browser", "More options"); onClicked: page.menuOpen = true }
            MenuItem { text: qsTranslate("Browser", "Open current page in browser"); visible: browserActions.canOpenBrowser(String(web.url)); onClicked: page.confirmExternal(String(web.url),false,true) }
            MenuItem { text: qsTranslate("Browser", "Home"); onClicked: web.url = siteUrl }
            MenuItem { text: web.loading ? qsTranslate("Browser", "Stop loading") : qsTranslate("Browser", "Reload"); onClicked: { if (web.loading) web.stop(); else web.reload() } }
            MenuItem { text: qsTranslate("Browser", "Forward"); visible: web.canGoForward; onClicked: web.goForward() }
            MenuItem { text: qsTranslate("Browser", "Back"); enabled: web.canGoBack; onClicked: web.goBack() }
        }
        WebView {
            id: web
            webViewPage: page
            focus: true
            width: viewHost.width; height: viewHost.height
            viewportWidth: width
            viewportHeight: height
            chromeGestureEnabled: page.autoHide
            onLoadingChanged: { if (loading) { page.failed=false; failureTimer.stop() } else if (page.settingsReady) failureTimer.restart() }
            onUrlChanged: page.checkNavigation()
            // Keep WebView's own native picker and popup dispatcher intact.
            Connections {
                target: web
                onRecvAsyncMessage: page.receiveLinkMessage(message,data)
                onLinkClicked: {
                    if (page.foreground && browserActions.canOpenBrowser(url)) page.confirmExternal(url,false,false)
                }
            }
            onLoadedChanged: if (loaded) {
                page.failed=false; failureTimer.stop(); page.checkNavigation()
                if(!page.navigationBlocked && page.allowedInside(String(web.url))) {
                    page.lastLocalUrl=String(web.url)
                    if(page.textZoomPercent!==100) textZoomTimer.restart()
                }
            }
            privateMode: false
            downloadsEnabled: siteDownloads
            url: page.initialDocument
            onVisibleChanged: if (page.settingsReady) page.syncForeground()
            // Sailfish's WebView spins a large indicator over the page for as
            // long as it loads, and some sites never stop loading (adverts,
            // trackers). Keep it only until the page shows something.
            function quietenBusyIndicator() {
                for (var i=0; i<web.children.length; i++) {
                    var item=web.children[i]
                    if (item.hasOwnProperty("running") && item.hasOwnProperty("size"))
                        item.visible=Qt.binding(function() { return web.loading && !web.painted && web.loadProgress<100 })
                }
            }
            Component.onCompleted: {
                quietenBusyIndicator()
                WebEngineSettings.setPreference("gfx.webrender.compositor", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("gfx.webrender.compositor.force-enabled", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("layers.acceleration.disabled", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("layout.frame_rate", siteFrameRate, WebEngineSettings.IntPref)
                WebEngineSettings.setPreference("browser.disable_pickers_background_tabs", !sitePickerCompatibility, WebEngineSettings.BoolPref)
                WebEngineSettings.javascriptEnabled = siteScripts
                WebEngineSettings.cookieBehavior = siteBlockAll ? WebEngineSettings.BlockAll : WebEngineSettings.BlockThirdParty
                WebEngineSettings.setPreference("privacy.trackingprotection.enabled", siteTracking, WebEngineSettings.BoolPref)
                WebEngineSettings.popupEnabled = false
                WebEngineSettings.doNotTrack = true
                WebEngineSettings.colorScheme = siteColorScheme
                WebEngineSettings.setPreference("geo.enabled", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("media.navigator.permission.disabled", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("media.navigator.enabled", siteCapture, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("media.peerconnection.enabled", siteCapture, WebEngineSettings.BoolPref)
                if(siteDownloads) {
                    WebEngineSettings.downloadDir=browserActions.downloadDirectory()
                    WebEngineSettings.useDownloadDir=true
                }
                page.basePixelRatio=browserActions.initialPixelRatio(Number(WebEngineSettings.pixelRatio))
                if(page.basePixelRatio>0) page.applyPageZoom(page.pageZoomPercent)
                // Cross-domain mode uses Gecko's original navigation, with no
                // injected frame script. In the default mode the native URL guard
                // remains available if the optional link hook cannot be loaded.
                if (!siteAllowExternal) {
                    try {
                        web.addMessageListener("webnest:externalLink")
                        web.loadFrameScript(Qt.resolvedUrl("ExternalLinks.js"))
                    } catch(e) { console.warn("WebNest: link hook unavailable; native navigation guard retained") }
                }
                // Optional and independent of the link hook above.
                if (siteBlockAds) {
                    try { web.loadFrameScript(Qt.resolvedUrl("AdBlock.js")) }
                    catch(e) { console.warn("WebNest: advert blocking unavailable") }
                }
                WebEngineSettings.setPreference("signon.rememberSignons", false, WebEngineSettings.BoolPref)
                WebEngineSettings.setPreference("dom.security.https_only_mode", true, WebEngineSettings.BoolPref)
                page.settingsReady = true
                firstLoad.start()
                page.syncForeground()
            }
        }
    }
}
