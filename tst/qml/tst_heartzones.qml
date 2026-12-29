import QtQuick 2.14
import QtTest 1.14
import "../../src/HeartZones.js" as HeartZones

// HeartZones.js: the presets of the heart rate zones and their beats per minute.
// Run: qmltestrunner -input tst/qml   (QT_QPA_PLATFORM=offscreen)
TestCase {
    id: testCase
    name: "HeartZones"

    function rounded(list) {
        return list.map(function (value) { return Math.round(value * 100) / 100 })
    }

    function test_limits_data() {
        return [
            { tag: "even", preset: "even", maximum: 185, resting: 60, threshold: 0, list: [60, 70, 80, 90] },
            { tag: "qz", preset: "qz", maximum: 185, resting: 60, threshold: 0, list: [70, 80, 90, 100] },
            // 60 + 60 % of 140 = 144 of 200
            { tag: "reserve", preset: "reserve", maximum: 200, resting: 60, threshold: 0, list: [72, 79, 86, 93] },
            { tag: "threshold", preset: "threshold", maximum: 200, resting: 60, threshold: 180, list: [72.9, 81, 84.6, 90] }
        ]
    }
    function test_limits(data) {
        compare(rounded(HeartZones.limits(data.preset, data.maximum, data.resting, data.threshold)), data.list)
    }

    function test_missingNumbers() {
        compare(HeartZones.limits("reserve", 185, 0, 0), null)
        compare(HeartZones.limits("reserve", 100, 100, 0), null)
        compare(HeartZones.limits("threshold", 185, 60, 0), null)
        compare(HeartZones.limits("threshold", 185, 60, 186), null)
        compare(HeartZones.limits("even", 0, 60, 0), null)
        compare(HeartZones.limits("even", NaN, 60, 0), null)
        compare(HeartZones.limits("another", 185, 60, 0), null)
    }

    function test_presetOf() {
        for (var i = 0; i < HeartZones.PRESETS.length; i++) {
            var name = HeartZones.PRESETS[i]
            compare(HeartZones.presetOf(HeartZones.limits(name, 187, 53, 169), 187, 53, 169), name)
        }
        compare(HeartZones.presetOf([60, 70, 80, 91], 187, 53, 169), "")
        // the threshold is not known: its preset is not looked for
        compare(HeartZones.presetOf([60, 70, 80, 90], 187, 53, 0), "even")
    }

    // as homeform: the zone is the first whose limit is over 100 * beats / maximum
    function test_beatsAsTheTile_data() {
        return [
            { tag: "defaults", zones: [70, 80, 90, 100], maximum: 185 },
            { tag: "even 190", zones: [60, 70, 80, 90], maximum: 190 },
            { tag: "reserve", zones: HeartZones.limits("reserve", 183, 47, 0), maximum: 183 },
            { tag: "threshold", zones: HeartZones.limits("threshold", 183, 47, 165), maximum: 183 },
            { tag: "one beat", zones: [60, 60.2, 60.4, 100], maximum: 185 }
        ]
    }
    function test_beatsAsTheTile(data) {
        for (var beat = 30; beat <= 230; beat++) {
            var zone = 1
            while (zone < 5 && !(100 * beat / data.maximum < data.zones[zone - 1]))
                zone++
            var range = HeartZones.beats(data.zones, data.maximum, zone)
            verify(beat >= range.first)
            verify(range.last === -1 || beat <= range.last)
        }
    }

    function test_ascending() {
        verify(HeartZones.ascending([60, 70, 80, 90]))
        verify(!HeartZones.ascending([60, 70, 70, 90]))
        verify(!HeartZones.ascending([60, 90, 80, 95]))
    }

    function test_apart() {
        compare(HeartZones.apart([10, 50, 90], 20, 100), [10, 50, 90])
        compare(HeartZones.apart([10, 12, 14], 20, 100), [10, 30, 50])
        compare(HeartZones.apart([90, 95, 99], 20, 100), [60, 80, 100])
    }
}
