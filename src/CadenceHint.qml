import QtQuick 2.12
// Binding.restoreMode below: the classic look keeps the inherited font and colour
import QtQml 2.15
import QtQuick.Controls 2.5
import QtQuick.Controls.Material 2.12

// The cadence of a treadmill has been about half (or twice) the usual one for its speed for 30 seconds, and it comes
// from a sensor whose cadence Doubling Cadence for Run changes (homeform::cadenceHint, treadmill::cadenceMismatch):
// the bar offers to turn the setting on (or off). The look is the one of ConsoleTypeHint.qml.
UiFrame {
    id: bar

    // the bar that is up already: this one stands above it
    property Item above: null

    readonly property var hint: window.rootReady ? rootItem.cadenceHint : ({})
    // treadmill::CadenceMismatch: 1 half of the usual cadence, 2 twice as much
    readonly property int kind: hint && hint.hint ? hint.hint : 0
    readonly property int cadence: hint && hint.cadence ? hint.cadence : 0

    visible: kind > 0
    z: 1000
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: window.getLeftPadding() + (window.ui.modern ? 16 : 10)
    anchors.rightMargin: window.getRightPadding() + (window.ui.modern ? 16 : 10)
    anchors.bottomMargin: above && above.visible ? above.anchors.bottomMargin + above.height + 8
                                                 : window.getBottomPadding() + (window.ui.modern ? 16 : 10)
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
            text: bar.kind === 2
                  ? qsTr("Cadence %1 is twice the usual one for this speed. Stop doubling it?").arg(bar.cadence)
                  : qsTr("Cadence %1 is half of the usual one for this speed. The sensor seems to count the steps of one leg. Double it?").arg(bar.cadence)
            color: window.ui.modern ? window.ui.bg : window.ui.ink(Material.foreground)
            font.weight: window.ui.modern ? Font.Normal : Font.Bold
            Binding on font.pixelSize { when: window.ui.modern; value: window.ui.fontLabel; restoreMode: Binding.RestoreBindingOrValue }
            wrapMode: Text.WordWrap
        }

        Label {
            // "Stop doubling" doesn't touch Half Cadence on Strava
            visible: bar.kind === 1
            width: parent.width
            text: qsTr("The cadence on Strava stays right: Half Cadence on Strava turns on too.")
            color: window.ui.modern ? window.ui.bg : window.ui.ink(Material.foreground)
            Binding on font.pixelSize { when: window.ui.modern; value: window.ui.fontLabel; restoreMode: Binding.RestoreBindingOrValue }
            wrapMode: Text.WordWrap
        }

        Flow {
            width: parent.width
            spacing: 8

            UiButton {
                highlighted: window.ui.modern
                inverse: true
                text: bar.kind === 2 ? qsTr("Stop doubling") : qsTr("Double")
                onClicked: rootItem.cadenceHintAccept()
            }
        }

        Flow {
            width: parent.width
            spacing: 8
            layoutDirection: Qt.RightToLeft

            UiButton {
                inverse: true
                text: qsTr("Not now")
                onClicked: rootItem.cadenceHintDismiss(false)
            }

            UiButton {
                inverse: true
                text: qsTr("Don't ask again")
                onClicked: rootItem.cadenceHintDismiss(true)
            }
        }
    }
}
