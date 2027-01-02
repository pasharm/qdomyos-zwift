import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.3
import QtTest 1.14
import "../../src"

// MachineRows.qml: the settings of other machines inside a section.
// Run: qmltestrunner -input tst/qml   (QT_QPA_PLATFORM=offscreen)
Item {
    // the names main.qml gives to the sections
    id: window
    width: 400
    height: 800
    property var ui: ({ modern: false, textMuted: "#9AA0A6" })
    property real textScale: 1
    property real scaledFontPx: 0
    property real plainFontPx: 14

    // rootItem of the app: the machine in use or the last one
    QtObject {
        id: rootItem
        property string machine: "bike"
        function lastMachine() { return machine }
    }

    Component {
        id: section
        // with the page around it: the settings and the filter go away with the section, not before it
        ColumnLayout {
            property alias filter: machineFilter
            property alias settings: store
            property alias remoteOn: store.remote
            property alias detailsOn: store.details
            QtObject {
                id: store
                property string settings_machine: ""
                property bool remote: false
                property bool details: true
            }
            MachineFilter { id: machineFilter; settings: store }
            property alias rows: rows
            property alias shared: shared
            property alias sharedHint: sharedHint
            property alias run: run
            property alias runHint: runHint
            property alias runHint2: runHint2
            property alias nextTitle: nextTitle
            property alias both: both
            property alias bothHint: bothHint
            property alias remote: remote
            property alias details: details
            property alias list: list
            property alias inner: inner

            Switch { id: shared }
            Label { id: sharedHint; wrapMode: Text.WordWrap; font.italic: true }
            Switch { id: run; property string machines: "treadmill" }
            Label { id: runHint; wrapMode: Text.WordWrap; font.italic: true }
            Label { id: runHint2; wrapMode: Text.WordWrap; font.italic: true }
            // the name of the next setting, not a description
            Label { id: nextTitle; wrapMode: Text.WordWrap }
            Switch { id: both; property string machines: "treadmill elliptical" }
            // about the setting before it as well
            Label { id: bothHint; property string machines: ""; wrapMode: Text.WordWrap; font.italic: true }
            Switch { id: remote; property string machines: settings.remote ? "" : "treadmill" }
            Switch { id: details; property string machines: "treadmill"; property bool wanted: settings.details }
            // a list with its name above it: one setting
            Label { id: list; property string machines: "rower"; wrapMode: Text.WordWrap }
            RowLayout { property string machines: "rower"; Switch { } }
            ColumnLayout {
                id: inner
                property string machines: "treadmill"
                property var machineFilter: null
            }
            MachineRows { id: rows; filter: machineFilter }
        }
    }

    TestCase {
        name: "MachineRows"
        when: windowShown

        function make(machine, values) {
            rootItem.machine = machine
            return createTemporaryObject(section, window, values || {})
        }

        function test_other_machines_are_left_out_with_their_descriptions() {
            var s = make("bike")
            verify(s.shared.visible)
            verify(s.sharedHint.visible)
            verify(!s.run.visible)
            verify(!s.runHint.visible)
            verify(!s.runHint2.visible)
            verify(s.nextTitle.visible)
            verify(!s.both.visible)
            verify(s.bothHint.visible)
        }

        function test_count_is_of_settings_not_of_texts() {
            // run, both, remote, details, the row of the list, inner
            var s = make("bike")
            compare(s.rows.hiddenCount, 6)
            verify(s.rows.visible)
            // only the row of the list
            compare(make("treadmill").rows.hiddenCount, 1)
        }

        function test_all_hides_nothing() {
            var s = make("")
            verify(s.run.visible)
            compare(s.rows.hiddenCount, 0)
            verify(!s.rows.visible)
        }

        function test_show_brings_them_up_until_another_chip() {
            var s = make("bike")
            s.rows.shown = true
            verify(s.run.visible)
            verify(s.runHint.visible)
            verify(s.rows.visible)
            compare(s.rows.othersOf(s.run), "treadmill")
            compare(s.rows.othersOf(s.shared), "")
            s.filter.choose("elliptical")
            verify(!s.rows.shown)
            verify(!s.run.visible)
            verify(s.both.visible)
            compare(s.rows.othersOf(s.both), "")
        }

        function test_button_of_the_page_brings_them_up() {
            var s = make("bike")
            s.filter.othersShown = true
            verify(s.run.visible)
            verify(!s.rows.visible)
        }

        // The names of what is on the page, from the top
        function onPage(s) {
            var names = { run: s.run, both: s.both, remote: s.remote, details: s.details, rows: s.rows, shared: s.shared,
                          nextTitle: s.nextTitle, bothHint: s.bothHint, runHint: s.runHint, list: s.list, inner: s.inner }
            return Object.keys(names).filter(function (name) { return names[name].visible })
                .sort(function (a, b) { return names[a].y - names[b].y }).join(" ")
        }
        function test_shown_under_the_button() {
            var s = make("bike", { width: 400 })
            var before = Array.prototype.slice.call(s.children)
            s.rows.shown = true
            waitForRendering(s)
            compare(onPage(s), "shared nextTitle bothHint rows run runHint both remote details list inner")
            // Put away: nothing moves, or a screen reader loses the button
            var shown = Array.prototype.slice.call(s.children)
            s.rows.shown = false
            waitForRendering(s)
            verify(shown.every(function (item, i) { return s.children[i] === item }))
            compare(onPage(s), "shared nextTitle bothHint rows")
            s.rows.shown = true
            waitForRendering(s)
            verify(shown.every(function (item, i) { return s.children[i] === item }))
            compare(onPage(s), "shared nextTitle bothHint rows run runHint both remote details list inner")
            // In their own places with another chip and with the button of the page
            s.filter.choose("treadmill")
            waitForRendering(s)
            verify(before.every(function (item, i) { return s.children[i] === item }))
            compare(onPage(s), "shared run runHint nextTitle both bothHint remote details inner rows")
            s.filter.choose("bike")
            s.rows.shown = true
            s.filter.othersShown = true
            waitForRendering(s)
            compare(onPage(s), "shared run runHint nextTitle both bothHint remote details list inner")
            s.filter.othersShown = false
            waitForRendering(s)
            compare(onPage(s), "shared nextTitle bothHint rows run runHint both remote details list inner")
            // Turned on from elsewhere while it is put away
            s.rows.shown = false
            s.settings.remote = true
            waitForRendering(s)
            compare(onPage(s), "shared nextTitle bothHint remote rows")
        }

        // An accessory that is on stays; switched off it stays until the section is opened again
        function test_accessory_in_use() {
            verify(!make("bike").remote.visible)
            var s = make("bike", { remoteOn: true })
            verify(s.remote.visible)
            s.settings.remote = false
            verify(s.remote.visible)
        }

        // Brought up, turned on and put away: it is in use now
        function test_accessory_turned_on_while_shown() {
            var s = make("bike")
            s.rows.shown = true
            s.settings.remote = true
            tryVerify(function () { return s.remote.y > s.rows.y }, 1000, "not taken from under the finger")
            s.rows.shown = false
            tryVerify(function () { return s.remote.y < s.rows.y }, 1000, "in its own place")
            verify(s.remote.visible)
            verify(!s.run.visible)
            compare(s.rows.hiddenCount, 5)
            s.settings.remote = false
            verify(s.remote.visible, "turned off in the same section")
            compare(s.rows.hiddenCount, 5)
            compare(s.rows.othersOf(s.remote), "")
        }

        // Turned on with its own machine, off with another one
        function test_accessory_turned_off_with_another_chip() {
            var s = make("treadmill")
            s.settings.remote = true
            s.filter.choose("bike")
            s.settings.remote = false
            verify(s.remote.visible)
            verify(!s.run.visible)
        }

        function test_condition_of_its_own() {
            var s = make("treadmill", { detailsOn: false })
            verify(!s.details.visible)
            s.settings.details = true
            verify(s.details.visible)
            s = make("bike", { detailsOn: false })
            compare(s.rows.hiddenCount, 5)
            s.rows.shown = true
            verify(!s.details.visible)
        }

        function test_section_inside_gets_the_filter() {
            var s = make("bike")
            compare(s.inner.machineFilter, s.filter)
            verify(!s.inner.visible)
        }
    }
}
