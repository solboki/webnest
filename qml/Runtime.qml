import QtQuick 2.0
import Sailfish.Silica 1.0

ApplicationWindow {
    id: runtimeWindow
    // Explicit stack reference for the embedded native picker.
    readonly property var webnestRuntimeStack: pageStack
    allowedOrientations: defaultAllowedOrientations
    // Let Lipstick provide its native window preview only on explicit opt-in.
    // Embedded Gecko may yield a blank thumbnail on some compositor versions.
    cover: siteReady && siteCoverMode === "preview" ? null : privateCover
    Component {
        id: privateCover
        CoverBackground {
            Column {
                anchors.centerIn: parent; width: parent.width - 2*Theme.paddingMedium; spacing: Theme.paddingSmall
                Image { visible: siteCoverMode !== "minimal" && status === Image.Ready; source: siteCoverIcon; width: Math.min(parent.width,Theme.iconSizeLauncher); height: visible ? width : 0; anchors.horizontalCenter: parent.horizontalCenter; fillMode: Image.PreserveAspectFit }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; textFormat: Text.PlainText; text: siteTitle }
                Label { visible: siteCoverMode === "minimal"; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor; textFormat: Text.PlainText; elide: Text.ElideRight; text: siteHost }
            }
        }
    }
    // A URL avoids loading the Gecko QML module at all if preflight fails.
    initialPage: siteReady ? Qt.resolvedUrl("Browser.qml") : failurePage
    Component {
        id: failurePage
        Page {
            SilicaFlickable {
                anchors.fill: parent; contentHeight: content.height + Theme.paddingLarge
                Column {
                    id: content; width: parent.width; spacing: Theme.paddingMedium
                    PageHeader { title: siteTitle; description: qsTranslate("Runtime", "WebNest security check") }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; text: siteFailure; textFormat: Text.PlainText; wrapMode: Text.WordWrap }
                    Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; wrapMode: Text.WordWrap; color: Theme.secondaryColor; text: qsTranslate("Runtime", "Close this app. Open WebNest and use Repair registrations, then reopen this app. If the same error persists, report it; do not disable the sandbox.") }
                    Repeater {
                        model: siteTests
                        delegate: Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.WordWrap; text: modelData.label + ": " + modelData.status }
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }
}
