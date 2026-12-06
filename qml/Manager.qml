import QtQuick 2.0
import Sailfish.Silica 1.0

ApplicationWindow {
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
            function refresh() { entries = managerBackend.apps() }
            function reloadList() { refresh(); result = "App list refreshed. No system changes made." }
            function repair() { pending = "sync"; result = "Checking owner authorisation and repairing registrations."; managerBackend.sync() }
            function confirm(id,action,warning) {
                var token=id+":"+action
                if (confirmAction!==token) { confirmAction=token; result=warning; return false }
                confirmAction=""; pending=action; result="Checking owner authorisation for this change."; return true
            }
            Component.onCompleted: { refresh() }
            onStatusChanged: if (status === PageStatus.Active && !managerBackend.busy) refresh()
            Connections {
                target: managerBackend
                onFinished: {
                    page.result = message
                    if (success && page.pending === "add") { nameField.text=""; urlField.text=""; scripts.checked=false; page.adding=false }
                    if(success && (page.pending === "erase" || page.pending === "remove")) page.expanded=""
                    page.pending=""; page.confirmAction=""; page.refresh()
                    if (!success && page.active.length>0) page.expanded=page.active
                }
            }
            SilicaFlickable {
                anchors.fill: parent; contentHeight: col.height + Theme.paddingLarge
                PullDownMenu {
                    MenuItem { text: "Refresh app list"; enabled: !managerBackend.busy; onClicked: page.reloadList() }
                    MenuItem { text: "Repair registrations"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: page.repair() }
                }
                Column {
                    id: col; width: parent.width; spacing: Theme.paddingMedium
                    PageHeader { title: "WebNest"; description: "Private web applications · 0.3.0 RC1" }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.adding ? "Cancel" : "Add web app"
                        enabled: managerSandboxOK && !managerBackend.busy
                        onClicked: { page.adding=!page.adding; page.confirmAction="" }
                    }
                    Column {
                        width: parent.width; visible: page.adding; spacing: Theme.paddingSmall
                        TextField { id: urlField; width: parent.width; label: "HTTPS address"; placeholderText: "https://theartsdesk.com/"; inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase; enabled: !managerBackend.busy }
                        TextField { id: nameField; width: parent.width; label: "App name (shown in launcher)"; placeholderText: "App name, e.g. The Arts Desk"; enabled: !managerBackend.busy }
                        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WordWrap; text: "App name is optional. If blank, use the website hostname. Search parameters after ? or # are kept in the app's private data only." }
                        TextSwitch { id: scripts; text: "Allow website JavaScript"; description: "Enable for interactive sites; off by default."; checked: false; enabled: !managerBackend.busy }
                        TextSwitch { id: discover; text: "Find website icon"; description: "Fetch public HTTPS icon files; use letters if unavailable."; checked: true; enabled: !managerBackend.busy }
                        Button {
                            anchors.horizontalCenter: parent.horizontalCenter; text: managerBackend.busy ? "Working..." : "Add app"
                            enabled: managerSandboxOK && !managerBackend.busy && urlField.text.trim().length>0
                            onClicked: { page.active=""; page.pending="add"; page.result="Checking owner authorisation and registering this app."; managerBackend.add(nameField.text,urlField.text,scripts.checked,discover.checked) }
                        }
                    }
                    BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: managerBackend.busy; visible: running; size: BusyIndicatorSize.Small }
                    Label { visible: managerBackend.busy; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; text: "A registry operation or icon request is in progress. Do not retry until the result is shown." }
                    Label { visible: page.result.length>0; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: page.result; font.pixelSize: Theme.fontSizeSmall }
                    Label { visible: !managerSandboxOK; x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; text: "Manager sandbox check failed. Changes are disabled." }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: "Registration changes use the active device owner's authorisation. WebNest does not ask for a separate password. See Security and Privacy in the source documentation." }
                    SectionHeader { text: "Installed web apps" }
                    Label { visible: page.entries.length===0; x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor; wrapMode: Text.WordWrap; text: "No web apps yet. Add a website above." }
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
                                        Label { width: parent.width; text: appRow.item.url + (appRow.item.startQuery ? " (+ private parameters)" : ""); textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                                        Label { width: parent.width; text: "JavaScript "+(appRow.item.javascript?"on":"off")+" · "+(appRow.item.blockAllCookies?"No cookies":"Private cookies"); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                                    }
                                    Label { id: arrow; anchors.verticalCenter: parent.verticalCenter; text: page.expanded===appRow.ident ? "−" : "+"; color: Theme.secondaryColor }
                                }
                            }
                            Column {
                                width: parent.width; visible: page.expanded===appRow.ident; spacing: Theme.paddingSmall
                                TextField { id: editName; width: parent.width; label: "App name (shown in launcher)"; placeholderText: "App name"; text: appRow.item.name; enabled: !managerBackend.busy }
                                SectionHeader { text: "Start address" }
                                TextField { id: startUrl; width: parent.width; label: "Address opened at launch"; placeholderText: appRow.item.url; text: appRow.item.url; inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase; enabled: !managerBackend.busy }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: appRow.item.startQuery ? "A private start address is saved; it is not shown here. Enter a full address on the same website to replace it, or the address above to reset it." : "Any page of the same website, with search parameters if needed. Parameters are kept in the app's private data only." }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Save start address"; enabled: managerSandboxOK && !managerBackend.busy && startUrl.text.trim().length>0; onClicked: { page.active=appRow.ident; page.pending="start"; page.result="Saving start address."; managerBackend.setStartUrl(appRow.ident,startUrl.text) } }
                                Label { visible: page.active===appRow.ident && page.result.length>0 && page.lastAction==="start"; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                SectionHeader { text: "Appearance" }
                                TextSwitch { id: notch; text: "Avoid display notch"; description: "Keep web content below the cut-out."; checked: appRow.item.notchCrop !== false; enabled: !managerBackend.busy }
                                TextSwitch { id: immersive; text: "Auto-hide navigation"; description: "Reveal with an opposite scroll or the floating menu."; checked: appRow.item.immersive === true; enabled: !managerBackend.busy }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Fetch website icon"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: { page.pending="icon"; page.result="Discovering website icons..."; managerBackend.fetchIcon(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Use letter icon"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: { page.pending="icon"; managerBackend.letterIcon(appRow.ident) } }
                                ComboBox {
                                    id: coverMode; width: parent.width; label: "Multitasking cover"; enabled: !managerBackend.busy
                                    currentIndex: appRow.item.coverMode === "preview" ? 1 : appRow.item.coverMode === "minimal" ? 2 : 0
                                    menu: ContextMenu {
                                        MenuItem { text: "Private (icon and name)" }
                                        MenuItem { text: "Page preview" }
                                        MenuItem { text: "Minimal (name and domain)" }
                                    }
                                }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: "Page preview may show private page content on the Home screen. Private mode never intentionally displays website content. Restart the app to apply." }
                                SectionHeader { text: "Rendering and text" }
                                TextSwitch { id: maxRate; text: "Max frame rate"; description: "Use Gecko's normal display-driven timing. Turn off to enter a custom rate."; checked: !appRow.item.frameRate || appRow.item.frameRate === -1; enabled: !managerBackend.busy }
                                TextField { id: customRate; width: parent.width; visible: !maxRate.checked; label: "Custom frame rate (15–240 FPS)"; placeholderText: "60"; text: appRow.item.frameRate > 0 ? String(appRow.item.frameRate) : "60"; inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 15; top: 240 } }
                                TextField { id: pageZoom; width: parent.width; label: "Page scale (%)"; placeholderText: "100"; text: String(appRow.item.pageZoom || 100); inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 50; top: 200 } }
                                TextField { id: textZoom; width: parent.width; label: "Text size (%)"; placeholderText: "100"; text: String(appRow.item.textZoom || 100); inputMethodHints: Qt.ImhDigitsOnly; enabled: !managerBackend.busy; validator: IntValidator { bottom: 50; top: 200 } }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: "100% is the native default. Frame-rate changes apply at next launch; actual FPS depends on Gecko and the display. Pinch zoom remains available." }
                                SectionHeader { text: "Navigation" }
                                TextSwitch { id: externalNavigation; text: "Open other websites inside this app"; description: "Allow HTTPS links and sign-in redirects to other domains in this app's private browser profile. Those sites run with this app's existing permissions. Off: ask before opening links in the system browser. Restart to apply."; checked: appRow.item.allowExternalNavigation === true; enabled: !managerBackend.busy }
                                SectionHeader { text: "Privacy" }
                                TextSwitch { id: allowJS; text: "Allow JavaScript"; checked: appRow.item.javascript; enabled: !managerBackend.busy }
                                TextSwitch { id: blockAll; text: "Block all cookies"; description: "Third-party cookies are blocked regardless. Blocking all cookies may prevent login."; checked: appRow.item.blockAllCookies === true; enabled: !managerBackend.busy }
                                TextSwitch { id: tracking; text: "Enhanced tracking protection"; description: "Request Gecko's tracking protection; some sites may not work."; checked: appRow.item.trackingProtection === true; enabled: !managerBackend.busy }
                                SectionHeader { text: "Optional device permissions" }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; text: "Off by default. These are app-wide OS permissions, not permission to a single selected file. A compromised web runtime could use any granted access. WebNest closes this app before saving." }
                                TextSwitch { id: downloads; text: "Downloads"; description: "Read/write shared Downloads and use the system transfer engine (shared transfer metadata)."; checked: appRow.item.allowDownloads === true; enabled: !managerBackend.busy }
                                TextSwitch { id: pictures; text: "Photos / Pictures"; description: "Read and write the shared Pictures directory."; checked: appRow.item.allowPictures === true; enabled: !managerBackend.busy }
                                TextSwitch { id: mediaIndex; text: "Media library index"; description: "Allow the native picker to query indexed file names and metadata. Does not grant access to file contents; enable the relevant folder separately. Off by default."; checked: appRow.item.allowMediaIndex === true; enabled: !managerBackend.busy }
                                TextSwitch { id: documents; text: "Documents"; checked: appRow.item.allowDocuments === true; enabled: !managerBackend.busy }
                                TextSwitch { id: videos; text: "Video files"; checked: appRow.item.allowVideos === true; enabled: !managerBackend.busy }
                                TextSwitch { id: music; text: "Music files"; checked: appRow.item.allowMusic === true; enabled: !managerBackend.busy }
                                TextSwitch {
                                    id: pickerCompat
                                    property bool fileAccess: downloads.checked || pictures.checked || documents.checked || videos.checked || music.checked
                                    text: "File picker compatibility"
                                    description: "Enable only if file selection does not open. Allows file selection dialogues from pages Gecko treats as background pages. This relaxes a browser safeguard, not file permissions. Off by default."
                                    checked: appRow.item.pickerCompatibility === true
                                    enabled: !managerBackend.busy && fileAccess
                                }
                                TextSwitch { id: audio; text: "Audio playback"; description: "Sailjail's Audio permission may also expose recording at the OS level."; checked: appRow.item.allowAudio === true; enabled: !managerBackend.busy }
                                TextSwitch { id: mic; text: "Microphone"; description: "Allow microphone/audio access and request Gecko media capture. Confirm individual website prompts."; checked: appRow.item.allowMicrophone === true; enabled: !managerBackend.busy }
                                TextSwitch { id: camera; text: "Camera"; description: "Allow camera access and request Gecko media capture. Confirm individual website prompts."; checked: appRow.item.allowCamera === true; enabled: !managerBackend.busy }
                                Button {
                                    anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":settings" ? "Confirm settings changes" : "Save settings"
                                    enabled: managerSandboxOK && !managerBackend.busy && editName.text.trim().length>0 && (maxRate.checked || page.validNumber(customRate.text,15,240)) && page.validNumber(pageZoom.text,50,200) && page.validNumber(textZoom.text,50,200)
                                    onClicked: {
                                        var options={allowExternalNavigation:externalNavigation.checked,frameRate:maxRate.checked ? -1 : Number(customRate.text),pageZoom:Number(pageZoom.text),textZoom:Number(textZoom.text),allowDownloads:downloads.checked,allowPictures:pictures.checked,allowDocuments:documents.checked,allowVideos:videos.checked,allowMusic:music.checked,allowAudio:audio.checked,allowMicrophone:mic.checked,allowCamera:camera.checked,allowMediaIndex:mediaIndex.checked,pickerCompatibility:pickerCompat.fileAccess && pickerCompat.checked,coverMode:["private","preview","minimal"][coverMode.currentIndex]}
                                        var increases=options.pickerCompatibility && appRow.item.pickerCompatibility!==true
                                        for(var k in options) { if(k.indexOf("allow")===0 && options[k]===true && appRow.item[k]!==true) increases=true }
                                        if (!increases || page.confirm(appRow.ident,"settings","New permissions may grant shared file or hardware access; file picker compatibility weakens a browser safeguard. Allowing other websites inside the app lets them run with its existing permissions. Review your selection and tap again to confirm.")) {
                                            page.active=appRow.ident; page.confirmAction=""; page.pending="settings"; page.result="Saving settings. WebNest closes the web app first if it is open."
                                            managerBackend.configure(appRow.ident,editName.text,allowJS.checked,blockAll.checked,tracking.checked,notch.checked,immersive.checked,JSON.stringify(options))
                                        }
                                    }
                                }
                                Label { visible: page.active===appRow.ident && page.result.length>0 && page.lastAction==="settings"; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: "Settings apply on next launch. Location, contacts and accounts remain unavailable by design. Media capture and native downloads depend on the installed Gecko backend." }
                                SectionHeader { text: "Data and removal" }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":clear" ? "Confirm clear browsing data" : "Clear browsing data"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"clear","Close this app. Clearing its browsing profile removes login, cookies and website storage. Tap again to confirm.")) managerBackend.clearData(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":erase" ? "Confirm erase and remove" : "Remove app and erase data"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"erase","WebNest will close this app automatically, then permanently remove its launcher and private data. Tap again to confirm.")) managerBackend.erase(appRow.ident) } }
                                Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.confirmAction===appRow.ident+":remove" ? "Confirm launcher removal" : "Remove launcher only"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: { if(page.confirm(appRow.ident,"remove","WebNest will close this app automatically and remove its launcher, keeping private files on disk. Tap again to confirm.")) managerBackend.remove(appRow.ident) } }
                                Label { visible: page.confirmAction.indexOf(appRow.ident+":")===0; x: Theme.horizontalPageMargin; width: parent.width-2*x; text: page.result; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                                Button { visible: page.confirmAction.indexOf(appRow.ident+":")===0; anchors.horizontalCenter: parent.horizontalCenter; text: "Cancel"; onClicked: {page.confirmAction="";page.result="Cancelled."} }
                            }
                            Separator { x: Theme.horizontalPageMargin; width: parent.width-2*x; color: Theme.secondaryColor }
                        }
                    }
                    Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Refresh app list"; enabled: !managerBackend.busy; onClicked: page.reloadList() }
                    Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Repair registrations"; enabled: managerSandboxOK && !managerBackend.busy; onClicked: page.repair() }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall; text: "Launch your web apps from the Sailfish app grid. Each has its own restricted process and browsing profile." }
                }
                VerticalScrollDecorator {}
            }
        }
    }
}
