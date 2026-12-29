.pragma library

// The heart rate zones: the four limits QZ keeps, in per cent of the maximum heart rate (heart_rate_zone1 to 4), as presets
// and as beats per minute. No QML here: tst/qml/tst_heartzones.qml runs it alone

// "even": the steps of Garmin and Polar. "reserve": the same steps from the resting heart rate up to the maximum (Karvonen).
// "threshold": Joe Friel's zones for cycling, his 5a to 5c are the zone 5. "qz": the defaults of QZ
var PRESETS = ["even", "reserve", "threshold", "qz"]

// The limits of a preset in per cent of the maximum, null when a number it needs is missing or makes no sense
function limits(preset, maximum, resting, threshold) {
    if (!(maximum > 0))
        return null
    if (preset === "even")
        return [60, 70, 80, 90]
    if (preset === "qz")
        return [70, 80, 90, 100]
    if (preset === "reserve") {
        if (!(resting > 0) || resting >= maximum)
            return null
        return [60, 70, 80, 90].map(function (step) { return 100 * (resting + step * (maximum - resting) / 100) / maximum })
    }
    if (preset === "threshold") {
        // a threshold over the maximum: one of the two is wrong
        if (!(threshold > 0) || threshold > maximum)
            return null
        return [81, 90, 94, 100].map(function (step) { return step * threshold / maximum })
    }
    return null
}

// The preset these limits are, "" for none
function presetOf(zones, maximum, resting, threshold) {
    for (var i = 0; i < PRESETS.length; i++) {
        var list = limits(PRESETS[i], maximum, resting, threshold)
        if (list !== null && list.every(function (limit, n) { return Math.abs(limit - zones[n]) < 0.01 }))
            return PRESETS[i]
    }
    return ""
}

// A zone ends before the first whole beat that is at or over its limit (homeform: per cent of the maximum < limit)
function firstBeat(limit, maximum) {
    return Math.ceil(limit * maximum / 100 - 0.000001)
}

// The first and the last beat of the zone 1 to 5; the first of the zone 1 is 0, the last of the zone 5 is -1 (none).
// last < first: no beat falls into it
function beats(zones, maximum, zone) {
    return { first: zone === 1 ? 0 : firstBeat(zones[zone - 2], maximum),
             last: zone === 5 ? -1 : firstBeat(zones[zone - 1], maximum) - 1 }
}

function ascending(zones) {
    return zones.every(function (limit, i) { return i === 0 || limit > zones[i - 1] })
}

// The places of the numbers under a bar: two closer than `least` are moved apart, none leaves 0 to `end`
function apart(places, least, end) {
    var at = places.slice()
    for (var i = 1; i < at.length; i++)
        at[i] = Math.max(at[i], at[i - 1] + least)
    for (var j = at.length - 1; j >= 0; j--)
        at[j] = Math.min(at[j], end - (at.length - 1 - j) * least)
    return at
}
