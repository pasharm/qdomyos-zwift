import QtQuick 2.12
import QtQml 2.15
import "HeartZones.js" as HeartZones

// The heart rate zones of the settings page: the numbers they are made of and the preset they are. A preset counted from the
// resting heart rate or from the threshold follows these numbers wherever they are changed on the page; limits typed by hand
// and the presets in per cent stay as they are. Only the change of a number writes, never the opening of the page
Item {
    id: zones

    property var store
    readonly property real maximum: {
        var value = store.heart_max_override_enable ? store.heart_max_override_value : 220 - store.age
        // as homeform::heartRateMax
        return value === 0 ? 190 : value
    }
    readonly property var limits: [store.heart_rate_zone1, store.heart_rate_zone2, store.heart_rate_zone3, store.heart_rate_zone4]
    // The preset of the limits, "" for limits of one's own
    property string preset: ""
    // The preset picked while a number it needs is missing or wrong: it is taken as soon as the number is there
    property string wanted: ""
    // The classic look shows no presets: its zones change only by hand
    property bool follows: true
    // The settings are read and nothing here is being written
    property bool ready: false

    function limitsOf(name) {
        return HeartZones.limits(name, maximum, store.heart_rate_resting, store.heart_rate_threshold)
    }
    function write(list) {
        ready = false
        for (var i = 0; i < 4; i++) {
            store["heart_rate_zone" + (i + 1)] = list[i]
            // at once as well: a reset in the list of the changed settings makes the page again, and the new page
            // reads the store before the properties of this one are saved
            store.setValue("heart_rate_zone" + (i + 1), list[i])
        }
        ready = true
    }
    // False when a number of the preset is missing or wrong
    function choose(name) {
        var list = limitsOf(name)
        wanted = list === null ? name : ""
        if (list === null)
            return false
        write(list)
        preset = name
        return true
    }
    function recognize() {
        preset = HeartZones.presetOf(limits, maximum, store.heart_rate_resting, store.heart_rate_threshold)
    }
    function numbersChanged() {
        if (!ready)
            return
        if (!follows)
            wanted = ""
        else if (wanted !== "" && choose(wanted))
            return
        else if ((preset === "reserve" || preset === "threshold") && limitsOf(preset) !== null) {
            // the preset in use goes on; the wanted one still waits for its number
            write(limitsOf(preset))
            return
        }
        recognize()
    }
    // One's own maximum, or 220 - age again
    function setMaximum(value) {
        // in one step: the switch alone would count the zones from the value saved before
        ready = false
        store.heart_max_override_value = value
        store.heart_max_override_enable = true
        ready = true
        numbersChanged()
    }

    Component.onCompleted: {
        recognize()
        ready = true
    }
    onFollowsChanged: wanted = ""
    onMaximumChanged: numbersChanged()
    Connections {
        target: zones.store
        function onHeart_rate_restingChanged() { zones.numbersChanged() }
        function onHeart_rate_thresholdChanged() { zones.numbersChanged() }
    }
    onLimitsChanged: if (ready) recognize()
}
