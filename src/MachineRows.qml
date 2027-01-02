import QtQuick 2.12
import QtQuick.Layouts 1.3

// The last row of a settings section: leaves out the settings of other machines and brings them up again, under its
// button: in their own places they pushed the button off the screen, and the user had to look for them above it.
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
    // The entries of marked that stand under the button, and all the children of the section as settings.qml has them
    property var moved: []
    property var order: []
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
            if (by.machines === "") {
                entry.machines = ""
                if (!rows.shown)
                    rows.arrange()
            }
        })
        return entry
    }

    // To the end of the section: a layout shows its children in the order they came to it
    function putLast(item) {
        var column = item.parent
        item.parent = column.parent
        item.parent = column
    }
    // The settings of other machines are under the button while "Show" has them up. Put away they stay there, so the
    // button is not touched under the finger or the screen reader, until one of them is to be seen in its own place
    function arrange() {
        var under = shown && !filter.othersShown
        var others = marked.filter(isOther)
        // Shown again
        if (under && others.length === moved.length && others.every(function (entry, i) { return entry === moved[i] }))
            return
        if (moved.length && (under || filter.othersShown || moved.some(function (entry) { return !isOther(entry) }))) {
            var from = order.indexOf(moved[0].item)
            for (var i = from; i < order.length; i++)
                putLast(order[i])
            moved = []
        }
        if (!under)
            return
        order = Array.prototype.slice.call(parent.children)
        moved = others
        for (var k = 0; k < moved.length; k++)
            putLast(moved[k].item)
    }
    onShownChanged: arrange()

    // The page goes up when the button is low on it, or the settings would come up below the edge of the screen. The
    // button stays on the page, a third from the top.
    // The page to scroll, while it does: the layout has the settings in at once (Qt 5.15.0) or with the next frame, and
    // the frames of the modern look add to it after that
    property Item page: null
    function pageAround() {
        for (var up = parent; up && up.contentY === undefined; up = up.parent) { }
        return up
    }
    function follow() {
        if (!page)
            return
        var y = rows.mapToItem(page.contentItem, 0, 0).y - page.height / 3
        scroll.stop()
        scroll.to = Math.max(page.contentY, Math.min(y, page.contentHeight - page.height))
        scroll.start()
    }
    Connections {
        target: rows.page
        ignoreUnknownSignals: true
        function onContentHeightChanged() { rows.follow() }
        // A finger on the page takes it over
        function onMovementStarted() {
            scroll.stop()
            rows.page = null
        }
    }
    NumberAnimation {
        id: scroll
        target: rows.page
        property: "contentY"
        duration: 200
        easing.type: Easing.OutCubic
        onFinished: rows.page = null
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
        function onCurrentChanged() {
            rows.shown = false
            rows.arrange()
        }
        function onOthersShownChanged() { rows.arrange() }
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
        onClicked: {
            scroll.stop()
            rows.page = rows.shown ? null : rows.pageAround()
            rows.shown = !rows.shown
            rows.follow()
        }
    }
}
