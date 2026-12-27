import QtQuick 2.0
import Sailfish.Silica 1.0

ApplicationWindow {
    id: window
    // Qt 5.6 cannot retranslate live bindings: after a language change the
    // manager page is built again, keeping the result message.
    property string reloadMessage: ""
    property bool reloadWanted: false
    function reloadPages() {
        if (!reloadWanted || pageStack.busy) return
        reloadWanted = false
        pageStack.replaceAbove(null, initialPage, {result: reloadMessage}, PageStackAction.Immediate)
    }
    Connections { target: pageStack; onBusyChanged: window.reloadPages() }
    allowedOrientations: defaultAllowedOrientations
    cover: Component { CoverBackground { Label { anchors.centerIn: parent; text: "WebNest" } } }
    initialPage: Component {
        Page {
            id: page
            property var entries: []
            property string result: ""
            property string pending: ""
            property string expanded: ""
            property string confirmAction: ""
            property bool adding: false
            // App whose settings started the last operation: its result is
            // shown next to its buttons, not only at the top of the page.
            property string active: ""
            property string lastAction: ""
            onPendingChanged: if (pending.length>0) lastAction=pending
            function validNumber(value,lo,hi) { return /^[0-9]+$/.test(value) && Number(value)>=lo && Number(value)<=hi }
            // Interface language of WebNest and its web apps: "system", "en"
            // or a catalogue code, kept by the registrar.
            property string language: "system"
            property var languageRows: []
            function languageName(code) {
                for (var i=0; i<languageRows.length; i++) if (languageRows[i].code===code) return languageRows[i].name
                return code
            }
            function chooseLanguage(code) {
                if (code===language) return
                active=""; confirmAction=""; pending="language"
                result=qsTranslate("Manager", "Checking owner authorisation for this change.")
                managerBackend.setLanguage(code)
            }
            function refresh() { entries = managerBackend.apps(); language = managerBackend.language() }
            function reloadList() { refresh(); result = qsTranslate("Manager", "App list refreshed. No system changes made.") }
            function repair() { pending = "sync"; result = qsTranslate("Manager", "Checking owner authorisation and repairing registrations."); managerBackend.sync() }
            function confirm(id,action,warning) {
                var token=id+":"+action
                if (confirmAction!==token) { confirmAction=token; result=warning; return false }
                confirmAction=""; pending=action; result=qsTranslate("Manager", "Checking owner authorisation for this change."); return true
            }
            Component.onCompleted: {
                var rows = managerBackend.languages()
                rows.sort(function(a,b) { return a.name.localeCompare(b.name) })
                rows.unshift({code: "system", name: qsTranslate("Manager", "System language")})
                languageRows = rows
                refresh()
            }
            // Leaves this signal handler before the page that owns it is replaced.
            Timer { id: reloadTimer; interval: 1; onTriggered: window.reloadPages() }
            Component {
                id: languagePage
                Page {
                    SilicaListView {
                        anchors.fill: parent
                        header: PageHeader { title: qsTranslate("Manager", "Interface language") }
                        model: page.languageRows
                        delegate: BackgroundItem {
                            id: languageRow
                            width: ListView.view.width
                            onClicked: { page.chooseLanguage(modelData.code); pageStack.pop() }
                            Label {
                                x: Theme.horizontalPageMargin; width: parent.width-2*x
                                anchors.verticalCenter: parent.verticalCenter
                                truncationMode: TruncationMode.Fade; textFormat: Text.PlainText
                                text: modelData.name
                                color: languageRow.highlighted || modelData.code===page.language ? Theme.highlightColor : Theme.primaryColor
                            }
                        }
                        VerticalScrollDecorator {}
                    }
                }
            }
            onStatusChanged: if (status === PageStatus.Active && !managerBackend.busy) refresh()
            Connections {
                target: managerBackend
                onFinished: {
                    page.result = message
                    if (success && page.pending === "language") { page.pending=""; window.reloadMessage=message; window.reloadWanted=true; reloadTimer.start(); return }
                    if (success && page.pending === "add") { nameField.text=""; urlField.text=""; scripts.checked=false; page.adding=false }
                    if(success && (page.pending === "erase" || page.pending === "remove")) page.expanded=""
                    page.pending=""; page.confirmAction=""; page.refresh()
                    if (!success && page.active.length>0) page.expanded=page.active
                }
            }
            SilicaFlickable {
                anchors.fill: parent; contentHeight: col.height + Theme.paddingLarge
                PullDownMenu {
                    MenuItem { text: qsTranslate("Manager", "Refresh app list"); enabled: !managerBackend.busy; onClicked: page.reloadList() }
                    MenuItem { text: qsTranslate("Manager", "Repair registrations"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: page.repair() }
                }
                Column {
                    id: col; width: parent.width; spacing: Theme.paddingMedium
                    PageHeader { title: "WebNest"; description: qsTranslate("Manager", "Private web applications · 0.3.2") }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.adding ? qsTranslate("Manager", "Cancel") : qsTranslate("Manager", "Add web app")
                        enabled: managerSandboxOK && !managerBackend.busy
                        onClicked: { page.adding=!page.adding; page.confirmAction="" }
                    }
                    Column {
                        width: parent.width; visible: page.adding; spacing: Theme.paddingSmall
                        TextField { id: urlField; width: parent.width; label: qsTranslate("Manager", "HTTPS address"); placeholderText: "https://theartsdesk.com/"; inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase; enabled: !managerBackend.busy }
                        TextField { id: nameField; width: parent.width; label: qsTranslate("Manager", "App name (shown in launcher)"); placeholderText: qsTranslate("Manager", "App name, e.g. The Arts Desk"); enabled: !managerBackend.busy }
                        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WordWrap; text: qsTranslate("Manager", "App name is optional. If blank, use the website hostname. Search parameters after ? or # are kept in the app's private data only.") }
                        TextSwitch { id: scripts; text: qsTranslate("Manager", "Allow website JavaScript"); description: qsTranslate("Manager", "Enable for interactive sites; off by default."); checked: false; enabled: !managerBackend.busy }
                        TextSwitch { id: discover; text: qsTranslate("Manager", "Find website icon"); description: qsTranslate("Manager", "Fetch public HTTPS icon files; use letters if unavailable."); checked: true; enabled: !managerBackend.busy }
                        Button {
                            anchors.horizontalCenter: parent.horizontalCenter; text: managerBackend.busy ? qsTranslate("Manager", "Working...") : qsTranslate("Manager", "Add app")
                            enabled: managerSandboxOK && !managerBackend.busy && urlField.text.trim().length>0
                            onClicked: { page.active=""; page.pending="add"; page.result=qsTranslate("Manager", "Checking owner authorisation and registering this app."); managerBackend.add(nameField.text,urlField.text,scripts.checked,discover.checked) }
                        }
                    }
                    BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: managerBackend.busy; visible: running; size: BusyIndicatorSize.Small }
                    Label { visible: managerBackend.busy; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; text: qsTranslate("Manager", "A registry operation or icon request is in progress. Do not retry until the result is shown.") }
                    Label { visible: page.result.length>0; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: page.result; font.pixelSize: Theme.fontSizeSmall }
                    Label { visible: !managerSandboxOK; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; text: qsTranslate("Manager", "Manager sandbox check failed. Changes are disabled.") }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Manager", "Registration changes use the active device owner's authorisation. WebNest does not ask for a separate password. See Security and Privacy in the source documentation.") }
                    ValueButton {
                        label: qsTranslate("Manager", "Interface language")
                        value: page.languageName(page.language)
                        description: qsTranslate("Manager", "Language of WebNest and its web apps. Websites keep their own language.")
                        enabled: managerSandboxOK && !managerBackend.busy
                        onClicked: pageStack.push(languagePage)
                    }
                    SectionHeader { text: qsTranslate("Manager", "Installed web apps") }
                    Label { visible: page.entries.length===0; x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor; wrapMode: Text.WordWrap; text: qsTranslate("Manager", "No web apps yet. Add a website above.") }
                    Repeater {
                        model: page.entries
                        delegate: Column {
                            id: appRow
                            property var item: modelData
                            property string ident: item.id
                            width: parent.width; spacing: Theme.paddingSmall
                            BackgroundItem {
                                width: parent.width; height: Math.max(Theme.itemSizeLarge,summary.height+2*Theme.paddingSmall)
                                onClicked: { page.expanded=page.expanded===appRow.ident ? "" : appRow.ident; page.confirmAction=""; page.active=page.expanded }
                                Row {
                                    id: summary; x: Theme.horizontalPageMargin; width: parent.width-2*x; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.paddingMedium
                                    Image {
                                        id: appIcon; width: Theme.iconSizeLauncher; height: width; anchors.verticalCenter: parent.verticalCenter
                                        source: "file:///usr/share/webnest-registry/"+appRow.ident+(appRow.item.iconRevision ? "-"+appRow.item.iconRevision : "")+".png"
                                        fillMode: Image.PreserveAspectFit; cache: false
                                        Label { anchors.centerIn: parent; visible: appIcon.status!==Image.Ready; text: appRow.item.name.charAt(0).toUpperCase(); font.pixelSize: Theme.fontSizeLarge }
                                    }
                                    Column {
                                        width: parent.width-appIcon.width-parent.spacing*2-arrow.width; spacing: Theme.paddingSmall
                                        Label { width: parent.width; text: appRow.item.name; textFormat: Text.PlainText; wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeMedium }
                                        Label { width: parent.width; text: appRow.item.url + (appRow.item.startQuery ? qsTranslate("Manager", " (+ private parameters)") : ""); textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                                        Label { width: parent.width; text: (appRow.item.javascript?qsTranslate("Manager", "JavaScript on"):qsTranslate("Manager", "JavaScript off"))+" · "+(appRow.item.blockAllCookies?qsTranslate("Manager", "No cookies"):qsTranslate("Manager", "Private cookies")); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                                    }
                                    Label { id: arrow; anchors.verticalCenter: parent.verticalCenter; text: page.expanded===appRow.ident ? "−" : "+"; color: Theme.secondaryColor }
                                }
                            }
                            Column {
                                width: parent.width; visible: page.expanded===appRow.ident; spacing: Theme.paddingSmall
                                TextField { id: editName; width: parent.width; label: qsTranslate("Manager", "App name (shown in launcher)"); placeholderText: qsTranslate("Manager", "App name"); text: appRow.item.name; enabled: !managerBackend.busy }
                                SectionHeader { text: qsTranslate("Manager", "Start address") }
                                TextField { id: startUrl; width: parent.width; label: qsTranslate("Manager", "Address opened at launch"); placeholderText: appRow.item.url; text: appRow.item.url; inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase; enabled: !managerBackend.busy }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: appRow.item.startQuery ? qsTranslate("Manager", "A private start address is saved; it is not shown here. Enter a full address on the same website to replace it, or the address above to reset it.") : qsTranslate("Manager", "Any page of the same website, with search parameters if needed. Parameters are kept in the app's private data only.") }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Save start address"); enabled: managerSandboxOK && !managerBackend.busy && startUrl.text.trim().length>0; onClicked: { page.active=appRow.ident; page.pending="start"; page.result=qsTranslate("Manager", "Saving start address."); managerBackend.setStartUrl(appRow.ident,startUrl.text) } }
                                Label { visible: page.active===appRow.ident && page.result.length>0 && page.lastAction==="start"; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                SectionHeader { text: qsTranslate("Manager", "Appearance") }
                                TextSwitch { id: notch; text: qsTranslate("Manager", "Avoid display notch"); description: qsTranslate("Manager", "Keep web content below the cut-out."); checked: appRow.item.notchCrop !== false; enabled: !managerBackend.busy }
                                ComboBox {
                                    id: toolbarMode; width: parent.width; label: qsTranslate("Manager", "Navigation toolbar"); enabled: !managerBackend.busy
                                    currentIndex: appRow.item.hideToolbar === true ? 2 : appRow.item.immersive === true ? 1 : 0
                                    description: [qsTranslate("Manager", "Always visible. The pull-down menu at the top of the page is also available."),
                                                  qsTranslate("Manager", "Hidden while scrolling; reveal it with an opposite scroll or the floating button."),
                                                  qsTranslate("Manager", "Never shown. Pull down at the top of the page for navigation and options.")][currentIndex]
                                    menu: ContextMenu {
                                        MenuItem { text: qsTranslate("Manager", "Always visible") }
                                        MenuItem { text: qsTranslate("Manager", "Auto-hide") }
                                        MenuItem { text: qsTranslate("Manager", "Always hidden") }
                                    }
                                }
                                QtObject { id: immersive; readonly property bool checked: toolbarMode.currentIndex === 1 }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Fetch website icon"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: { page.pending="icon"; page.result=qsTranslate("Manager", "Discovering website icons..."); managerBackend.fetchIcon(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Use letter icon"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: { page.pending="icon"; managerBackend.letterIcon(appRow.ident) } }
                                ComboBox {
                                    id: coverMode; width: parent.width; label: qsTranslate("Manager", "Multitasking cover"); enabled: !managerBackend.busy
                                    currentIndex: appRow.item.coverMode === "preview" ? 1 : appRow.item.coverMode === "minimal" ? 2 : 0
                                    menu: ContextMenu {
                                        MenuItem { text: qsTranslate("Manager", "Private (icon and name)") }
                                        MenuItem { text: qsTranslate("Manager", "Page preview") }
                                        MenuItem { text: qsTranslate("Manager", "Minimal (name and domain)") }
                                    }
                                }
                                ComboBox {
                                    id: colorScheme; width: parent.width; label: qsTranslate("Manager", "Website colours"); enabled: !managerBackend.busy
                                    currentIndex: appRow.item.colorScheme === "light" ? 1 : appRow.item.colorScheme === "dark" ? 2 : 0
                                    description: qsTranslate("Manager", "Light or dark version of sites that offer both. Restart the app to apply.")
                                    menu: ContextMenu {
                                        MenuItem { text: qsTranslate("Manager", "Automatic (follow the ambience)") }
                                        MenuItem { text: qsTranslate("Manager", "Light") }
                                        MenuItem { text: qsTranslate("Manager", "Dark") }
                                    }
                                }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Manager", "Page preview may show private page content on the Home screen. Private mode never intentionally displays website content. Restart the app to apply.") }
                                SectionHeader { text: qsTranslate("Manager", "Rendering and text") }
                                TextSwitch { id: maxRate; text: qsTranslate("Manager", "Max frame rate"); description: qsTranslate("Manager", "Use Gecko's normal display-driven timing. Turn off to enter a custom rate."); checked: !appRow.item.frameRate || appRow.item.frameRate === -1; enabled: !managerBackend.busy }
                                TextField { id: customRate; width: parent.width; visible: !maxRate.checked; label: qsTranslate("Manager", "Custom frame rate (15–240 FPS)"); placeholderText: "60"; text: appRow.item.frameRate > 0 ? String(appRow.item.frameRate) : "60"; inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 15; top: 240 } }
                                TextField { id: pageZoom; width: parent.width; label: qsTranslate("Manager", "Page scale (%)"); placeholderText: "100"; text: String(appRow.item.pageZoom || 100); inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 50; top: 200 } }
                                TextField { id: textZoom; width: parent.width; label: qsTranslate("Manager", "Text size (%)"); placeholderText: "100"; text: String(appRow.item.textZoom || 100); inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 50; top: 200 } }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Manager", "100% is the native default. Frame-rate changes apply at next launch; actual FPS depends on Gecko and the display. Pinch zoom remains available.") }
                                SectionHeader { text: qsTranslate("Manager", "Navigation") }
                                TextSwitch { id: externalNavigation; text: qsTranslate("Manager", "Open other websites inside this app"); description: qsTranslate("Manager", "Allow HTTPS links and sign-in redirects to other domains in this app's private browser profile. Those sites run with this app's existing permissions. Off: ask before opening links in the system browser. Restart to apply."); checked: appRow.item.allowExternalNavigation === true; enabled: !managerBackend.busy }
                                SectionHeader { text: qsTranslate("Manager", "Privacy") }
                                TextSwitch { id: allowJS; text: qsTranslate("Manager", "Allow JavaScript"); checked: appRow.item.javascript; enabled: !managerBackend.busy }
                                TextSwitch { id: blockAll; text: qsTranslate("Manager", "Block all cookies"); description: qsTranslate("Manager", "Third-party cookies are blocked regardless. Blocking all cookies may prevent login."); checked: appRow.item.blockAllCookies === true; enabled: !managerBackend.busy }
                                TextSwitch { id: tracking; text: qsTranslate("Manager", "Enhanced tracking protection"); description: qsTranslate("Manager", "Request Gecko's tracking protection; some sites may not work."); checked: appRow.item.trackingProtection === true; enabled: !managerBackend.busy }
                                TextSwitch { id: blockAds; text: qsTranslate("Manager", "Block adverts"); description: qsTranslate("Manager", "Stop requests to well-known advertising servers and hide the spaces they leave. Some sites may object."); checked: appRow.item.blockAds === true; enabled: !managerBackend.busy }
                                SectionHeader { text: qsTranslate("Manager", "Optional device permissions") }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; text: qsTranslate("Manager", "Off by default. These are app-wide OS permissions, not permission to a single selected file. A compromised web runtime could use any granted access. WebNest closes this app before saving.") }
                                TextSwitch { id: downloads; text: qsTranslate("Manager", "Downloads"); description: qsTranslate("Manager", "Read/write shared Downloads and use the system transfer engine (shared transfer metadata)."); checked: appRow.item.allowDownloads === true; enabled: !managerBackend.busy }
                                TextSwitch { id: pictures; text: qsTranslate("Manager", "Photos / Pictures"); description: qsTranslate("Manager", "Read and write the shared Pictures directory."); checked: appRow.item.allowPictures === true; enabled: !managerBackend.busy }
                                TextSwitch { id: mediaIndex; text: qsTranslate("Manager", "Media library index"); description: qsTranslate("Manager", "Allow the native picker to query indexed file names and metadata. Does not grant access to file contents; enable the relevant folder separately. Off by default."); checked: appRow.item.allowMediaIndex === true; enabled: !managerBackend.busy }
                                TextSwitch { id: documents; text: qsTranslate("Manager", "Documents"); checked: appRow.item.allowDocuments === true; enabled: !managerBackend.busy }
                                TextSwitch { id: videos; text: qsTranslate("Manager", "Video files"); checked: appRow.item.allowVideos === true; enabled: !managerBackend.busy }
                                TextSwitch { id: music; text: qsTranslate("Manager", "Music files"); checked: appRow.item.allowMusic === true; enabled: !managerBackend.busy }
                                TextSwitch {
                                    id: pickerCompat
                                    property bool fileAccess: downloads.checked || pictures.checked || documents.checked || videos.checked || music.checked
                                    text: qsTranslate("Manager", "File picker compatibility")
                                    description: qsTranslate("Manager", "Enable only if file selection does not open. Allows file selection dialogues from pages Gecko treats as background pages. This relaxes a browser safeguard, not file permissions. Off by default.")
                                    checked: appRow.item.pickerCompatibility === true
                                    enabled: !managerBackend.busy && fileAccess
                                }
                                TextSwitch { id: audio; text: qsTranslate("Manager", "Audio playback"); description: qsTranslate("Manager", "Sailjail's Audio permission may also expose recording at the OS level."); checked: appRow.item.allowAudio === true; enabled: !managerBackend.busy }
                                TextSwitch { id: mic; text: qsTranslate("Manager", "Microphone"); description: qsTranslate("Manager", "Allow microphone/audio access and request Gecko media capture. Confirm individual website prompts."); checked: appRow.item.allowMicrophone === true; enabled: !managerBackend.busy }
                                TextSwitch { id: camera; text: qsTranslate("Manager", "Camera"); description: qsTranslate("Manager", "Allow camera access and request Gecko media capture. Confirm individual website prompts."); checked: appRow.item.allowCamera === true; enabled: !managerBackend.busy }
                                Button {
                                    anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":settings" ? qsTranslate("Manager", "Confirm settings changes") : qsTranslate("Manager", "Save settings")
                                    enabled: managerSandboxOK && !managerBackend.busy && editName.text.trim().length>0 && (maxRate.checked || page.validNumber(customRate.text,15,240)) && page.validNumber(pageZoom.text,50,200) && page.validNumber(textZoom.text,50,200)
                                    onClicked: {
                                        var options={allowExternalNavigation:externalNavigation.checked,frameRate:maxRate.checked ? -1 : Number(customRate.text),pageZoom:Number(pageZoom.text),textZoom:Number(textZoom.text),allowDownloads:downloads.checked,allowPictures:pictures.checked,allowDocuments:documents.checked,allowVideos:videos.checked,allowMusic:music.checked,allowAudio:audio.checked,allowMicrophone:mic.checked,allowCamera:camera.checked,allowMediaIndex:mediaIndex.checked,pickerCompatibility:pickerCompat.fileAccess && pickerCompat.checked,coverMode:["private","preview","minimal"][coverMode.currentIndex],hideToolbar:toolbarMode.currentIndex===2,colorScheme:["auto","light","dark"][colorScheme.currentIndex],blockAds:blockAds.checked}
                                        var increases=options.pickerCompatibility && appRow.item.pickerCompatibility!==true
                                        for(var k in options) { if(k.indexOf("allow")===0 && options[k]===true && appRow.item[k]!==true) increases=true }
                                        if (!increases || page.confirm(appRow.ident,"settings",qsTranslate("Manager", "New permissions may grant shared file or hardware access; file picker compatibility weakens a browser safeguard. Allowing other websites inside the app lets them run with its existing permissions. Review your selection and tap again to confirm."))) {
                                            page.active=appRow.ident; page.confirmAction=""; page.pending="settings"; page.result=qsTranslate("Manager", "Saving settings. WebNest closes the web app first if it is open.")
                                            managerBackend.configure(appRow.ident,editName.text,allowJS.checked,blockAll.checked,tracking.checked,notch.checked,immersive.checked,JSON.stringify(options))
                                        }
                                    }
                                }
                                Label { visible: page.active===appRow.ident && page.result.length>0 && page.lastAction==="settings"; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Manager", "Settings apply on next launch. Location, contacts and accounts remain unavailable by design. Media capture and native downloads depend on the installed Gecko backend.") }
                                SectionHeader { text: qsTranslate("Manager", "Data and removal") }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":clear" ? qsTranslate("Manager", "Confirm clear browsing data") : qsTranslate("Manager", "Clear browsing data"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"clear",qsTranslate("Manager", "Close this app. Clearing its browsing profile removes login, cookies and website storage. Tap again to confirm."))) managerBackend.clearData(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":erase" ? qsTranslate("Manager", "Confirm erase and remove") : qsTranslate("Manager", "Remove app and erase data"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"erase",qsTranslate("Manager", "WebNest will close this app automatically, then permanently remove its launcher and private data. Tap again to confirm."))) managerBackend.erase(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":remove" ? qsTranslate("Manager", "Confirm launcher removal") : qsTranslate("Manager", "Remove launcher only"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"remove",qsTranslate("Manager", "WebNest will close this app automatically and remove its launcher, keeping private files on disk. Tap again to confirm."))) managerBackend.remove(appRow.ident) } }
                                Label { visible: page.confirmAction.indexOf(appRow.ident+":")===0; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                Button { visible: page.confirmAction.indexOf(appRow.ident+":")===0; anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Cancel"); onClicked: {page.confirmAction="";page.result=qsTranslate("Manager", "Cancelled.")} }
                            }
                            Separator { x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor }
                        }
                    }
                    Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Refresh app list"); enabled: !managerBackend.busy; onClicked: page.reloadList() }
                    Button { anchors.horizontalCenter: parent.horizontalCenter; text: qsTranslate("Manager", "Repair registrations"); enabled: managerSandboxOK && !managerBackend.busy; onClicked: page.repair() }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: qsTranslate("Manager", "Launch your web apps from the Sailfish app grid. Each has its own restricted process and browsing profile.") }
                }
                VerticalScrollDecorator {}
            }
        }
    }
}
