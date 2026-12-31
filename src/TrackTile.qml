import QtQuick 2.12

// The Track Lap tile in the modern look, over its card: a running track with the place on it, the number and the time of the
// lap (homeform::trackLap). The larger the tile, the more of it. The icon and the name are those of the tile (Home.qml)
Item {
    id: tileItem

    property QtObject tile: null
    property real zoom: 1
    // The edit mode has a round button in the top right corner of the card and two in the lower ones
    property bool badges: false
    // A card of the tiles to add: in the secondary colour, as the values of the other cards
    property bool sample: false
    // The tile takes two cells across, two cells down
    property bool wide: false
    property bool tall: false

    // What Home.qml asks a chart for: the room the name leaves on its right, the circles of - and + (this tile has none)
    readonly property real nameRoom: 0
    readonly property real circle: 32
    readonly property real circleY: 59

    property var lap: ({})
    readonly property bool loaded: lap.number !== undefined
    function load() { lap = rootItem.trackLap() }
    Component.onCompleted: load()
    onVisibleChanged: if (visible) load()
    Connections {
        target: rootItem
        function onTrackLapChanged() { if (tileItem.visible) tileItem.load() }
    }
    onLapChanged: track.requestPaint()

    readonly property color main: sample ? window.ui.textMuted : window.ui.textMain
    readonly property string distance: loaded ? lap.distance : ""
    //: Track Lap tile: the number of the lap of the running track
    readonly property string numberText: loaded ? qsTr("Lap %1").arg(lap.number) : ""
    //: Track Lap tile: the time since the start of this lap, "1:29 this lap"
    readonly property string timeText: loaded ? qsTr("%1 this lap").arg(lap.time) : ""
    //: Track Lap tile: the time of the lap before this one, "2:17 last lap"
    readonly property string lastText: loaded && lap.last !== "" ? qsTr("%1 last lap").arg(lap.last) : ""
    // For a screen reader
    readonly property string spoken: [distance, numberText, timeText, lastText].filter(function(s) { return s !== "" }).join(", ")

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
    readonly property real cardHeight: height / zoom
    // What the buttons of the edit mode take in the lower corners: they stop shrinking at 75 %
    readonly property real side: badges ? 38 * Math.min(1, Math.max(zoom, 0.75)) / zoom : 0

    // The track in units: [x, y, width, height] of its outer edge
    readonly property real edge: Math.max(14, side)
    readonly property var place: wide && tall ? [22, 44, cardWidth - 44, 142]
                                 : tall ? [16, 44, cardWidth - 32, 84]
                                 : wide ? [edge + 4, 42, cardWidth * 0.5 - edge - 4, cardHeight - 54]
                                 : [edge, 40, cardWidth - 2 * edge, cardHeight - 50]
    readonly property real lane: wide && tall ? 15 : tall ? 11 : 10
    readonly property real middle: place[1] + place[3] / 2
    readonly property real inside: place[2] - 2 * lane - 16

    Canvas {
        id: track
        x: tileItem.place[0] * tileItem.zoom
        y: tileItem.place[1] * tileItem.zoom
        width: Math.max(0, tileItem.place[2] * tileItem.zoom)
        height: Math.max(0, tileItem.place[3] * tileItem.zoom)
        readonly property color done: tileItem.sample ? window.ui.textMuted : window.ui.accent
        readonly property color rest: window.ui.surfaceHighest
        readonly property color line: tileItem.main
        onDoneChanged: requestPaint()
        onRestChanged: requestPaint()
        onLineChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        // The way from the start line in the middle of the lower straight, to the right and around, `way` long
        function trace(ctx, w, h, lane, way) {
            var r = (h - lane) / 2, left = lane / 2 + r, right = w - left, straight = Math.max(0, right - left)
            var low = h - lane / 2, high = lane / 2, x = w / 2, y = h / 2
            ctx.beginPath()
            ctx.moveTo(x, low)
            var part = Math.min(way, straight / 2)
            ctx.lineTo(x + part, low)
            way -= part
            if (way <= 0) return
            part = Math.min(way, Math.PI * r)
            ctx.arc(right, y, r, Math.PI / 2, Math.PI / 2 - part / r, true)
            way -= part
            if (way <= 0) return
            part = Math.min(way, straight)
            ctx.lineTo(right - part, high)
            way -= part
            if (way <= 0) return
            part = Math.min(way, Math.PI * r)
            ctx.arc(left, y, r, -Math.PI / 2, -Math.PI / 2 - part / r, true)
            way -= part
            if (way <= 0) return
            ctx.lineTo(left + Math.min(way, straight / 2), low)
        }
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height, lane = tileItem.lane * tileItem.zoom
            if (w <= h || h <= 2 * lane)
                return
            var around = 2 * (w - h) + Math.PI * (h - lane)
            ctx.lineWidth = lane
            ctx.lineCap = "butt"
            ctx.strokeStyle = rest
            trace(ctx, w, h, lane, around)
            ctx.stroke()
            var part = tileItem.loaded ? tileItem.lap.part : 0
            if (part > 0) {
                ctx.strokeStyle = done
                trace(ctx, w, h, lane, around * part)
                ctx.stroke()
            }
            // the start line
            ctx.fillStyle = line
            ctx.fillRect(w / 2 - 1.5 * tileItem.zoom, h - lane, 3 * tileItem.zoom, lane)
        }
    }

    // In the middle of the track: the metres of this lap, and its number where there is no other place for it
    Line {
        readonly property bool two: !tileItem.wide && !tileItem.tall || tileItem.wide && tileItem.tall
        room: tileItem.inside
        x: (tileItem.place[0] + tileItem.place[2] / 2) * tileItem.zoom - width / 2
        base: tileItem.middle + (two ? 0.05 : 0.36) * size
        size: tileItem.wide && tileItem.tall ? 40 : tileItem.tall ? 24 : tileItem.wide ? 22 : 20
        text: tileItem.distance
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
    }
    Line {
        visible: tileItem.wide === tileItem.tall
        room: tileItem.inside
        x: (tileItem.place[0] + tileItem.place[2] / 2) * tileItem.zoom - width / 2
        base: tileItem.middle + (tileItem.tall ? 29 : 16)
        size: tileItem.tall ? 22 : 12.5
        text: tileItem.numberText
        color: tileItem.tall ? tileItem.main : window.ui.textMuted
        horizontalAlignment: Text.AlignHCenter
    }

    // 2x1: on the right of the track. 1x2: under it
    Line {
        visible: tileItem.wide !== tileItem.tall
        room: tileItem.wide ? tileItem.cardWidth * 0.5 - 30 - tileItem.side / 2 : tileItem.cardWidth - 24
        x: (tileItem.wide ? tileItem.cardWidth * 0.5 + 16 : 12) * tileItem.zoom
        base: tileItem.wide ? 66 : 164
        size: 30
        text: tileItem.numberText
        font.bold: true
        horizontalAlignment: tileItem.wide ? Text.AlignLeft : Text.AlignHCenter
    }
    Line {
        visible: tileItem.wide !== tileItem.tall
        room: tileItem.wide ? tileItem.cardWidth * 0.5 - 30 - tileItem.side / 2 : tileItem.cardWidth - 24
        x: (tileItem.wide ? tileItem.cardWidth * 0.5 + 16 : 12) * tileItem.zoom
        base: tileItem.wide ? 88 : 188
        size: 13.5
        text: tileItem.timeText
        horizontalAlignment: tileItem.wide ? Text.AlignLeft : Text.AlignHCenter
    }
    Line {
        visible: tileItem.wide !== tileItem.tall
        // on the small wide tile the button of the edit mode is in its corner
        room: tileItem.wide ? tileItem.cardWidth * 0.5 - 30 - tileItem.side : tileItem.cardWidth - 24
        x: (tileItem.wide ? tileItem.cardWidth * 0.5 + 16 : 12) * tileItem.zoom
        base: tileItem.wide ? 107 : 208
        size: 13.5
        text: tileItem.lastText
        color: window.ui.textMuted
        horizontalAlignment: tileItem.wide ? Text.AlignLeft : Text.AlignHCenter
    }

    // 2x2: the two times under the track
    Line {
        visible: tileItem.wide && tileItem.tall
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.side)
        x: Math.max(16, tileItem.side) * tileItem.zoom
        base: 222
        size: 17
        text: tileItem.timeText
        font.weight: Font.DemiBold
    }
    Line {
        visible: tileItem.wide && tileItem.tall
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.side)
        x: parent.width - width - Math.max(16, tileItem.side) * tileItem.zoom
        base: 222
        size: 17
        text: tileItem.lastText
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignRight
    }
}
