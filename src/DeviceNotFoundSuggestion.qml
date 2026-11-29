import QtQuick 2.12
// Binding.restoreMode below: the classic look keeps the inherited font and colour
import QtQml 2.15
import QtQuick.Controls 2.5
import QtQuick.Controls.Material 2.12

// The Manual Device was not found by the first search while nothing is connected (homeform::manualDeviceMissing):
// another trainer may be on instead (a bike, while the Manual Device is the treadmill). "Choose" opens the window
// of Gym mode to connect one for this session, the setting stays (main.qml openDeviceChoice). Without the name of
// a device found: QZ does not know which of them is a trainer and which headphones or a heart rate sensor.
// The search goes on behind the bar: it goes away by itself once the trainer is connected.
// The look of the heart rate sensor bar (HeartRateSuggestion.qml): classic - the Material colours with an accent
// outline; modern - the inverse colours of the bottom bars. Over that bar when both show
UiFrame {
    id: bar

    // rootItem is set after main.qml is loaded
    readonly property string device: window.rootReady ? rootItem.manualDeviceMissing : ""
    // the heart rate sensor bar, to stand over it
    property Item below: null

    // and only while the choice is offered: not over a trainer connecting meanwhile, nor with Bluetooth off
    visible: device !== "" && window.deviceChoiceOffered
    // under the toasts (z: Infinity), above the pages
    z: 1000
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    // clear of the system bars and the cutout in any orientation, as the pages; the margins of HeartRateSuggestion
    anchors.leftMargin: window.getLeftPadding() + (window.ui.modern ? 16 : 10)
    anchors.rightMargin: window.getRightPadding() + (window.ui.modern ? 16 : 10)
    anchors.bottomMargin: window.getBottomPadding() + (window.ui.modern ? 16 : 10)
                          + (below && below.visible ? below.height + (window.ui.modern ? 8 : 10) : 0)
    height: content.implicitHeight + content.anchors.topMargin + content.anchors.bottomMargin
    radius: window.ui.modern ? 14 : 8
    fill: window.ui.modern ? window.ui.textMain : Material.background
    stroke: window.ui.modern ? window.ui.outline : Material.accent
    strokeWidth: window.ui.modern ? 0 : 1

    // the bar takes the taps, not the tiles under it
    MouseArea {
        anchors.fill: parent
        Accessible.ignored: true
    }

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        anchors.leftMargin: window.ui.modern ? 20 : 12
        anchors.rightMargin: window.ui.modern ? 20 : 12
        anchors.topMargin: window.ui.modern ? 14 : 12
        anchors.bottomMargin: window.ui.modern ? 14 : 12
        spacing: 8

        Label {
            width: parent.width
            text: qsTr("%1 not found. Choose another device?").arg(bar.device)
            color: window.ui.modern ? window.ui.bg : window.ui.ink(Material.foreground)
            font.weight: window.ui.modern ? Font.Normal : Font.Bold
            Binding on font.pixelSize { when: window.ui.modern; value: window.ui.fontLabel; restoreMode: Binding.RestoreBindingOrValue }
            wrapMode: Text.WordWrap
        }

        // Flow, not Row, as on the heart rate sensor bar: translated labels may not fit one row
        Flow {
            width: parent.width
            spacing: 8
            layoutDirection: Qt.RightToLeft

            // the texts of the heart rate sensor bar, translated already
            UiButton {
                highlighted: window.ui.modern
                inverse: true
                text: qsTranslate("HeartRateSuggestion", "Choose")
                onClicked: {
                    rootItem.manualDeviceMissingDismiss()
                    window.openDeviceChoice()
                }
            }

            UiButton {
                inverse: true
                text: qsTranslate("HeartRateSuggestion", "Not now")
                onClicked: rootItem.manualDeviceMissingDismiss()
            }
        }
    }
}
