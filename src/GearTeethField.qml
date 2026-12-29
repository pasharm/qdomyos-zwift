import QtQuick 2.12
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.3
import "GearTableRules.js" as GearTableRules

// Wahoo Options, modern look: the teeth of the chainrings ("30, 43") or of the cassette ("10, 11, 12") typed in one field.
// Nothing is saved here: the page takes `teeth` when it is valid
ColumnLayout {
    id: field

    property string caption: ""
    property bool cassette: false
    // The teeth of the saved table, the smallest first; empty when its numbers are not teeth
    property var saved: []
    readonly property var teeth: GearTableRules.numbers(input.text)
    // The other field waits for this one: an empty one says what is missing
    property bool needed: false
    readonly property bool valid: cassette ? GearTableRules.cogsValid(teeth) && !GearTableRules.isRange(input.text)
                                           : GearTableRules.ringsValid(teeth)
    // compared as text: a new table with the same teeth must not take away what is being typed
    readonly property string savedTeeth: saved.join(", ")
    readonly property bool dirty: teeth.join(", ") !== savedTeeth
    signal accepted()

    function showSaved() {
        input.text = savedTeeth
        // a cassette wider than the field: its beginning, not its end
        input.cursorPosition = 0
    }
    // Not while the bindings are made: `dirty` reads savedTeeth for the first time then, and a text set from inside that
    // would leave it at the old value (the OK button lit on a page nobody has touched)
    property bool ready: false
    onSavedTeethChanged: if (ready) showSaved()
    Component.onCompleted: {
        ready = true
        showSaved()
    }

    spacing: 0

    Label {
        text: field.caption
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.textMain
        font.pixelSize: window.ui.fontLabelLarge
        // said with the field
        Accessible.ignored: true
    }
    UiTextField {
        id: input
        Layout.fillWidth: true
        invalid: !field.valid && (field.dirty || field.needed)
        // digits and what is between them; the numeric keyboards have no comma or dash on some phones
        inputMethodHints: Qt.ImhPreferNumbers | Qt.ImhNoPredictiveText
        horizontalAlignment: Text.AlignLeft
        Accessible.name: field.caption + ": " + text
        onAccepted: field.accepted()
    }
    Label {
        visible: input.invalid
        //: %1 - an example, "34, 50"; %2 - the limits of the teeth, "5-80"; %3 - the largest number of chainrings or cogs, "3"
        text: qsTr("Enter the teeth, e.g. %1. Limits: %2, count: %3").arg(field.cassette ? "11, 13, 15, 17, 19" : "34, 50")
                  .arg(GearTableRules.FEWEST_TEETH + "-" + (field.cassette ? GearTableRules.MOST_COG : GearTableRules.MOST_RING))
                  .arg(field.cassette ? GearTableRules.MOST_COGS : GearTableRules.MOST_RINGS)
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: window.ui.danger // style-check: ok the reason of the red ring
        font.pixelSize: window.fontHint
        Accessible.focusable: true
    }
}
