import QtQuick 2.7
import QtQuick.Layouts 1.3

// The last row of a settings section: leaves out the settings of other machines and brings them up again.
// A setting says which machines it is for: property string machines: "bike rower" (MachineFilter.qml). It is for the
// machines the setting works with, not for the ones it is of use to. The descriptions under the setting go with it; one
// that is about more settings than the one above it says its own machines, "" - for any.
// An accessory that is on is for any machine (machines: settings.zwift_click ? "" : "bike"): QZ waits for it before it
// connects any of them, and hidden it could not be turned off. Turned off it stays until the section is opened again, so
// the switch does not disappear under the finger.
// "visible" is set here: a setting with a condition of its own gives it as property bool wanted
Item {
    id: rows
    property var filter
    // The settings with machines of their own: { item, by: the item that names the machines, machines: the ones at the
    // opening, "" - it was for any since then, setting: false for a text }
    property var marked: []
    // "Show" of this section
    property bool shown: false
    readonly property bool others: shown || filter.othersShown
    readonly property int hiddenCount: {
        var count = 0
        for (var i = 0; i < marked.length; i++)
            if (marked[i].setting && marked[i].item.wanted !== false && isOther(marked[i]))
                count++
        return count
    }

    visible: hiddenCount > 0 && !filter.othersShown
    implicitHeight: button.implicitHeight
    Layout.fillWidth: true
    Layout.topMargin: 8

    function isOther(entry) {
        return !filter.fits(entry.machines) && !filter.fits(entry.by.machines)
    }
    // The machines of a setting of another machine, "" - of any other setting (UiSettingFrames.qml)
    function othersOf(item) {
        for (var i = 0; i < marked.length; i++)
            if (marked[i].item === item)
                return isOther(marked[i]) ? marked[i].machines : ""
        return ""
    }
    // A text: a description or the name of the control below it
    function isText(item) {
        return item.text !== undefined && item.wrapMode !== undefined && item.checked === undefined && item.readOnly === undefined
    }
    // A description as the settings write it: in italic, the modern look - in the muted colour
    function isDescription(item) {
        return isText(item) && (item.font.italic || Qt.colorEqual(item.color, window.ui.textMuted))
    }
    function mark(item, by) {
        var entry = { item: item, by: by, machines: by.machines, setting: !isText(item) && item.applyOnSelect === undefined }
        // A section inside: its header is dashed
        if (item.machineFilter !== undefined)
            item.machineFilter = filter
        // A section is made only while it is shown, and is visible with that (AccordionElement.qml)
        item[item.shown !== undefined ? "shown" : "visible"] = Qt.binding(function () {
            return item.wanted !== false && (rows.others || !rows.isOther(entry))
        })
        // An accessory turned on here stays too when it is turned off again
        by.machinesChanged.connect(function () {
            if (by.machines === "")
                entry.machines = ""
        })
        return entry
    }

    Component.onCompleted: {
        var list = []
        var above = null
        for (var i = 0; i < parent.children.length; i++) {
            var item = parent.children[i]
            if (item.machines !== undefined)
                above = item.machines !== "" ? item : null
            else if (!isDescription(item))
                above = null
            if (above)
                list.push(mark(item, above))
        }
        // Set, not filled: a change of the language runs the bindings again, and [] is one
        marked = list
    }

    // Another chip: the others are put away
    Connections {
        target: rows.filter
        function onCurrentChanged() { rows.shown = false }
    }

    // The width at once: see MachineOthersRow.qml
    UiButton {
        id: button
        width: rows.parent ? rows.parent.width : 0
        wrapsText: true
        wrapsScaled: true
        //: The end of a settings section, a button: how many settings for other kinds of machine it hides
        text: rows.shown ? qsTranslate("MachineOthersRow", "Hide settings for other machines")
                         : qsTr("Hidden for other machines: %1 · Show").arg(rows.hiddenCount)
        onClicked: rows.shown = !rows.shown
    }
}
