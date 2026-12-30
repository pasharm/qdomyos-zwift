import QtQuick 2.12
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.3

// Automatic Virtual Shifting, modern look: the profile, its two cadences on one scale and its four numbers, instead of the
// twelve fields of the three profiles one under another. The settings are the ones of the classic look and are read by
// homeform::ten_hz, which asks for the harder gear first
ColumnLayout {
    id: card

    property var store
    // The numbers on the card. A search result may ask for those of a profile that is not in use (showSetting)
    property int shown: inUse
    // homeform::ten_hz takes every other number for Cruise
    readonly property int inUse: store.automatic_virtual_shifting_profile === 1 || store.automatic_virtual_shifting_profile === 2
                                 ? store.automatic_virtual_shifting_profile : 0
    readonly property var names: [qsTranslate("settings", "Cruise"), qsTranslate("settings", "Climb"), qsTranslate("settings", "Sprint")]
    readonly property var icons: ["route", "landscape", "rocket_launch"]
    // The start of the keys of the profile: the ones of Cruise have no name of their own
    readonly property string keys: "automatic_virtual_shifting_" + ["", "climb_", "sprint_"][shown]
    readonly property int down: store[keys + "gear_down_cadence"]
    readonly property int up: store[keys + "gear_up_cadence"]

    // A number typed in a field, with a comma or a point; anything else keeps the number the field had
    function typed(text, was) {
        var digits = text.split("%").join("").split(",").join(".").trim()
        var number = Number(digits)
        return digits === "" || isNaN(number) ? was : number
    }
    // The field with the keyboard
    property Item editing: null
    // What was typed belongs to the profile that is left
    function takeTyped() {
        if (editing)
            editing.focus = false
    }
    function choose(profile) {
        takeTyped()
        store.automatic_virtual_shifting_profile = profile
        shown = Qt.binding(function () { return inUse })
    }
    // settings.qml jumpToSetting: the number of this key comes in sight, the profile in use stays
    function showSetting(key) {
        if (key.indexOf("_gear_") < 0)
            return
        takeTyped()
        shown = key.indexOf("_climb_") > 0 ? 1 : key.indexOf("_sprint_") > 0 ? 2 : 0
    }

    spacing: 8

    Rectangle {
        id: tabs
        // The name of the setting in the search, for the jump of settings.qml to the tabs
        readonly property string text: qsTranslate("settings", "Profile:")
        readonly property bool litAlone: true
        // The icons of all three or of none: no room beside a long name or a large text
        property real widest: 0
        function measure() {
            var most = 0
            for (var i = 0; i < names.count; i++)
                if (names.itemAt(i))
                    most = Math.max(most, names.itemAt(i).nameWidth)
            widest = most
        }
        readonly property bool withIcons: widest + 20 + 24 <= tabRow.width / 3
        Layout.fillWidth: true
        Layout.topMargin: 4
        implicitHeight: tabRow.implicitHeight
        radius: height / 2
        color: window.ui.surfaceHighest
        // the texts are made before the row knows them
        Component.onCompleted: measure()
        Row {
            id: tabRow
            width: parent.width
            Repeater {
                id: names
                model: 3
                Rectangle {
                    id: tab
                    readonly property real nameWidth: tabText.implicitWidth
                    onNameWidthChanged: tabs.measure()
                    readonly property bool selected: index === card.shown
                    width: tabRow.width / 3
                    height: Math.max(48, tabText.implicitHeight + 20)
                    radius: height / 2
                    color: selected ? window.ui.accent : tabArea.pressed ? window.ui.surfaceHigh : "transparent"
                    readonly property color ink: selected ? window.ui.accentInk : window.ui.textMain

                    Accessible.role: Accessible.RadioButton
                    Accessible.name: qsTranslate("settings", "Profile:") + " " + card.names[index]
                    Accessible.checkable: true
                    Accessible.checked: index === card.inUse
                    Accessible.focusable: true
                    Accessible.onPressAction: card.choose(index)

                    UiIcon {
                        id: tabIcon
                        visible: tabs.withIcons
                        width: 20
                        height: 20
                        x: (tab.width - tabText.implicitWidth - width - 6) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        name: card.icons[index]
                        color: tab.ink
                    }
                    Text {
                        id: tabText
                        x: tabIcon.visible ? tabIcon.x + tabIcon.width + 6 : 8
                        width: tabIcon.visible ? implicitWidth : tab.width - 16
                        height: tab.height
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: card.names[index]
                        elide: tabIcon.visible ? Text.ElideNone : Text.ElideRight
                        fontSizeMode: tabIcon.visible ? Text.FixedSize : Text.HorizontalFit
                        minimumPixelSize: 11
                        color: tab.ink
                        font.pixelSize: window.ui.fontLabelLarge
                        font.weight: Font.Medium
                        Accessible.ignored: true
                    }
                    MouseArea {
                        id: tabArea
                        anchors.fill: parent
                        onClicked: card.choose(index)
                        Accessible.ignored: true
                    }
                }
            }
        }
    }
    Label {
        visible: card.shown !== card.inUse
        text: qsTr("Profile in use: %1").arg(card.names[card.inUse])
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.textMuted
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }

    // The cadence from left to right: under the first number an easier gear, over the second a harder one
    Item {
        id: scale
        Layout.fillWidth: true
        Layout.topMargin: 8
        implicitHeight: 44 + marks.height
        readonly property real low: Math.min(40, card.down - 10, card.up - 10)
        readonly property real high: Math.max(120, card.up + 10)
        // QZ asks for the harder gear first, so the easier part ends where the harder one begins
        readonly property real downX: width * (Math.min(card.down, card.up) - low) / (high - low)
        readonly property real upX: width * (card.up - low) / (high - low)
        Accessible.role: Accessible.StaticText
        Accessible.name: qsTr("Easier gear at %1 rpm and under, harder gear at %2 rpm and over").arg(card.down).arg(card.up)
        Accessible.focusable: true

        Repeater {
            model: [
                { from: 0, to: scale.downX - 1.5, text: qsTr("Easier"), fill: window.ui.alpha(window.ui.accent, 0.3), ink: window.ui.textMain },
                { from: scale.downX + 1.5, to: scale.upX - 1.5, text: qsTr("Keep the gear"), fill: window.ui.surfaceHighest, ink: window.ui.textMain },
                { from: scale.upX + 1.5, to: scale.width, text: qsTr("Harder"), fill: window.ui.accent, ink: window.ui.accentInk }
            ]
            Rectangle {
                x: modelData.from
                width: Math.max(0, modelData.to - modelData.from)
                height: 44
                radius: 8
                color: modelData.fill
                visible: width > 0
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    // no room for a word in a narrow part
                    visible: parent.width >= 40
                    text: modelData.text
                    color: modelData.ink
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 9
                    font.pixelSize: window.ui.fontLabelLarge
                    font.weight: Font.Medium
                    Accessible.ignored: true
                }
            }
        }
        Item {
            id: marks
            y: 48
            width: parent.width
            height: upMark.implicitHeight
            Text {
                id: downMark
                // under its edge, but clear of the other number
                x: Math.max(0, Math.min(scale.downX - width / 2, upMark.x - width - 6))
                text: card.down
                color: window.ui.textMain
                font.pixelSize: window.ui.fontLabelLarge
                font.weight: Font.Medium
                Accessible.ignored: true
            }
            Text {
                id: upMark
                // clear of the unit, and with room for the other number before it
                x: Math.max(downMark.width + 6, Math.min(scale.upX - width / 2, unit.x - width - 6))
                text: card.up
                color: window.ui.textMain
                font.pixelSize: window.ui.fontLabelLarge
                font.weight: Font.Medium
                Accessible.ignored: true
            }
            Text {
                id: unit
                anchors.right: parent.right
                text: qsTr("rpm")
                color: window.ui.textMuted
                font.pixelSize: window.ui.fontLabelLarge
                Accessible.ignored: true
            }
        }
    }
    Label {
        visible: card.down >= card.up
        text: qsTr("The easier gear needs a lower cadence than the harder one: from %1 rpm QZ always takes a harder gear.").arg(card.up)
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.warning
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }

    Repeater {
        model: 2
        ColumnLayout {
            id: block
            readonly property bool harder: index === 1
            readonly property string title: harder ? qsTr("Harder gear") : qsTr("Easier gear")
            readonly property string key: card.keys + (harder ? "gear_up_" : "gear_down_")
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 4
            Label {
                text: block.title
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: window.ui.textMain
                font.pixelSize: window.ui.fontBody
                font.weight: Font.Medium
                // said with the fields
                Accessible.ignored: true
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 2 * 132 * Math.max(1, window.textScale) + columnSpacing ? 2 : 1
                columnSpacing: 12
                rowSpacing: 8
                Repeater {
                    model: 2
                    ColumnLayout {
                        id: number
                        readonly property bool litAlone: true
                        readonly property bool time: index === 1
                        readonly property string caption: time ? qsTr("For at least, seconds")
                            : block.harder ? qsTr("Cadence at or over, rpm") : qsTr("Cadence at or under, rpm")
                        // The name of the setting in the search, for the jump of settings.qml to this number
                        readonly property string text: qsTranslate("settings", block.harder
                            ? (time ? ["Cruise - Gear Up Time (seconds):", "Climb - Gear Up Time (seconds):", "Sprint - Gear Up Time (seconds):"]
                                    : ["Cruise - Gear Up Cadence (RPM):", "Climb - Gear Up Cadence (RPM):", "Sprint - Gear Up Cadence (RPM):"])[card.shown]
                            : (time ? ["Cruise - Gear Down Time (seconds):", "Climb - Gear Down Time (seconds):", "Sprint - Gear Down Time (seconds):"]
                                    : ["Cruise - Gear Down Cadence (RPM):", "Climb - Gear Down Cadence (RPM):", "Sprint - Gear Down Cadence (RPM):"])[card.shown])
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignBottom
                        spacing: 4
                        Label {
                            text: number.caption
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            color: window.ui.textMuted
                            font.pixelSize: window.fontHint
                            Accessible.ignored: true
                        }
                        UiSpinBox {
                            Layout.fillWidth: true
                            Accessible.name: block.title + ", " + number.caption + ": " + displayText
                            // TalkBack changes the value with increase()/decrease(), which do not emit
                            // valueModified, the signal that saves the field
                            Accessible.onIncreaseAction: {
                                increase()
                                valueModified()
                            }
                            Accessible.onDecreaseAction: {
                                decrease()
                                valueModified()
                            }
                            // the time in tenths of a second; more was saved in the classic look: it stays
                            readonly property int saved: number.time ? Math.round(card.store[block.key + "time"] * 10)
                                                                     : card.store[block.key + "cadence"]
                            from: 0
                            to: Math.max(number.time ? 600 : 250, saved)
                            stepSize: number.time ? 5 : 1
                            editable: true
                            // typed() reads the text; IntValidator would refuse the tenths
                            validator: null
                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                            // SpinBox takes typed text at Enter and when it loses the focus. - and + would count from the number
                            // before the typing, and a page that is left would forget it
                            up.onPressedChanged: if (up.pressed) focus = false
                            down.onPressedChanged: if (down.pressed) focus = false
                            onVisibleChanged: if (!visible) focus = false
                            onActiveFocusChanged: {
                                if (activeFocus)
                                    card.editing = this
                                else if (card.editing === this)
                                    card.editing = null
                            }
                            value: saved
                            textFromValue: function (value, locale) {
                                return number.time ? Number(value / 10).toLocaleString(locale, "f", 1) : String(value)
                            }
                            valueFromText: function (text) {
                                return number.time ? Math.round(card.typed(text, value / 10) * 10) : Math.round(card.typed(text, value))
                            }
                            onValueModified: {
                                if (number.time)
                                    card.store[block.key + "time"] = value / 10
                                else
                                    card.store[block.key + "cadence"] = value
                                // the tap has taken the place of the binding: another profile shows its own number
                                value = Qt.binding(function () { return saved })
                            }
                        }
                    }
                }
            }
        }
    }
    Label {
        text: qsTr("In between, QZ keeps the gear and starts the time again.")
        Layout.fillWidth: true
        Layout.topMargin: 4
        wrapMode: Text.WordWrap
        color: window.ui.textMuted
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }
}
