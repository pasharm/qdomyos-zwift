import QtQuick 2.12
import QtTest 1.12
import "qrc:/MachineTypes.js" as MachineTypes

// The settings page and the tiles page of the app, by kind of machine (MachineFilter.qml), in both looks: what a chip
// shows, that it changes nothing else, the search, another machine, a restart. PagesHost.qml stands for the main window.
// Built and run by .github/workflows/settings-fields.yml, see pages.pro
Item {
    id: root
    width: 640
    height: 960

    Loader { id: hostLoader; anchors.fill: parent }

    TestCase {
        id: testCase
        name: "SettingsPages"
        when: windowShown

        readonly property var host: hostLoader.item

        SignalSpy { id: madeSpy; signalName: "madeChanged" }

        // The sections of the settings page that are for one kind of machine
        readonly property var sections: ({
            "Bike Options": "bike",
            "Treadmill Options": "treadmill",
            "Rower Options": "rower",
            "Elliptical Options": "elliptical"
        })
        // The settings QZ reads for machines whose section they do not stand in: SharedSettings.qml shows them in
        // the section of these. home: the sections they stand in; to: a value of a field, a switch is turned
        readonly property var shared: {
            var bike = ["Bike Options"], treadmill = ["Treadmill Options"], both = "rower elliptical"
            var echelon = bike.concat("Echelon Bike Options"), proform = bike.concat("Proform/Norditrack Options")
            return [
                { key: "speed_power_based", label: "Speed calculates on Power", home: bike, machines: both },
                // Turned back: while it is on, the next one is disabled
                { key: "gears_restore_value", label: "Restore Gears on Startup", home: bike, machines: both, back: true },
                { key: "restore_specific_gear", label: "Restore Specific Gear Value", home: bike, machines: both },
                { key: "gears_current_value_f", label: "Gear Value:", home: bike, machines: both, to: 4 },
                { key: "rolling_resistance", label: "Rolling Resistance Factor", home: bike, machines: both, to: 0.012 },
                { key: "bike_weight", label: "Bike Weight (kg)", home: bike, machines: both, to: 9 },
                { key: "crrGain", label: "Rolling Res. Gain", home: bike, machines: "elliptical", to: 2 },
                { key: "cwGain", label: "Wind Res. Gain", home: bike, machines: "elliptical", to: 3 },
                { key: "bike_resistance_offset", label: "Zwift Resistance Offset:", home: bike, machines: "elliptical", to: 5 },
                { key: "bike_resistance_gain_f", label: "Zwift Resistance Gain:", home: bike, machines: "elliptical", to: 2 },
                { key: "zwift_erg_filter", label: "Zwift ERG Watt Up Filter:", home: bike, machines: "elliptical", to: 11 },
                { key: "zwift_erg_filter_down", label: "Zwift ERG Watt Down Filter:", home: bike, machines: "elliptical", to: 12 },
                { key: "bike_resistance_start", label: "Resistance at Startup:", home: bike, machines: "elliptical", to: 6 },
                { key: "gears_gain", label: "Gears Gain:", home: bike, machines: both, to: 2 },
                { key: "echelon_resistance_gain", label: "Resistance Gain:", home: echelon, machines: both, to: 2 },
                { key: "echelon_resistance_offset", label: "Resistance Offset:", home: echelon, machines: both, to: 3 },
                { key: "gears_from_bike", label: "Change gears using knob (Experimental)", home: echelon, machines: "rower" },
                { key: "domyos_bike_500_profile_v1", label: "Bike 500 wattage profile",
                  home: bike.concat("Domyos Bike Options"), machines: "elliptical" },
                // The third model of a list
                { key: "proform_studio_NTEX71021", label: "Specific Model:", home: proform, machines: "elliptical", pick: 3 },
                { key: "nordictrack_ifit_adb_remote", label: "ADB Remote", home: proform, machines: "rower" },
                { key: "nordictrackadbbike_resistance", label: "Use Resistance instead of Inc.", home: proform, machines: "elliptical" },
                { key: "sole_treadmill_miles", label: "Miles unit from the device",
                  home: bike.concat("Sole Bike Options"), machines: "elliptical" },
                { key: "virtual_device_force_bike", label: "Treadmill as a Bike", home: treadmill, machines: both },
                { key: "treadmill_force_speed", label: "Treadmill Speed Forcing", home: treadmill, machines: "rower" },
                { key: "treadmill_direct_distance", label: "Direct Distance from Treadmill", home: treadmill,
                  machines: "bike rower elliptical" },
                { key: "domyos_treadmill_distance_display", label: "Distance on Console",
                  home: treadmill.concat("Domyos Treadmill Options"), machines: "bike" },
                { key: "domyos_elliptical_speed_ratio", label: "Speed Ratio:",
                  home: ["Elliptical Options", "Domyos Elliptical Options"], machines: "rower", to: 2.5 },
                { key: "proform_hybrid_trainer_PFEL03815", label: "Proform Hybrid Trainer PFEL03815",
                  home: ["Elliptical Options", "Proform/Nordictrack Elliptical Options"], machines: "bike" }
            ]
        }
        function sharedFor(machine) {
            return shared.filter(function (setting) { return setting.machines.split(" ").indexOf(machine) >= 0 })
        }
        // Values of the user in every group of settings a chip hides, none of them the default
        readonly property var stored: ({
            profile_name: "Test profile",
            domyos_treadmill_distance_display: false, proform_hybrid_trainer_PFEL03815: true,
            domyos_elliptical_speed_ratio: 1.7, treadmill_step_incline: 1.5, bike_resistance_offset: 7,
            tile_speed_enabled: true, tile_speed_order: 5, tile_cadence_enabled: true, tile_cadence_order: 3,
            tile_gears_enabled: true, tile_gears_order: 1, tile_strokes_count_enabled: true, tile_strokes_count_order: 0,
            tile_pace_enabled: false, tile_pace_order: 8, tile_step_count_enabled: true, tile_step_count_order: 2
        })

        function looks() { return [{ tag: "modern", modern: true }, { tag: "classic", modern: false }] }

        function start(data, machine) {
            var values = { ui_modern: data.modern }
            for (var key in stored)
                values[key] = stored[key]
            app.reset(values)
            hostLoader.source = "qrc:/PagesHost.qml"
            host.ui.modern = data.modern
            if (machine)
                app.use(machine, true)
        }
        function cleanup() { hostLoader.source = "" }

        // QZ closed and started again: the store and the last machine are read from the disk
        function restart(modern) {
            wait(700) // Qt.labs.settings writes 500 ms after a change
            hostLoader.source = ""
            app.restart()
            hostLoader.source = "qrc:/PagesHost.qml"
            host.ui.modern = modern
        }

        function settled() {
            tryCompare(host.stack, "busy", false, 10000)
            return host.stack.currentItem
        }
        function openSettings() {
            var page = host.openSettings()
            verify(page, "settings.qml opens")
            return settled()
        }
        function openTiles() {
            var row = find(host.stack.currentItem, function (item) { return item.accordionContent === "settings-tiles.qml" })
            verify(row, "the row of the tiles page")
            host.openPage(row)
            return settled()
        }
        function reopen() {
            host.navigateBack()
            settled()
            compare(host.stack.depth, 1)
            return openSettings()
        }

        function find(item, wanted) {
            var kids = item.children
            for (var i = 0; i < kids.length; i++) {
                if (wanted(kids[i]))
                    return kids[i]
                var found = find(kids[i], wanted)
                if (found)
                    return found
            }
            return null
        }
        function collect(item, wanted, list) {
            var kids = item.children
            for (var i = 0; i < kids.length; i++) {
                if (wanted(kids[i]))
                    list.push(kids[i])
                collect(kids[i], wanted, list)
            }
            return list
        }

        // The middle of the item, or a place from its right edge: a switch of the settings turns by its handle only
        // (IndicatorOnlySwitch.qml)
        function tap(page, item, fromRight) {
            var flick = page.contentItem
            waitForRendering(page, 1000)
            var at = item.mapToItem(flick.contentItem, 0, 0)
            flick.contentY = Math.max(0, Math.min(at.y - 200, flick.contentHeight - flick.height))
            waitForRendering(page, 1000)
            mouseClick(item, fromRight ? item.width - fromRight : item.width / 2, item.height / 2)
        }
        function chips(page) {
            return find(page, function (item) { return item.kinds !== undefined && item.filter !== undefined })
        }
        function tapChip(page, kind) {
            var strip = chips(page)
            var list = collect(strip, function (item) { return item.selected !== undefined }, [])
            compare(list.length, strip.kinds.length)
            var chip = list[strip.kinds.indexOf(kind)]
            strip.show(chip)
            tap(page, chip)
            compare(page.machineFilter.current, kind)
            verify(chip.selected)
        }
        function othersButton(page) {
            var row = find(page, function (item) {
                // not the row of a section (MachineRows.qml)
                return item.filter === page.machineFilter && item.kinds === undefined && item.hiddenCount === undefined
            })
            verify(row, "the row for the other machines")
            return row.children[0]
        }
        function section(page, title) {
            return find(page, function (item) {
                return item.isOpen !== undefined && item.accordionContent !== undefined && item.title === title && !lent(item)
            })
        }
        // Left in the contents SharedSettings.qml makes out of sight
        function lent(item) {
            for (var up = item.parent; up; up = up.parent)
                if (up.made !== undefined)
                    return true
            return false
        }
        function openPath(page, path) {
            var item = page
            for (var i = 0; i < path.length; i++) {
                item = section(item, path[i])
                verify(item, path[i])
                item.isOpen = true
                wait(50)
            }
            return item
        }
        function ownSection(page, machine) {
            for (var title in sections)
                if (sections[title] === machine)
                    return section(page, title)
            return null
        }
        // The section a shared setting is in for the machine on the page, opened: the one of the machine, or the one of the
        // brand in it
        function sharedPlace(page, machine, setting) {
            var place = ownSection(page, machine)
            if (!place.isOpen) {
                place.isOpen = true
                wait(50)
            }
            if (setting.home.length === 1)
                return place
            var title = setting.home[1]
            place = find(place, function (item) {
                return item.lenders !== undefined && (item.standsFor === title ||
                       item.lenders.some(function (lent) { return lent.title === title }))
            })
            verify(place, setting.key + ": a section for " + title)
            if (!place.isOpen) {
                place.isOpen = true
                wait(50)
            }
            return place
        }
        // Every control of a section, with all the sections inside it open
        function allControls(section) {
            section.isOpen = true
            wait(50)
            collect(section, function (item) { return item.lenders !== undefined }, []).forEach(function (item) { item.isOpen = true })
            wait(100)
            return shownControls(section, [])
        }
        // What can be set in a section: switches, fields and lists
        function shownControls(section, list) {
            for (var i = 0; i < section.children.length; i++) {
                var item = section.children[i]
                if (!item.visible)
                    continue
                if (item.applyOnSelect !== undefined) // the OK of a field
                    continue
                if (item.checked !== undefined && item.text !== undefined || item.savedText !== undefined ||
                        item.popup !== undefined && item.activated !== undefined)
                    list.push(item)
                else
                    shownControls(item, list)
            }
            return list
        }
        // The control of a setting in a section: the switch itself, the field of the row, the list under its label
        function controlOf(section, setting) {
            var rows = shownRows(section, setting.label)
            compare(rows.length, 1, setting.label)
            if (setting.to !== undefined)
                return find(rows[0].parent, function (item) { return item.savedText !== undefined })
            if (setting.pick !== undefined)
                return find(section, function (item) { return item.popup !== undefined && item.activated !== undefined && item.visible })
            return rows[0]
        }
        // The value of the setting as its control shows it
        function shownValue(control, setting) {
            return setting.to !== undefined ? control.value : setting.pick !== undefined ? control.currentIndex === setting.pick
                                                                                        : control.checked
        }
        // The descriptions under the setting
        function textsUnder(page, control) {
            var row = control
            while (row.machines === undefined)
                row = row.parent
            var kids = row.parent.children
            var list = []
            var under = false
            for (var i = 0; i < kids.length; i++) {
                if (under && !page.machineFilter.isDescription(kids[i]))
                    break
                if (under && kids[i].visible)
                    list.push(kids[i].text)
                under = under || kids[i] === row
            }
            return list
        }
        // By the control, as the user does
        function change(page, control, setting) {
            if (setting.to !== undefined) {
                control.text = String(setting.to)
                control.accepted()
            } else if (setting.pick !== undefined) {
                control.currentIndex = setting.pick
                control.activated(setting.pick)
            } else {
                tap(page, control, 25)
            }
        }
        function shownRows(page, label) {
            // A control with this text, not the label it is drawn with
            return collect(page, function (item) {
                for (var up = item.parent; up; up = up.parent)
                    if (up.text === label)
                        return false
                return item.text === label && item.visible
            }, [])
        }

        function values(page) {
            var settings = page.machineFilter.settings
            var list = {}
            for (var key in settings) {
                var type = typeof settings[key]
                if (key !== "settings_machine" && (type === "boolean" || type === "number" || type === "string"))
                    list[key] = settings[key]
            }
            return list
        }
        function compareValues(actual, expected, when) {
            compare(Object.keys(actual).length, Object.keys(expected).length, when)
            for (var key in expected)
                compare(actual[key], expected[key], key + ", " + when)
        }

        function search(page, text) {
            var field = find(page, function (item) { return item.placeholderText !== undefined && item.displayText !== undefined })
            verify(field)
            if (!host.ui.modern)
                page.showSettingsSearch()
            field.text = text
            tryCompare(page, "settingsSearchPending", false, 10000)
            verify(page.settingsSearchActive)
            verify(page.filteredSettings.length > 0, text)
        }
        // Clear in the classic look; in the modern one the search bar stays and its field is cleared
        function finishSearch(page) {
            if (!host.ui.modern) {
                page.hideSettingsSearch()
                return
            }
            if (!page.settingsSearchActive)
                host.navigateBack()
            verify(page.settingsSearchActive)
            find(page, function (item) { return item.placeholderText !== undefined && item.displayText !== undefined }).clear()
            verify(!page.settingsSearchActive)
        }
        function openResult(page, key) {
            tryVerify(function () { return page.settingsIndex !== null }, 20000)
            var card = null
            tryVerify(function () {
                card = find(page, function (item) {
                    return item.titleText !== undefined && item.entry !== undefined && item.entry.key === key
                })
                return card !== null
            }, 5000, "the result " + key)
            card.open()
            return settled()
        }

        // ---- what a chip shows

        function test_sections_data() { return looks() }
        function test_sections(data) {
            start(data, "bike")
            var page = openSettings()
            compare(page.machineFilter.current, "bike")
            var kinds = MachineTypes.kinds.concat(["all"])
            for (var k = 0; k < kinds.length; k++) {
                tapChip(page, kinds[k])
                for (var title in sections)
                    compare(section(page, title).visible,
                            kinds[k] === "all" || sections[title].split(" ").indexOf(kinds[k]) >= 0,
                            title + " for " + kinds[k])
                verify(section(page, "General UI Options").visible)
            }
            // The sections of the page itself, not the settings inside them
            var limited = collect(page, function (item) {
                return item.machines !== undefined && item.machines !== "" && item.depth === 1
            }, []).map(function (item) { return item.title })
            compare(limited.sort().join(), Object.keys(sections).sort().join(), "a section missing in this test")
        }

        function test_tiles_data() { return looks() }
        function test_tiles(data) {
            start(data, "bike")
            openSettings()
            var page = openTiles()
            compare(page.machineFilter.current, "bike")
            // The tiles in a section of their own (Required Speed) are made when it opens, and only while it is on the page
            collect(page, function (item) {
                return item.isOpen !== undefined && item.accordionContent !== undefined && item.linkedBoolSetting === undefined &&
                       typeof item.accordionContent !== "string"
            }, []).forEach(function (item) { item.isOpen = true })
            wait(100)
            var cards = []
            var kinds = MachineTypes.kinds.concat(["all"])
            for (var k = 0; k < kinds.length; k++) {
                tapChip(page, kinds[k])
                wait(50)
                cards = collect(page, function (item) { return item.linkedBoolSetting !== undefined && item.card === true }, [])
                verify(cards.length > 50)
                for (var i = 0; i < cards.length; i++) {
                    var machines = MachineTypes.tiles[cards[i].linkedBoolSetting]
                    compare(cards[i].visible, machines === undefined || kinds[k] === "all" ||
                                              machines.split(" ").indexOf(kinds[k]) >= 0,
                            cards[i].linkedBoolSetting + " for " + kinds[k])
                }
            }
            var missing = Object.keys(MachineTypes.tiles).filter(function (key) {
                return !cards.some(function (card) { return card.linkedBoolSetting === key })
            })
            compare(missing.join(" "), "", "tiles of the list that are not on the page")
        }

        function test_other_machines_data() { return looks() }
        function test_other_machines(data) {
            start(data, "bike")
            var page = openSettings()
            for (var pass = 0; pass < 2; pass++) {
                var item = pass === 0 ? section(page, "Treadmill Options")
                                      : find(page, function (it) { return it.linkedBoolSetting === "tile_step_count_enabled" })
                verify(!item.visible)
                tap(page, othersButton(page))
                verify(item.visible)
                verify(item.otherMachine)
                compare(page.machineFilter.current, "bike", "the chip stays")
                tap(page, othersButton(page))
                verify(!item.visible)
                if (pass === 0)
                    page = openTiles()
            }
        }

        // A section of another machine inside a section of any machine has its settings: brought up by the row of the
        // section, and when its accessory is turned off in it
        function test_section_inside_data() { return looks() }
        function test_section_inside(data) {
            start(data, "treadmill")
            var page = openSettings()
            var title = "Shimano Di2 Options"
            var around = openPath(page, ["Accessories"])
            verify(!section(page, title).visible)
            var row = find(around, function (item) { return item.hiddenCount !== undefined })
            verify(row.visible)
            tap(page, row.children[0])
            verify(section(page, title).visible)
            var inside = openPath(page, ["Accessories", title])
            verify(shownControls(inside, []).length > 0, "brought up")

            var store = page.machineFilter.settings
            around.isOpen = false
            store.shimano_di2_controller = true
            inside = openPath(page, ["Accessories", title])
            verify(inside.visible, "on: for any machine")
            store.shimano_di2_controller = false
            verify(inside.visible && shownControls(inside, []).length > 0, "turned off")
        }

        // ---- a chip changes nothing else

        function test_chips_change_nothing_data() { return looks() }
        function test_chips_change_nothing(data) {
            start(data, "bike")
            var page = openSettings()
            var before = values(page)
            for (var key in stored)
                compare(before[key], stored[key], key + " was read")
            // The page settles first: what it writes by itself when it opens is not the work of a chip
            wait(700)
            var storedBefore = app.stored()
            var pages = [page, null]
            for (var p = 0; p < pages.length; p++) {
                var current = pages[p] || openTiles()
                var kinds = MachineTypes.kinds.concat(["all"])
                for (var k = 0; k < kinds.length; k++) {
                    tapChip(current, kinds[k])
                    tap(current, kinds[k] === "all" ? chips(current) : othersButton(current))
                    compareValues(values(current), before, "chip " + kinds[k])
                }
                verify(!host.settings_restart_to_apply, "no question about a restart")
            }
            host.navigateBack()
            settled()
            verify(!page.profileSaveReminderNeeded())
            verify(!page.settingsChangedSinceOpen())
            wait(700)
            var storedAfter = app.stored()
            delete storedBefore.settings_machine
            delete storedAfter.settings_machine
            compareValues(storedAfter, storedBefore, "in the store")

            // The other way round: the reminder does come for a setting
            page.machineFilter.settings.bike_resistance_offset = 9
            verify(page.profileSaveReminderNeeded())
            page.machineFilter.settings.bike_resistance_offset = 7
            host.navigateBack()
            settled()
            verify(!host.reminded)
        }

        // ---- settings used by more machines than their section is for

        function sharedCases() {
            var rows = []
            looks().forEach(function (look) {
                ["bike", "rower", "elliptical"].forEach(function (machine) {
                    rows.push({ tag: look.tag + ", " + machine, modern: look.modern, machine: machine })
                })
            })
            return rows
        }

        // Every one is on the page once, nothing else is with them; each changes its own value alone, the same value is in
        // its own section and after a restart
        function test_shared_data() { return sharedCases() }
        function test_shared(data) {
            var list = sharedFor(data.machine)
            start(data, data.machine)
            var page = openSettings()
            var before = values(page)
            var section = ownSection(page, data.machine)
            var withShared = allControls(section).length
            if (data.machine !== "bike")
                compare(collect(section, function (item) {
                    return item.accordionContent === "custominclinationresistance.qml" && item.visible
                }, []).length, data.machine === "elliptical" ? 1 : 0)
            compareValues(values(page), before, "the section was opened")

            var texts = {}
            list.forEach(function (setting) {
                var control = controlOf(sharedPlace(page, data.machine, setting), setting)
                verify(!testCase.section(page, setting.home[0]).visible, setting.key + " is not in its own section too")
                texts[setting.key] = textsUnder(page, control)
                compare(shownValue(control, setting), before[setting.key], setting.key + " as stored")
                for (var turn = 0; turn < (setting.back ? 2 : 1); turn++) {
                    change(page, control, setting)
                    before[setting.key] = setting.to !== undefined ? setting.to : !before[setting.key]
                    compareValues(values(page), before, "after a change of " + setting.key)
                }
            })

            // With All each section has its own settings alone
            tapChip(page, "all")
            compare(allControls(section).length, withShared - list.length, "the settings of the others are not here too")
            section.isOpen = false
            list.forEach(function (setting) {
                var control = controlOf(openPath(page, setting.home), setting)
                compare(shownValue(control, setting), before[setting.key], setting.key + " in its own section")
                compare(texts[setting.key], textsUnder(page, control), "the descriptions of " + setting.key)
            })
            compareValues(values(page), before, "with All")

            // Changed there, it is so in the shared section
            var first = list[0]
            change(page, controlOf(openPath(page, first.home), first), first)
            if (first.to === undefined)
                before[first.key] = !before[first.key]
            tapChip(page, data.machine)
            compare(shownValue(controlOf(sharedPlace(page, data.machine, first), first), first),
                    before[first.key])
            // And the other way
            change(page, controlOf(sharedPlace(page, data.machine, first), first), first)
            if (first.to === undefined)
                before[first.key] = !before[first.key]
            tap(page, othersButton(page))
            compare(allControls(section).length, withShared - list.length, "nor with the other machines shown")
            section.isOpen = false
            compare(shownValue(controlOf(openPath(page, first.home), first), first), before[first.key])

            app.disconnect()
            restart(data.modern)
            page = openSettings()
            compare(page.machineFilter.current, data.machine)
            compareValues(values(page), before, "after a restart")
        }

        // The chips with the sections open: each time the settings of that machine, once
        function test_shared_other_chip_data() { return looks() }
        function test_shared_other_chip(data) {
            start(data, "rower")
            var page = openSettings()
            for (var title in sections)
                section(page, title).isOpen = true
            var kinds = ["elliptical", "bike", "treadmill", "rower", "all", "elliptical"]
            for (var k = 0; k < kinds.length; k++) {
                tapChip(page, kinds[k])
                wait(50)
                shared.filter(function (setting) { return setting.home.length === 1 }).forEach(function (setting) {
                    var there = kinds[k] === "all" || sections[setting.home[0]] === kinds[k] ||
                                setting.machines.split(" ").indexOf(kinds[k]) >= 0
                    compare(shownRows(page, setting.label).length, there ? 1 : 0, setting.key + " for " + kinds[k])
                })
            }
        }

        // The section of a brand, and the one around it, closed and opened again: the shared settings are there, once, and work
        function test_shared_reopened_data() { return looks() }
        function test_shared_reopened(data) {
            start(data, "elliptical")
            var page = openSettings()
            var model = shared.filter(function (setting) { return setting.pick !== undefined })[0]
            var index = 0
            for (var turn = 0; turn < 4; turn++) {
                var place = sharedPlace(page, "elliptical", model)
                var list = controlOf(place, model)
                compare(list.currentIndex, index, "turn " + turn)
                index = turn + 1
                list.currentIndex = index
                list.activated(index)
                if (turn % 2)
                    ownSection(page, "elliptical").isOpen = false
                else
                    place.isOpen = false
                wait(50)
            }
            verify(page.machineFilter.settings.freemotion_coachbike_b22_7, "the fourth model")
            verify(!page.machineFilter.settings.proform_studio_NTEX71021)
        }

        // The other machines shown and hidden again, with the section of the machine open: its own settings are not made again
        function test_own_settings_stay_data() { return looks() }
        function test_own_settings_stay(data) {
            start(data, "elliptical")
            var page = openSettings()
            var proform = openPath(page, ["Elliptical Options", "Proform/Nordictrack Elliptical Options"])
            var domyos = openPath(page, ["Elliptical Options", "Domyos Elliptical Options"])
            var ratio = shared.filter(function (setting) { return setting.key === "domyos_elliptical_speed_ratio" })[0]
            var field = controlOf(domyos, ratio)
            field.text = "3.3"
            var model = shared.filter(function (setting) { return setting.pick !== undefined })[0]
            for (var turn = 0; turn < 3; turn++) {
                compare(shownRows(proform, model.label).length, 1)
                compare(shownRows(domyos, "Bike 500 wattage profile").length, 1)
                compare(shownRows(page, "Gears Gain:").length, 1)
                tap(page, othersButton(page))
                compare(shownRows(proform, model.label).length, 0)
                compare(shownRows(domyos, "Bike 500 wattage profile").length, 0)
                compare(shownRows(page, "Gears Gain:").length, 0)
                verify(proform.isOpen && domyos.isOpen, "the sections are open as they were")
                compare(controlOf(domyos, ratio), field, "the same field")
                compare(field.text, "3.3", "a number typed and not saved yet")
                tap(page, othersButton(page))
            }
            // The section of a brand closed while the others are away and back
            proform.isOpen = false
            tap(page, othersButton(page))
            tap(page, othersButton(page))
            proform.isOpen = true
            wait(50)
            // What came back works
            var list = controlOf(proform, model)
            list.currentIndex = model.pick
            list.activated(model.pick)
            verify(page.machineFilter.settings.proform_studio_NTEX71021)
        }

        // lendsTo of a section: the machines its settings are marked for, besides its own. Without one of them those
        // settings would be nowhere
        function test_lends_to() {
            start({ modern: true }, "")
            var page = openSettings()
            for (var title in sections) {
                var home = section(page, title)
                home.isOpen = true
                wait(50)
                var kinds = {}
                collect(home, function (item) { return item.machines !== undefined && item.machines !== "" }, [])
                    .forEach(function (item) { item.machines.split(" ").forEach(function (kind) { kinds[kind] = true }) })
                delete kinds[sections[title]]
                compare(home.lendsTo.split(" ").filter(function (kind) { return kind !== "" }).sort().join(" "),
                        Object.keys(kinds).sort().join(" "), title)
                home.isOpen = false
            }
        }

        // Another chip with the other machines shown: the hidden contents are made for the new one only, not for the one of
        // before once more
        function test_made_once_data() { return looks() }
        function test_made_once(data) {
            start(data, "rower")
            var page = openSettings()
            for (var title in sections)
                section(page, title).isOpen = true
            function places(item) {
                return collect(item, function (it) { return it.made !== undefined && it.section && it.section.machineFilter }, [])
            }
            var from = "rower"
            ;["elliptical", "bike", "rower", "treadmill"].forEach(function (kind) {
                tap(page, othersButton(page))
                madeSpy.target = places(ownSection(page, from))[0]
                madeSpy.clear()
                tapChip(page, kind)
                compare(madeSpy.count, 0, "made for " + from + " once more, on the way to " + kind)
                madeSpy.target = null
                wait(50)
                var holding = places(page).filter(function (place) { return place.made.length > 0 })
                compare(holding.length, kind === "treadmill" ? 0 : 1, kind)
                if (holding.length)
                    compare(holding[0].made.length, page.machineFilter.lendersOf(ownSection(page, kind)).length, kind)
                from = kind
            })
        }

        // Two hidden sections with a section of one name (the translations of two languages have it): each setting is looked
        // for in its own one
        function test_same_names_data() { return looks() }
        function test_same_names(data) {
            start(data, "elliptical")
            var page = openSettings()
            page.loadSettingsCatalog()
            page.loadSettingsIndex()
            tryVerify(function () { return page.settingsCatalogLoaded && page.settingsIndex !== null }, 20000)
            var own = openPath(page, ["Elliptical Options", "Proform/Nordictrack Elliptical Options"])
            compare(own.lenders.length, 1)
            own.lenders[0].title = "Proform/Nordictrack Options"
            page.jumpToSetting({ key: "nordictrack_treadmill_model", name: "Specific Model", fromOutside: true })
            compare(page.machineFilter.current, "all")
            var home = page.pendingReveal.target
            while (home && home.title !== "Treadmill Options")
                home = home.parent
            verify(home, "the list of the treadmills")
        }

        // A model of a list is found in the search as the list
        function open(page, setting) {
            if (setting.pick === undefined)
                page.openSetting(setting.key)
            else
                page.jumpToSetting({ key: "nordictrack_bike_model", name: "Specific Model", fromOutside: true })
        }

        // The search opens it in the section of the machine with the chip as it is; with All - in its own
        function test_shared_search_data() { return sharedCases() }
        function test_shared_search(data) {
            start(data, data.machine)
            var page = openSettings()
            var section = ownSection(page, data.machine)
            page.loadSettingsCatalog()
            page.loadSettingsIndex()
            tryVerify(function () { return page.settingsCatalogLoaded && page.settingsIndex !== null }, 20000)
            var lit = null
            sharedFor(data.machine).forEach(function (setting) {
                open(page, setting)
                compare(page.machineFilter.current, data.machine, setting.key)
                verify(section.isOpen)
                lit = page.pendingReveal.target
                verify(lit.visible)
                compare(lit.text, setting.label)
                var up = lit
                while (up && up !== section)
                    up = up.parent
                compare(up, section, setting.key + " in the section of the machine")
            })
            tapChip(page, "all")
            sharedFor(data.machine).forEach(function (setting) {
                open(page, setting)
                lit = page.pendingReveal.target
                compare(lit.text, setting.label)
                var home = lit
                while (home && home.title !== setting.home[0])
                    home = home.parent
                verify(home, setting.key + " in its own section")
            })
            // One that is not for this machine: everything is shown, and the section of the machine is closed as it was
            tapChip(page, data.machine)
            section.isOpen = false
            page.openSetting("treadmill_incline_max")
            compare(page.machineFilter.current, "all")
            verify(!section.isOpen)
        }

        // A setting with a second place on the page is opened there, when the first one is hidden
        function test_second_place_data() { return looks() }
        function test_second_place(data) {
            start(data, "elliptical")
            var page = openSettings()
            page.loadSettingsCatalog()
            page.loadSettingsIndex()
            tryVerify(function () { return page.settingsCatalogLoaded && page.settingsIndex !== null }, 20000)
            var places = { nordictrack_ifit_adb_remote: ["Elliptical Options", "ADB Remote"],
                           inclination_delay_seconds: ["Advanced Settings", "Inclination Delay:"] }
            for (var key in places) {
                page.openSetting(key)
                compare(page.machineFilter.current, "elliptical", key)
                compare(page.pendingReveal.target.text, places[key][1])
                verify(section(page, places[key][0]).isOpen)
            }
        }

        // The page is made again for another language and after a reset: the same sections are open, also when the ones of
        // other machines were on the page
        function test_page_made_again_data() { return looks() }
        function test_page_made_again(data) {
            start(data, "rower")
            for (var others = 0; others < 2; others++) {
                var page = openSettings()
                openPath(page, ["Advanced Settings"])
                ownSection(page, "rower").isOpen = true
                if (others) {
                    tap(page, othersButton(page))
                    openPath(page, ["Bike Options", "Echelon Bike Options"])
                } else {
                    openPath(ownSection(page, "rower"), ["Echelon Options"])
                }
                page.applyAppLanguage("en")
                page = settled()
                compare(page.machineFilter.current, "rower")
                var open = collect(page, function (item) {
                    return page.isPlainSection(item) && item.visible && item.isOpen
                }, []).map(function (item) { return item.title })
                compare(open.join(", "), others ? "Rower Options, Advanced Settings"
                                                : "Rower Options, Echelon Options, Advanced Settings")
                host.navigateBack()
                settled()
            }
        }

        // ---- the settings of other machines inside the sections (MachineRows.qml)

        // Some of them by hand, one or two of a section: a mark that is lost or wrong shows here, not only in the page
        readonly property var rowsOf: ({
            "Rower Level:": "rower",
            "Treadmill Level:": "treadmill",
            "Zwift Treadmill Climb Portal": "treadmill elliptical",
            "Virtual Gearing Profile": "bike",
            "Treadmill Auto-adjust speed by power": "treadmill",
            "Default Pace:": "treadmill rower",
            "Bike Calories from Cycling Model": "bike",
            "Strava Treadmill Tag": "treadmill",
            "Zwift Inclination Offset:": "bike treadmill elliptical"
        })

        function machineRows(item) { return find(item, function (it) { return it.hiddenCount !== undefined && it.marked !== undefined }) }

        // Every section with such settings, with every chip: a setting is on the page only when it is for the machine
        function test_rows_data() { return looks() }
        function test_rows(data) {
            start(data, "bike")
            var page = openSettings()
            var before = values(page)
            // The sections and the ones inside them: made when they open
            for (var level = 0; level < 3; level++) {
                collect(page, function (item) {
                    return item.isOpen === false && item.accordionContent !== undefined && item.linkedBoolSetting === undefined &&
                           typeof item.accordionContent !== "string"
                }, []).forEach(function (item) { item.isOpen = true })
                wait(200)
            }
            var all = collect(page, function (it) { return it.hiddenCount !== undefined && it.marked !== undefined }, [])
            // A section more or less: a new one, or one that lost its MachineRows
            compare(all.length, 17, "the sections with such settings")
            function check(kind) {
                for (var label in rowsOf)
                    compare(shownRows(page, label).length,
                            kind === "all" || rowsOf[label].split(" ").indexOf(kind) >= 0 ? 1 : 0, label + " for " + kind)
            }
            var kinds = MachineTypes.kinds.concat(["all"])
            for (var k = 0; k < kinds.length; k++) {
                page.machineFilter.choose(kinds[k])
                check(kinds[k])
                for (var i = 0; i < all.length; i++) {
                    var rows = all[i]
                    if (!rows.parent.visible)
                        continue
                    for (var m = 0; m < rows.marked.length; m++) {
                        var entry = rows.marked[m]
                        var fits = kinds[k] === "all" || entry.machines === "" || entry.machines.split(" ").indexOf(kinds[k]) >= 0
                        compare(entry.item.visible, fits && entry.item.wanted !== false,
                                (entry.item.text || entry.item.title || entry.item) + " for " + kinds[k])
                    }
                    compare(rows.visible, rows.hiddenCount > 0)
                }
            }
            compareValues(values(page), before, "the settings")
            verify(!page.profileSaveReminderNeeded())
        }

        // One section by hand: the row with the number of the hidden settings brings them up and puts them away
        function test_show_in_a_section_data() { return looks() }
        function test_show_in_a_section(data) {
            start(data, "bike")
            var page = openSettings()
            var before = values(page)
            var content = openPath(page, ["Training Program Options"])
            var rows = machineRows(content)
            var label = "Treadmill Auto-adjust speed by power"
            compare(shownRows(page, label).length, 0)
            verify(rows.visible)
            verify(rows.hiddenCount > 0)
            // The button at the lower edge of the page, as a user meets it at the end of a section
            var flick = page.contentItem
            function top(item) { return item.mapToItem(flick, 0, 0).y }
            flick.contentY += top(rows) + rows.height - flick.height
            wait(50)
            var was = flick.contentY
            tap(page, rows.children[0])
            verify(rows.shown)
            compare(shownRows(page, label).length, 1)
            // Under the button, and the page goes up for them; the button is still on it
            var first = rows.moved[0].item
            tryVerify(function () { return flick.contentY > was && top(first) + first.height < flick.height / 2 }, 2000, "in sight")
            wait(300)
            verify(top(rows) > 0 && top(first) > top(rows), "the button over them")
            rows.moved.forEach(function (entry) {
                verify(!entry.item.visible || top(entry.item) > top(rows), "under the button: " + (entry.item.text || entry.item))
            })
            compare(page.machineFilter.current, "bike", "the chip stays")
            if (data.modern) {
                // The dashed frames say whose the settings are; the other ones have none
                var frames = find(openPath(page, ["Training Program Options"]), function (item) { return item.itemFrames !== undefined })
                tryVerify(function () {
                    return frames.itemFrames.filter(function (frame) { return frame.machines !== "" }).length === rows.hiddenCount
                }, 5000, "a dashed frame for each")
                verify(frames.itemFrames.some(function (frame) { return frame.machines === "" }))
                verify(shownRows(page, "Treadmill").length > 0, "the machine in the frame")
            }
            tap(page, rows.children[0])
            compare(shownRows(page, label).length, 0)
            tryVerify(function () { return top(rows) >= 0 && top(rows) + rows.height <= flick.height }, 2000, "put away: the button is on the page")
            // The button at the end of the page is for the sections and for the settings in them
            tap(page, othersButton(page))
            compare(shownRows(page, label).length, 1)
            verify(!rows.visible, "one button at a time")
            tryVerify(function () { return top(first) < top(shownRows(page, "Resistance max.:")[0]) }, 2000, "in its own place")
            tapChip(page, "treadmill")
            compare(shownRows(page, label).length, 1)
            compareValues(values(page), before, "the settings")
        }

        // A finger on the page while it goes up for the settings: the page is the finger's
        function test_finger_stops_the_scroll_data() { return looks() }
        function test_finger_stops_the_scroll(data) {
            start(data, "bike")
            var page = openSettings()
            var rows = machineRows(openPath(page, ["Training Program Options"]))
            var flick = page.contentItem
            flick.contentY += rows.mapToItem(flick, 0, 0).y + rows.height - flick.height
            wait(50)
            var was = flick.contentY
            rows.children[0].clicked()
            tryVerify(function () { return flick.contentY > was })
            flick.movementStarted()
            var left = flick.contentY
            wait(300)
            fuzzyCompare(flick.contentY, left, 1)
        }

        // The search opens a hidden setting too, and back brings the chip back
        function test_search_in_a_section_data() { return looks() }
        function test_search_in_a_section(data) {
            start(data, "bike")
            var page = openSettings()
            search(page, "treadmill_follow_wattage")
            openResult(page, "treadmill_follow_wattage")
            compare(shownRows(page, "Treadmill Auto-adjust speed by power").length, 1)
            compare(page.machineFilter.current, "all")
            host.navigateBack()
            compare(page.machineFilter.current, "bike")
            compare(page.machineFilter.settings.settings_machine, "")
        }

        // Its neighbour has the same name with a bracket, and comes after it once the section was shown
        function test_search_after_show_data() { return looks() }
        function test_search_after_show(data) {
            start(data, "treadmill")
            var page = openSettings()
            var button = machineRows(openPath(page, ["General UI Options"])).children[0]
            tap(page, button)
            tap(page, button)
            search(page, "android_live_update_chip_metric")
            openResult(page, "android_live_update_chip_metric")
            compare(page.machineFilter.current, "all", "the one for a bike, not the one of the treadmill")
        }

        // The same for a setting in a section of another machine inside a section of any machine
        function test_search_in_a_section_inside_data() { return looks() }
        function test_search_in_a_section_inside(data) {
            start(data, "treadmill")
            var page = openSettings()
            search(page, "shimano_di2_swap")
            openResult(page, "shimano_di2_swap")
            compare(shownRows(page, "Swap Ch1 / Ch2").length, 1)
            verify(section(page, "Shimano Di2 Options").isOpen)
            verify(!ownSection(page, "treadmill").isOpen, "nothing of it is lent")
            compare(page.machineFilter.current, "all")
            host.navigateBack()
            compare(page.machineFilter.current, "treadmill")
        }

        // Of another machine and off the page for a reason of its own: a message, the chip stays
        function test_search_with_a_condition_data() { return looks() }
        function test_search_with_a_condition(data) {
            start(data, "treadmill")
            var page = openSettings()
            verify(!page.machineFilter.settings.force_resistance_instead_inclination)
            search(page, "resistance_compatibility")
            var before = host.toasts.shown.length
            openResult(page, "resistance_compatibility")
            compare(host.toasts.shown.length, before + 1)
            compare(page.machineFilter.current, "treadmill")
            verify(page.settingsSearchActive, "the results again")
        }

        // ---- the search

        function test_search_back_data() { return looks() }
        function test_search_back(data) {
            start(data, "bike")
            var page = openSettings()
            tapChip(page, "rower")
            var filter = page.machineFilter
            var saved = filter.settings.settings_machine

            // Two results one after another, back after each
            var keys = [["Distance on Console", "domyos_treadmill_distance_display"], ["PFEL03815", "proform_hybrid_trainer_PFEL03815"]]
            for (var i = 0; i < keys.length; i++) {
                search(page, keys[i][0])
                openResult(page, keys[i][1])
                verify(!page.settingsSearchActive)
                compare(filter.current, "all")
                compare(filter.settings.settings_machine, saved)
                host.navigateBack()
                verify(page.settingsSearchActive, "back brings the results")
                compare(filter.current, "rower", "with the chip of before")
            }

            // Another search without back, then a setting of the chosen machine: nothing of the one before is left
            openResult(page, "proform_hybrid_trainer_PFEL03815")
            compare(filter.current, "all")
            search(page, "FTMS Rower")
            compare(filter.current, "rower")
            openResult(page, "ftms_rower")
            compare(filter.current, "rower")

            finishSearch(page)
            compare(filter.current, "rower")
            compare(filter.settings.settings_machine, saved)
        }

        function test_search_closed_data() { return looks() }
        function test_search_closed(data) {
            start(data, "bike")
            var page = openSettings()
            search(page, "FTMS Rower")
            openResult(page, "ftms_rower")
            compare(page.machineFilter.current, "all")
            finishSearch(page)
            compare(page.machineFilter.current, "bike")
            compare(page.machineFilter.settings.settings_machine, "")
        }

        // A page opened from the section of the result: back from it the section is still there
        function test_page_over_result_data() { return looks() }
        function test_page_over_result(data) {
            start(data, "bike")
            var page = openSettings()
            search(page, "treadmill_incline_max")
            openResult(page, "treadmill_incline_max")
            wait(400) // revealTimer
            var treadmill = section(page, "Treadmill Options")
            verify(treadmill.visible)
            var row = find(treadmill, function (item) {
                return item.accordionContent === "settings-treadmill-inclination-override.qml"
            })
            host.openPage(row)
            verify(settled() !== page)
            host.navigateBack()
            compare(settled(), page)
            verify(treadmill.visible)
            verify(page.contentItem.contentY > 0)
            compare(page.machineFilter.settings.settings_machine, "")
            // The next visit starts with the chip of before
            compare(reopen().machineFilter.current, "bike")
        }

        function test_opened_from_outside_data() { return looks() }
        function test_opened_from_outside(data) {
            start(data, "bike")
            var page = openSettings()
            var filter = page.machineFilter
            page.openSetting("ftms_rower")
            tryCompare(filter, "current", "all", 20000)
            // The next one is of this machine
            page.openSetting("bike_resistance_offset")
            tryCompare(filter, "current", "bike")
            page.openSetting("ftms_rower")
            compare(filter.current, "all")
            compare(filter.settings.settings_machine, "")
            // Back leaves the page, there is no search to return to
            page = reopen()
            compare(page.machineFilter.current, "bike")
        }

        function test_tile_result_data() { return looks() }
        function test_tile_result(data) {
            start(data, "bike")
            var page = openSettings()
            search(page, "tile_step_count_enabled")
            var tiles = openResult(page, "tile_step_count_enabled")
            verify(tiles !== page, "the tiles page")
            compare(tiles.machineFilter.current, "all")
            verify(find(tiles, function (it) { return it.linkedBoolSetting === "tile_step_count_enabled" }).visible)
            host.navigateBack()
            compare(settled(), page)
            verify(page.settingsSearchActive, "back brings the results")
            compare(page.machineFilter.current, "bike")
            finishSearch(page)
            compare(openTiles().machineFilter.current, "bike", "the tiles page opened by itself")
            compare(page.machineFilter.settings.settings_machine, "")
        }

        // ---- the machine, reopening, a restart

        function test_machines_data() { return looks() }
        function test_machines(data) {
            start(data, "")
            var page = openSettings()
            compare(page.machineFilter.current, "all", "no machine yet")

            // Bike, treadmill and the bike again in one session
            var used = ["bike", "treadmill", "bike"]
            for (var i = 0; i < used.length; i++) {
                app.use(used[i], true)
                page = reopen()
                compare(page.machineFilter.current, used[i])
                app.disconnect()
                page = reopen()
                compare(page.machineFilter.current, used[i], "disconnected")
            }
            // Found, but not connected
            app.use("rower", false)
            app.disconnect()
            restart(data.modern)
            page = openSettings()
            compare(page.machineFilter.current, "bike", "after a restart")
        }

        function test_choice_is_kept_data() { return looks() }
        function test_choice_is_kept(data) {
            start(data, "bike")
            var page = openSettings()
            tapChip(page, "elliptical")
            compare(openTiles().machineFilter.current, "elliptical", "the tiles page has the same chip")
            host.navigateBack()
            settled()
            page = reopen()
            compare(page.machineFilter.current, "elliptical")
            app.disconnect()
            restart(data.modern)
            page = openSettings()
            compare(page.machineFilter.current, "elliptical")
            compareValues(pick(values(page)), stored, "after a restart")

            // Another machine brings its own chip
            app.use("treadmill", true)
            page = reopen()
            compare(page.machineFilter.current, "treadmill")
            // The chip of the own machine: nothing is kept
            app.use("bike", true)
            page = reopen()
            tapChip(page, "bike")
            compare(page.machineFilter.settings.settings_machine, "")
        }
        function pick(all) {
            var list = {}
            for (var key in stored)
                list[key] = all[key]
            return list
        }
    }
}
