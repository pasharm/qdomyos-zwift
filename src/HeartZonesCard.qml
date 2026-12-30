import QtQuick 2.12
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.3
import "HeartZones.js" as HeartZones

// Heart Rate Zone Options, modern look: the numbers the zones are counted from, a preset with a word on it, the zones as a
// bar in beats per minute and their limits. The limits are the four settings of the classic look, in per cent of the maximum
ColumnLayout {
    id: card

    // HeartZonesModel of settings.qml
    property var zones
    readonly property var store: zones.store
    readonly property int maximum: Math.round(zones.maximum)
    // the colours of the tile Heart (homeform.cpp)
    readonly property var colors: ["lightsteelblue", "green", "yellow", "orange", "red"]
    readonly property var names: ({
        "even": qsTr("Even steps"), "reserve": qsTr("Heart rate reserve"), "threshold": qsTr("Threshold (Joe Friel, cycling)"),
        "qz": qsTr("QZ default")
    })
    readonly property var notes: ({
        "even": qsTr("60, 70, 80, 90 % of your maximum. Garmin and Polar use the same steps."),
        "reserve": qsTr("The same steps, counted from your resting heart rate up to the maximum."),
        "threshold": qsTr("From the heart rate you can hold in a hard 30 minute test. Enter it above as the threshold."),
        "qz": qsTr("70, 80, 90, 100 % of your maximum. Zone 5 starts at the maximum itself."),
        "": qsTr("Limits of your own.")
    })

    // A number typed in a field, with a comma or a point; anything else keeps the number the field had
    function typed(text, was) {
        var digits = text.split("%").join("").split(",").join(".").trim()
        var number = Number(digits)
        return digits === "" || isNaN(number) ? was : number
    }
    function rangeText(zone) {
        var range = HeartZones.beats(zones.limits, zones.maximum, zone)
        if (zone === 1)
            return qsTr("under %1 bpm").arg(range.last + 1)
        if (zone === 5)
            return qsTr("%1 bpm and over").arg(range.first)
        return range.last < range.first ? "–" : qsTr("%1 – %2 bpm").arg(range.first).arg(range.last)
    }

    spacing: 8

    Label {
        text: qsTr("Your heart rate")
        Layout.fillWidth: true
        Layout.topMargin: 4
        wrapMode: Text.WordWrap
        color: window.ui.accent
        font.pixelSize: window.ui.fontLabelLarge
        font.weight: Font.Medium
        Accessible.focusable: true
    }
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 2 * 132 * Math.max(1, window.textScale) + columnSpacing ? 2 : 1
        columnSpacing: 12
        rowSpacing: 8
        Repeater {
            model: ["age", "maximum", "resting", "threshold"]
            ColumnLayout {
                id: number
                readonly property string what: modelData
                readonly property string caption: what === "age" ? qsTr("Age") : what === "maximum" ? qsTr("Maximum, bpm")
                    : what === "resting" ? qsTr("Resting, bpm") : qsTr("Threshold, bpm")
                readonly property int saved: what === "age" ? card.store.age : what === "maximum" ? card.maximum
                    : what === "resting" ? card.store.heart_rate_resting : card.store.heart_rate_threshold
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
                    // said with the field
                    Accessible.ignored: true
                }
                UiSpinBox {
                    Layout.fillWidth: true
                    Accessible.name: number.caption + ": " + (number.what === "threshold" && value === 0 ? qsTr("not set") : displayText)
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
                    // the limits of the fields of the classic look; no threshold is 0
                    from: number.what === "age" ? 1 : number.what === "maximum" ? 100 : number.what === "resting" ? 20 : 0
                    to: number.what === "age" ? 120 : number.what === "resting" ? 200 : 250
                    editable: true
                    // typed() reads the text; IntValidator would refuse a digit after the dash
                    validator: null
                    inputMethodHints: Qt.ImhDigitsOnly
                    // SpinBox takes typed text at Enter and when it loses the focus. - and + would count from the number
                    // before the typing, and a page that is left would forget it
                    up.onPressedChanged: if (up.pressed) focus = false
                    down.onPressedChanged: if (down.pressed) focus = false
                    onVisibleChanged: if (!visible) focus = false
                    value: number.saved
                    textFromValue: function (value) { return number.what === "threshold" && value === 0 ? "–" : String(value) }
                    valueFromText: function (text) { return Math.round(card.typed(text.split("–").join(""), value)) }
                    onValueModified: {
                        var entered = value
                        if (number.what === "age")
                            card.store.age = entered
                        else if (number.what === "maximum")
                            card.zones.setMaximum(entered)
                        else if (number.what === "resting")
                            card.store.heart_rate_resting = entered
                        else if (card.store.heart_rate_threshold === 0 && entered === 1)
                            // the first tap: about where the threshold of most riders is, not 1
                            card.store.heart_rate_threshold = Math.round(0.9 * card.zones.maximum)
                        else
                            // under what a threshold can be: none again
                            card.store.heart_rate_threshold = entered < 80 ? 0 : entered
                        // the tap has taken the place of the binding
                        value = Qt.binding(function () { return number.saved })
                    }
                }
            }
        }
    }
    Label {
        text: card.store.heart_max_override_enable ? qsTr("The maximum is your own number, not 220 − age.")
                                                   : qsTr("The maximum is 220 − age. If you know your own, change it.")
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.textMuted
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }
    UiButton {
        visible: card.store.heart_max_override_enable
        applyOnSelect: false
        wrapsText: true
        text: qsTr("Use 220 − age")
        Layout.alignment: Qt.AlignRight
        onClicked: card.store.heart_max_override_enable = false
    }

    Label {
        text: qsTr("Zones")
        Layout.fillWidth: true
        Layout.topMargin: 8
        wrapMode: Text.WordWrap
        color: window.ui.accent
        font.pixelSize: window.ui.fontLabelLarge
        font.weight: Font.Medium
        Accessible.focusable: true
    }
    UiComboBox {
        Layout.fillWidth: true
        Accessible.name: qsTr("Zones") + ": " + displayText
        savedIndex: HeartZones.PRESETS.indexOf(card.zones.preset)
        displayText: currentIndex < 0 ? qsTr("Custom") : model[currentIndex]
        model: HeartZones.PRESETS.map(function (preset) { return card.names[preset] })
        onActivated: {
            // without a number it needs: the list goes back, the note under it says what is missing
            card.zones.choose(HeartZones.PRESETS[index])
            showSaved()
        }
    }
    Label {
        text: card.zones.wanted === "" ? card.notes[card.zones.preset]
            : card.zones.wanted === "threshold" && card.store.heart_rate_threshold === 0 ? card.notes["threshold"]
            : qsTr("The resting heart rate and the threshold must be lower than the maximum.")
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: card.zones.wanted !== "" ? window.ui.warning : window.ui.textMuted
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }

    // The five zones, as wide as their beats, from a half of the maximum
    Item {
        id: bar
        Layout.fillWidth: true
        implicitHeight: beatText.y + beatText.implicitHeight + 4
        readonly property real thickness: Math.round(window.ui.fontLabelLarge * 2.5)
        readonly property var limits: card.zones.limits
        readonly property real low: Math.min(50, limits[0] - 10)
        readonly property real high: Math.max(104, limits[3] + 4)
        readonly property var edges: [low].concat(limits).concat([high])
        function place(limit) { return width * (Math.max(low, Math.min(high, limit)) - low) / (high - low) }
        // Said by the rows below
        Accessible.ignored: true

        Repeater {
            model: 5
            Rectangle {
                x: bar.place(bar.edges[index])
                width: Math.max(0, bar.place(bar.edges[index + 1]) - x - 2)
                height: bar.thickness
                radius: 6
                color: card.colors[index]
                border.width: 1
                border.color: window.ui.outline
                Text {
                    anchors.centerIn: parent
                    visible: parent.width > implicitWidth + 4
                    text: index + 1
                    color: index === 1 || index === 4 ? "white" : "black" // style-check: ok on the colours of the zones
                    font.pixelSize: window.ui.fontLabelLarge
                    font.weight: Font.Medium
                    Accessible.ignored: true
                }
                Accessible.ignored: true
            }
        }
        Text {
            id: beatText
            y: bar.thickness + 4
            text: qsTr("bpm")
            color: window.ui.textMuted
            font.pixelSize: window.ui.fontBodySmall
            Accessible.ignored: true
        }
        Repeater {
            id: beatNumbers
            model: 4
            // from the end of "bpm" to the end of the bar, each number three digits wide
            readonly property real room: digits.implicitWidth + 6
            readonly property var places: HeartZones.apart(bar.limits.map(function (limit) {
                return Math.max(beatText.implicitWidth + 4 + room / 2, bar.place(limit))
            }), room, bar.width - room / 2)
            Text {
                x: beatNumbers.places[index] - width / 2
                y: beatText.y
                text: HeartZones.firstBeat(bar.limits[index], card.zones.maximum)
                color: window.ui.textMain
                font.pixelSize: window.ui.fontBodySmall
                Accessible.ignored: true
            }
        }
        Text {
            id: digits
            visible: false
            text: "200"
            font.pixelSize: window.ui.fontBodySmall
            Accessible.ignored: true
        }
    }
    Label {
        visible: !HeartZones.ascending(card.zones.limits)
        text: qsTr("Each limit must be higher than the one before, or a zone is never reached.")
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.warning
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }

    Repeater {
        model: 5
        RowLayout {
            id: zoneRow
            readonly property int zone: index + 1
            readonly property bool litAlone: true
            // The name of the setting in the search, for the jump of settings.qml to this row
            readonly property string text: index < 4 ? qsTranslate("settings", ["Zone 1 %:", "Zone 2 %:", "Zone 3 %:", "Zone 4 %:"][index]) : ""
            Layout.fillWidth: true
            Layout.minimumHeight: 48
            spacing: 10
            Rectangle {
                width: 8
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                radius: 4
                color: card.colors[index]
                border.width: 1
                border.color: window.ui.outline
                Accessible.ignored: true
            }
            GridLayout {
                id: zoneTexts
                readonly property real fieldWidth: 138 * Math.max(1, Math.min(1.3, window.textScale))
                // a large text: the field under the beats, not beside a column of single words
                columns: width >= fieldWidth + columnSpacing + 110 * Math.max(1, window.textScale) ? 2 : 1
                columnSpacing: 10
                rowSpacing: 4
                Layout.fillWidth: true
                Label {
                    text: qsTr("Zone %1").arg(zoneRow.zone) + "\n" + card.rangeText(zoneRow.zone)
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: window.ui.textMain
                    font.pixelSize: window.ui.fontLabelLarge
                    Accessible.name: qsTr("Zone %1").arg(zoneRow.zone) + ": " + card.rangeText(zoneRow.zone)
                    Accessible.focusable: true
                }
                UiSpinBox {
                    visible: zoneRow.zone < 5
                    Layout.fillWidth: zoneTexts.columns === 1
                    Layout.preferredWidth: zoneTexts.fieldWidth
                    Accessible.name: qsTr("Zone %1 ends at, % of the maximum").arg(zoneRow.zone) + ": " + displayText
                    Accessible.onIncreaseAction: {
                        increase()
                        valueModified()
                    }
                    Accessible.onDecreaseAction: {
                        decrease()
                        valueModified()
                    }
                    // tenths of a per cent: the presets counted from other numbers are not whole
                    from: 10
                    to: 1000
                    stepSize: 10
                    editable: true
                    // typed() reads the text; IntValidator would refuse the per cent sign and the tenths
                    validator: null
                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                    // SpinBox takes typed text at Enter and when it loses the focus. - and + would count from the number
                    // before the typing, and a page that is left would forget it
                    up.onPressedChanged: if (up.pressed) focus = false
                    down.onPressedChanged: if (down.pressed) focus = false
                    onVisibleChanged: if (!visible) focus = false
                    value: zoneRow.zone < 5 ? Math.round(card.zones.limits[index] * 10) : 1000
                    textFromValue: function (value, locale) {
                        return Number(value / 10).toLocaleString(locale, "f", value % 10 === 0 ? 0 : 1) + " %"
                    }
                    valueFromText: function (text) { return Math.round(card.typed(text, value / 10) * 10) }
                    onValueModified: {
                        var list = card.zones.limits.slice()
                        list[zoneRow.zone - 1] = value / 10
                        card.zones.wanted = ""
                        card.zones.write(list)
                        card.zones.recognize()
                        value = Qt.binding(function () { return Math.round(card.zones.limits[zoneRow.zone - 1] * 10) })
                    }
                }
            }
        }
    }
}
