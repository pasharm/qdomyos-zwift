import QtQuick 2.12
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.3

// The buttons of one controller (OpenBikeControl), modern look: a picture of the controller with the action written at each
// button, instead of six lists one under another. The settings are the ones of the classic look. The buttons are those of
// Zwift Play and Zwift Ride; the outline is a sketch of neither, only the places of the buttons are taken from them
ColumnLayout {
    id: card

    property var store
    property bool rightHand: false
    // The actions in the order of MyWhooshLink::Action, the setting is the number in it
    readonly property var actions: [
        qsTranslate("settings", "Disabled"), qsTranslate("settings", "Gear Up"), qsTranslate("settings", "Gear Down"),
        qsTranslate("settings", "Steer Left"), qsTranslate("settings", "Steer Right"), qsTranslate("settings", "U-Turn"),
        qsTranslate("settings", "Camera Angle"), qsTranslate("settings", "Emote"), qsTranslate("settings", "Tuck"),
        qsTranslate("settings", "Nav Up"), qsTranslate("settings", "Nav Down"), qsTranslate("settings", "Nav Left"),
        qsTranslate("settings", "Nav Right"), qsTranslate("settings", "Select/Confirm"), qsTranslate("settings", "Back/Cancel"),
        qsTranslate("settings", "Menu"), qsTranslate("settings", "Home")
    ]
    // From the top, first the ones written left of the picture, then right of it. label - the row of the classic look, the
    // name for the search and the screen reader; x, y - the button on the picture, from its middle; turn - of the arrow
    readonly property var buttons: rightHand ? [
        { key: "right_shoulder", label: qsTranslate("settings", "Right Shoulder:"), name: qsTr("Shoulder"), x: 0, y: -88 },
        { key: "right_z", label: qsTranslate("settings", "Right Z:"), name: "Z", x: -28, y: 0 },
        { key: "right_power", label: qsTranslate("settings", "Right Power:"), name: qsTr("Power button"), x: 0, y: 82 },
        { key: "right_y", label: qsTranslate("settings", "Right Y:"), name: "Y", x: 0, y: -28 },
        { key: "right_a", label: qsTranslate("settings", "Right A:"), name: "A", x: 28, y: 0 },
        { key: "right_b", label: qsTranslate("settings", "Right B:"), name: "B", x: 0, y: 28 }
    ] : [
        { key: "left_shoulder", label: qsTranslate("settings", "Left Shoulder:"), name: qsTr("Shoulder"), x: 0, y: -88 },
        { key: "left_left", label: qsTranslate("settings", "Left Left:"), name: qsTr("Left arrow"), x: -28, y: 0, turn: -90 },
        { key: "left_power", label: qsTranslate("settings", "Left Power:"), name: qsTr("Power button"), x: 0, y: 82 },
        { key: "left_up", label: qsTranslate("settings", "Left Up:"), name: qsTr("Up arrow"), x: 0, y: -28, turn: 0 },
        { key: "left_right", label: qsTranslate("settings", "Left Right:"), name: qsTr("Right arrow"), x: 28, y: 0, turn: 90 },
        { key: "left_down", label: qsTranslate("settings", "Left Down:"), name: qsTr("Down arrow"), x: 0, y: 28, turn: 180 }
    ]
    function actionOf(button) { return store["mywhoosh_link_" + button.key] }

    spacing: 4

    Label {
        text: card.rightHand ? qsTranslate("settings", "Right Controller Buttons") : qsTranslate("settings", "Left Controller Buttons")
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.accent
        font.pixelSize: window.ui.fontLabelLarge
        font.weight: Font.Medium
        Accessible.focusable: true
    }

    Item {
        id: area
        Layout.fillWidth: true
        Layout.topMargin: 4

        readonly property int bodyWidth: 96
        readonly property int bodyHeight: 224
        readonly property int gap: 8
        FontMetrics { id: hintMetrics; font.pixelSize: window.fontHint }
        FontMetrics { id: actionMetrics; font.pixelSize: window.ui.fontLabelLarge }
        // The widest word of the actions: it cannot be broken, only drawn a little smaller
        readonly property real widestWord: {
            var widest = 0
            // measured again with another text size: a call of advanceWidth does not bind to the font
            var px = actionMetrics.font.pixelSize
            for (var i = 0; i < card.actions.length; i++) {
                var words = card.actions[i].split("/").join("/ ").split(" ")
                for (var k = 0; k < words.length; k++)
                    widest = Math.max(widest, px > 0 ? actionMetrics.advanceWidth(words[k]) : 0)
            }
            return widest
        }
        // The actions beside the picture; no room for their words - under it, in two columns
        readonly property bool beside: (width - bodyWidth) / 2 - gap >= Math.max(84 * Math.max(1, window.textScale), 0.8 * widestWord + 16)
        readonly property real chipWidth: beside ? Math.min(240, (width - bodyWidth) / 2 - gap) : (width - gap) / 2
        // the left edges of the two columns, about the picture: a tablet has more room than the words need
        readonly property real leftX: beside ? middleX - bodyWidth / 2 - gap - chipWidth : 0
        readonly property real rightX: beside ? middleX + bodyWidth / 2 + gap : width - chipWidth
        readonly property real captionHeight: Math.ceil(hintMetrics.height)
        // two lines of an action
        readonly property real chipHeight: Math.max(48, 2 * Math.ceil(actionMetrics.height) + 8)
        readonly property real blockHeight: captionHeight + 2 + chipHeight
        readonly property real pitch: beside ? Math.max(blockHeight + 8, (bodyHeight + 8) / 3) : blockHeight + 8
        readonly property real listTop: beside ? 0 : bodyHeight + 12
        // the middle of the picture
        readonly property real middleX: width / 2
        readonly property real middleY: beside ? pitch + captionHeight + 2 + chipHeight / 2 : bodyHeight / 2
        implicitHeight: Math.max(listTop + 3 * pitch - 8, middleY + bodyHeight / 2)

        UiFrame {
            id: body
            x: area.middleX - width / 2
            y: area.middleY - height / 2
            width: area.bodyWidth
            height: area.bodyHeight
            radius: 44
            fill: window.ui.surface
            strokeWidth: 2
            stroke: window.ui.textMuted
        }

        // From an action to its button
        Repeater {
            model: area.beside ? card.buttons : []
            Rectangle {
                readonly property real fromX: index < 3 ? area.leftX + area.chipWidth : area.rightX
                readonly property real fromY: (index % 3) * area.pitch + area.captionHeight + 2 + area.chipHeight / 2
                readonly property real toX: area.middleX + modelData.x + (index < 3 ? -1 : 1) * (index % 3 === 0 && index < 3 ? 26 : 12)
                readonly property real toY: area.middleY + modelData.y
                transformOrigin: Item.Left
                x: fromX
                y: fromY - height / 2
                width: Math.sqrt((toX - fromX) * (toX - fromX) + (toY - fromY) * (toY - fromY))
                height: 1.5
                rotation: Math.atan2(toY - fromY, toX - fromX) * 180 / Math.PI
                antialiasing: true
                color: window.ui.textMuted
            }
        }

        // The buttons on the picture. A touch opens the list of the action; for a screen reader the list is the button
        Repeater {
            model: card.buttons
            UiFrame {
                readonly property bool shoulder: index === 0
                readonly property bool lit: pictureArea.pressed
                width: shoulder ? 60 : 32
                height: shoulder ? 22 : 32
                radius: height / 2
                x: area.middleX + modelData.x - width / 2
                y: area.middleY + modelData.y - height / 2
                // a button that does nothing is only an outline
                fill: card.actionOf(modelData) === 0 ? window.ui.surface : window.ui.accent
                strokeWidth: 1.5
                stroke: card.actionOf(modelData) === 0 ? window.ui.textMuted : window.ui.accent
                opacity: lit ? 0.7 : 1
                readonly property color ink: card.actionOf(modelData) === 0 ? window.ui.textMuted : window.ui.accentInk
                UiIcon {
                    anchors.centerIn: parent
                    visible: modelData.turn !== undefined || index === 2
                    width: 20
                    height: 20
                    name: index === 2 ? "power_settings_new" : "arrow_upward"
                    rotation: modelData.turn !== undefined ? modelData.turn : 0
                    color: parent.ink
                }
                Text {
                    anchors.centerIn: parent
                    visible: modelData.name.length === 1
                    text: modelData.name
                    color: parent.ink
                    font.pixelSize: 16 // style-check: ok a part of the picture, of one size with its button
                    font.weight: Font.Medium
                    Accessible.ignored: true
                }
                MouseArea {
                    id: pictureArea
                    anchors.centerIn: parent
                    width: Math.max(40, parent.width)
                    height: 40
                    onClicked: chips.itemAt(index).open()
                    Accessible.ignored: true
                }
            }
        }

        Repeater {
            id: chips
            model: card.buttons
            Item {
                id: chip
                // The name of the setting in the search, for the jump of settings.qml to this button
                readonly property string text: modelData.label
                readonly property bool litAlone: true
                readonly property string key: "mywhoosh_link_" + modelData.key
                readonly property bool off: action.currentIndex <= 0
                function open() { action.popup.open() }
                x: index < 3 ? area.leftX : area.rightX
                y: area.listTop + (index % 3) * area.pitch
                width: area.chipWidth
                height: area.blockHeight

                Text {
                    width: parent.width
                    height: area.captionHeight
                    text: modelData.name
                    elide: Text.ElideRight
                    color: window.ui.textMuted
                    font.pixelSize: window.fontHint
                    // said with the list
                    Accessible.ignored: true
                }
                UiComboBox {
                    id: action
                    y: area.captionHeight + 2
                    width: parent.width
                    height: area.chipHeight
                    topInset: 0
                    bottomInset: 0
                    padding: 0
                    leftPadding: 8
                    rightPadding: 8
                    // the whole box is the button: no room for an arrow beside the word
                    indicator: null
                    model: card.actions
                    savedIndex: card.store[chip.key]
                    Accessible.name: modelData.label + " " + displayText
                    onActivated: {
                        card.store[chip.key] = index
                        window.settings_restart_to_apply = true
                    }
                    contentItem: Text {
                        text: action.displayText
                        color: chip.off ? window.ui.textMuted : window.ui.textMain
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.WordWrap
                        // no elide and no maximumLineCount: with either, Qt 5.15 cuts a third line instead of a smaller text
                        fontSizeMode: Text.Fit
                        minimumPixelSize: 10
                        font.pixelSize: window.ui.fontLabelLarge
                        font.weight: chip.off ? Font.Normal : Font.Medium
                    }
                    background: UiFrame {
                        radius: 12
                        fill: action.pressed ? window.ui.surfaceHigh : chip.off ? window.ui.bg : window.ui.surfaceHighest
                        strokeWidth: chip.off || action.visualFocus ? 1 : 0
                        stroke: action.visualFocus ? window.ui.accent : window.ui.outline
                    }
                }
            }
        }
    }
}
