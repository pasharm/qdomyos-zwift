import QtQuick 2.12

// The training program on the Next Rows tile, over its card: the steps as blocks as long as they take and as high as
// their targets, the place in them, the time to the next step and what comes then (homeform::workoutProfile). The
// larger the tile, the more of it. Without steps to show the texts of the tile, as without a chart. The icon and the name are those of the tile (Home.qml). Drawn by Canvas, as ChartTile
Item {
    id: tileItem

    property QtObject tile: null
    property real zoom: 1
    // The edit mode has a round button in the top right corner of the card and two in the lower ones
    property bool badges: false
    // A card of the tiles to add: in the secondary colour, as the values of the other cards
    property bool sample: false
    // The tile takes two cells across, two cells down (the modern look)
    property bool wide: false
    property bool tall: false

    readonly property bool modern: window.ui.modern
    readonly property real units: height / zoom
    // What Home.qml asks a chart for: the room the name leaves on its right, the circles of - and + (this tile has none)
    readonly property real nameRoom: corner.visible ? corner.contentWidth + 8 * zoom : 0
    readonly property real circle: 32
    readonly property real circleY: 59

    property var profile: ({})
    readonly property bool loaded: profile.steps !== undefined
    readonly property var now: loaded ? profile.now : ({ zone: "", target: "", end: "" })
    readonly property var next: loaded ? profile.next : []
    readonly property string timeLeft: loaded ? profile.left : tile ? tile.value : ""
    function load() { profile = tile ? rootItem.workoutProfile() : ({}) }
    onTileChanged: load()
    onVisibleChanged: if (visible) load()
    Connections {
        target: rootItem
        function onWorkoutProfileChanged() { if (tileItem.visible) tileItem.load() }
    }

    function full(step) { return step.zone !== "" ? step.zone + " \u00b7 " + step.target : step.target }
    // the zone alone where there is no room for more
    function brief(step) { return step.zone !== "" ? step.zone : step.target }
    function withEnd(text, step) { return text !== "" ? text + " \u00b7 " + step.end : step.end }

    readonly property color main: !modern ? "white" : sample ? window.ui.textMuted : window.ui.textMain
    readonly property color second: modern ? window.ui.textMuted : "white"

    readonly property string nowLine: full(now) !== "" ? qsTr("Now: %1").arg(full(now)) : ""
    readonly property string nextLine: !loaded ? "" : next.length === 0 ? qsTr("Last step")
                                               : qsTr("Next: %1").arg(withEnd(wide || tall ? full(next[0]) : brief(next[0]), next[0]))

    // For a screen reader: the target, the time to its end and what comes then
    readonly property string spoken: !loaded ? "" : [nowLine, timeLeft, nextLine].filter(function(s) { return s !== "" }).join(", ")

    // One line of text by its baseline, in units of a tile of 100 %; smaller when it is wider than its room
    component Line: Text {
        property real base: 0
        property real size: 13
        property real room: 100
        y: base * tileItem.zoom - baselineOffset
        width: Math.max(1, room * tileItem.zoom)
        color: tileItem.main
        font.pixelSize: Math.max(1, size * tileItem.zoom)
        fontSizeMode: Text.HorizontalFit
        verticalAlignment: Text.AlignVCenter
        minimumPixelSize: 8
        elide: Text.ElideRight
        Accessible.ignored: true
    }

    readonly property real cardWidth: width / zoom
    // What the buttons of the edit mode take in the lower corners and in the top right one: they stop shrinking at 75 %
    readonly property real side: badges ? 38 * Math.min(1, Math.max(zoom, 0.75)) / zoom : 0
    readonly property real cornerSide: badges ? 40 / zoom : 12
    // [y, height] of the blocks
    readonly property var chartPlace: !modern ? [54, 23] : wide && tall ? [104, 97] : tall ? [109, 61] : wide ? [42, 53] : [89, 25]

    // 2x1: the time to the next step, 2x2: the place in the program
    Line {
        id: corner
        visible: tileItem.wide && tileItem.loaded
        room: tileItem.tall ? 170 : 110
        x: parent.width - width - tileItem.cornerSide * tileItem.zoom
        base: tileItem.tall ? 24 : 28
        size: tileItem.tall ? 13 : 27
        text: !tileItem.loaded ? "" : !tileItem.tall ? tileItem.timeLeft
              : tileItem.profile.step + " / " + tileItem.profile.steps.length
                + (tileItem.profile.leftTotal !== "" ? " \u00b7 " + qsTr("%1 left").arg(tileItem.profile.leftTotal) : "")
        color: tileItem.tall ? tileItem.second : tileItem.main
        font.bold: !tileItem.tall
        horizontalAlignment: Text.AlignRight
    }

    // The large text: the time to the next step, on a small tile after the zone of now
    Line {
        readonly property bool big: tileItem.wide && tileItem.tall && tileItem.loaded
        visible: !tileItem.wide || tileItem.tall || !tileItem.loaded
        room: big ? tileItem.cardWidth * 0.42 : tileItem.cardWidth - 20
        x: (big ? 14 : 10) * tileItem.zoom
        base: !tileItem.modern ? 32 : big ? 80 : tileItem.tall ? 70 : 62
        size: !tileItem.modern ? 34 : big ? 57 : tileItem.tall ? 44 : 33
        text: !tileItem.tall && tileItem.now.zone !== "" ? tileItem.now.zone + " " + tileItem.timeLeft : tileItem.timeLeft
        font.bold: true
        horizontalAlignment: big ? Text.AlignLeft : Text.AlignHCenter
    }

    // 2x2: the zone and the target of now
    Line {
        id: targetText
        visible: tileItem.wide && tileItem.tall && tileItem.loaded
        room: tileItem.cardWidth * (tileItem.now.zone !== "" ? 0.34 : 0.5)
        x: parent.width - width - 14 * tileItem.zoom
        base: 77
        size: 36
        text: tileItem.now.target
        font.bold: true
        horizontalAlignment: Text.AlignRight
    }
    Rectangle {
        visible: targetText.visible && tileItem.now.zone !== ""
        x: targetText.x + targetText.width - targetText.contentWidth - width - 8 * tileItem.zoom
        y: 49 * tileItem.zoom
        width: zoneText.implicitWidth + 20 * tileItem.zoom
        height: 32 * tileItem.zoom
        radius: height / 2
        // the colour of the zone as a tint: the text stays readable on each of them
        color: canvas.zoneNow === "" || canvas.zoneNow === "white" ? window.ui.surfaceHighest
               : Qt.tint(window.ui.surface, window.ui.alpha(Qt.tint(canvas.zoneNow, "transparent"), 0.3))
        Accessible.ignored: true
        Text {
            id: zoneText
            anchors.centerIn: parent
            text: tileItem.now.zone
            color: tileItem.main
            font.pixelSize: Math.max(1, 23 * tileItem.zoom)
            font.bold: true
            Accessible.ignored: true
        }
    }

    // 1x1: what comes next. Without zones the target of now is here too, it has no room beside the time
    Line {
        visible: !tileItem.wide && !tileItem.tall && tileItem.loaded
        room: tileItem.cardWidth - 16
        x: 8 * tileItem.zoom
        base: tileItem.modern ? 80 : 47
        size: 12.5
        text: tileItem.now.zone !== "" || tileItem.now.target === "" ? tileItem.nextLine
              : tileItem.next.length === 0 ? tileItem.now.target
              : tileItem.now.target + " \u2192 " + (tileItem.brief(tileItem.next[0]) || tileItem.next[0].end)
        color: tileItem.second
        horizontalAlignment: Text.AlignHCenter
    }

    Line {
        visible: !tileItem.loaded
        room: tileItem.cardWidth - 16
        x: 8 * tileItem.zoom
        base: !tileItem.modern ? 47 : tileItem.tall ? 100 : 90
        size: tileItem.tall ? 16 : 13
        text: tileItem.tile ? tileItem.tile.secondLine : ""
        color: tileItem.second
        horizontalAlignment: Text.AlignHCenter
    }

    // 2x1: now and next under the blocks
    Line {
        visible: tileItem.wide && !tileItem.tall && tileItem.loaded
        room: tileItem.cardWidth * 0.46 - Math.max(12, tileItem.side)
        x: Math.max(12, tileItem.side) * tileItem.zoom
        base: 112
        size: 13
        text: tileItem.nowLine
        font.weight: Font.DemiBold
    }
    Line {
        visible: tileItem.wide && !tileItem.tall && tileItem.loaded
        room: tileItem.cardWidth * 0.52 - Math.max(12, tileItem.side)
        x: parent.width - width - Math.max(12, tileItem.side) * tileItem.zoom
        base: 112
        size: 13
        text: tileItem.nextLine
        color: tileItem.second
        horizontalAlignment: Text.AlignRight
    }

    // 1x2: the target of now, and the next steps as a list
    Line {
        visible: tileItem.tall && !tileItem.wide && tileItem.loaded
        room: tileItem.cardWidth - 16
        x: 8 * tileItem.zoom
        base: 93
        size: 13
        text: tileItem.nowLine
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
    }
    Repeater {
        // the last two would be under the buttons of the edit mode
        model: !tileItem.tall || tileItem.wide ? 0 : tileItem.badges ? 1 : 3
        Item {
            id: listed
            readonly property var step: tileItem.next[index]
            visible: step !== undefined
            readonly property real base: 195 + index * 21
            readonly property bool first: index === 0
            Line {
                room: tileItem.cardWidth - 24 - 52
                x: 12 * tileItem.zoom
                base: listed.base
                text: listed.step ? tileItem.full(listed.step) : ""
                color: listed.first ? tileItem.main : tileItem.second
                font.weight: listed.first ? Font.DemiBold : Font.Normal
            }
            Line {
                room: 48
                x: tileItem.width - width - 12 * tileItem.zoom
                base: listed.base
                text: listed.step ? listed.step.end : ""
                color: listed.first ? tileItem.main : tileItem.second
                font.weight: listed.first ? Font.DemiBold : Font.Normal
                horizontalAlignment: Text.AlignRight
            }
        }
    }

    // 2x2: what comes next in two lines; the last step in both tall tiles
    Line {
        visible: tileItem.tall && tileItem.loaded && (tileItem.wide || tileItem.next.length === 0)
        readonly property real start: Math.max(12, tileItem.wide ? tileItem.side : 0)
        room: tileItem.cardWidth - 12 - start
        x: (tileItem.wide ? start : 12) * tileItem.zoom
        base: tileItem.wide ? 221 : 195
        size: tileItem.wide ? 14.5 : 13
        text: tileItem.nextLine
        font.weight: Font.DemiBold
        horizontalAlignment: tileItem.wide ? Text.AlignLeft : Text.AlignHCenter
    }
    Line {
        readonly property real start: Math.max(12, tileItem.side)
        visible: tileItem.tall && tileItem.wide && tileItem.next.length > 1
        room: tileItem.cardWidth - 2 * start
        x: start * tileItem.zoom
        base: 240
        size: 12.5
        text: {
            var list = []
            for (var i = 1; i < tileItem.next.length; i++)
                list.push(tileItem.withEnd(tileItem.full(tileItem.next[i]), tileItem.next[i]))
            //: Next Rows tile: the steps of the workout after the next one, "then Z2 · 140 W · 3:00, Z5 · 265 W · 4:00"
            return qsTr("then %1").arg(list.join(", "))
        }
        color: tileItem.second
    }

    Canvas {
        id: canvas
        readonly property real sides: tileItem.tall ? 12 : Math.max(tileItem.wide ? 12 : 10, tileItem.side)
        // the cursor has its dot above the blocks
        readonly property real over: 6 * tileItem.zoom
        x: sides * tileItem.zoom
        y: tileItem.chartPlace[0] * tileItem.zoom - over
        width: Math.max(0, parent.width - 2 * x)
        height: tileItem.chartPlace[1] * tileItem.zoom + over
        visible: tileItem.loaded

        readonly property color accent: tileItem.modern ? window.ui.accent : "aqua"
        readonly property color low: tileItem.modern ? window.ui.textMuted : "white"
        // the colour of the zone of now, empty without zones
        readonly property string zoneNow: tileItem.loaded ? currentZone() : ""
        onAccentChanged: requestPaint()
        onLowChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Connections {
            target: tileItem
            function onProfileChanged() {
                canvas.requestPaint()
            }
        }

        function zonesOfMetric() {
            var metric = tileItem.profile.metric
            return metric === "" ? [] : rootItem.chartZones(metric === "heart_zone" ? "heart" : metric)
        }
        // The colour of the zone a target is in, empty: the metric has no zones
        function zoneColor(zones, value) {
            if (zones.length === 0)
                return ""
            var z = 0
            if (tileItem.profile.metric === "heart_zone") {
                z = Math.max(0, Math.min(zones.length - 1, Math.round(value) - 1))
            } else {
                while (z + 1 < zones.length && value >= zones[z + 1].from)
                    z++
            }
            return zones[z].color
        }
        function currentZone() {
            var steps = tileItem.profile.steps, current = tileItem.profile.step - 1, step = steps[current]
            if (!step || step.from === undefined)
                return ""
            var start = 0
            for (var i = 0; i < current; i++)
                start += steps[i].seconds
            // of a ramp: that of now
            var part = (tileItem.profile.position - start) / Math.max(1, step.seconds)
            return zoneColor(zonesOfMetric(), step.from + (step.to - step.from) * part)
        }
        // The blocks: {x, w, from and to (heights), color}. A ramp has one for each zone it goes through
        function blocks(w, h) {
            var steps = tileItem.profile.steps, total = Math.max(1, tileItem.profile.total), zones = zonesOfMetric()
            var lowest = 0, highest = 0, i, list = [], at = 0
            for (i = 0; i < steps.length; i++) {
                if (steps[i].from !== undefined) {
                    lowest = Math.min(lowest, steps[i].from, steps[i].to)
                    highest = Math.max(highest, steps[i].from, steps[i].to)
                }
            }
            var scale = h / Math.max(0.001, (highest - lowest) * 1.12)
            for (i = 0; i < steps.length; i++) {
                var step = steps[i]
                if (step.from !== undefined) {
                    var parts = step.from === step.to ? 1 : Math.max(1, Math.min(60, step.seconds))
                    for (var p = 0; p < parts; p++) {
                        var a = step.from + (step.to - step.from) * p / parts
                        var b = step.from + (step.to - step.from) * (p + 1) / parts
                        var color = zoneColor(zones, (a + b) / 2), last = list[list.length - 1]
                        if (p > 0 && last.color === color) {
                            last.w += w * step.seconds / parts / total
                            last.to = Math.max(1, (b - lowest) * scale)
                            continue
                        }
                        // a target of 0 is a target too: a thin block
                        list.push({ x: w * (at + step.seconds * p / parts) / total, w: w * step.seconds / parts / total,
                                    from: Math.max(1, (a - lowest) * scale), to: Math.max(1, (b - lowest) * scale), color: color })
                    }
                }
                at += step.seconds
            }
            return list
        }

        // No functions inside it: a crash of Qt 5.15.0 on arm64 phones (QTBUG-111935, see ChartTile)
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (!tileItem.loaded || width <= 0 || height <= over)
                return
            var list = blocks(width, height - over)
            var cursor = width * tileItem.profile.position / Math.max(1, tileItem.profile.total)
            for (var i = 0; i < list.length; i++) {
                var block = list[i], end = block.x + block.w
                var plain = block.color === "", grey = block.color === "white"
                ctx.fillStyle = plain ? accent : grey ? low : block.color
                // what is done is paler: the block the cursor is in has two parts
                for (var part = 0; part < 2; part++) {
                    var x0 = part === 0 ? block.x : Math.max(block.x, cursor)
                    var x1 = part === 0 ? Math.min(end, cursor) : end
                    if (x1 <= x0)
                        continue
                    ctx.globalAlpha = (plain ? 0.3 : 0.6) * (part === 0 ? 0.4 : 1)
                    ctx.beginPath()
                    ctx.moveTo(x0, height)
                    ctx.lineTo(x0, height - block.from - (block.to - block.from) * (x0 - block.x) / block.w)
                    ctx.lineTo(x1, height - block.from - (block.to - block.from) * (x1 - block.x) / block.w)
                    ctx.lineTo(x1, height)
                    ctx.closePath()
                    ctx.fill()
                }
                // a thin edge on top, dark enough for a light card
                ctx.globalAlpha = 1
                ctx.strokeStyle = plain ? accent : grey ? low : tileItem.modern ? window.ui.zoneInk(block.color) : block.color
                ctx.lineWidth = 1.8 * tileItem.zoom
                ctx.beginPath()
                ctx.moveTo(block.x, height - block.from)
                ctx.lineTo(end, height - block.to)
                ctx.stroke()
            }
            var dot = 2.6 * tileItem.zoom, cx = Math.max(dot, Math.min(width - dot, cursor))
            ctx.fillStyle = accent
            ctx.fillRect(cx - tileItem.zoom, dot, 2 * tileItem.zoom, height - dot)
            ctx.beginPath()
            ctx.arc(cx, dot, dot, 0, 2 * Math.PI)
            ctx.fill()
        }
        Accessible.ignored: true
    }
}
