import QtQuick 2.12

// The Route tile in the modern look, over its card: the line of the loaded GPX route without a map, the part done and the place
// on it (homeform::route, routePlace). North is up; a tap turns a long route so that it is larger. The icon and the name are
// those of the tile (Home.qml)
Item {
    id: tileItem

    property QtObject tile: null
    property real zoom: 1
    // The edit mode has a round button in the top right corner of the card and two in the lower ones
    property bool badges: false
    // A card of the tiles to add: a route of its own, in the secondary colour, as the values of the other cards
    property bool sample: false
    // The tile takes two cells across, two cells down
    property bool wide: false
    property bool tall: false

    // What Home.qml asks a chart for: the room the name leaves on its right, the circles of - and + (this tile has none)
    readonly property real nameRoom: loaded && low && !badges ? Math.max(0, cardWidth - place[0] - 14) * zoom : 0
    readonly property real circle: 32
    readonly property real circleY: 59

    // [x, y, km] of each point one after another, in km to the east and to the north of the start
    readonly property var sampleLine: [0, 0, 0, 0.1, 1.3, 1.3, -0.4, 1.4, 1.8, -1.2, 1.1, 2.7, -2.0, 1.2, 3.5, -1.7, -0.3, 5.0,
                                       -1.5, -1.9, 6.6, -1.1, -2.0, 7.0, -0.5, -0.9, 8.3, 0, 0, 9.3]
    property var route: ({})
    property var now: ({})
    readonly property bool loaded: route.line !== undefined && route.line.length >= 6
    // the button of Home.qml: not without a route, nor for one that would not be larger
    readonly property bool canTurn: loaded && !sample && largest !== null && largest.angle !== 0
    function load() {
        route = sample ? { line: sampleLine } : rootItem.route()
        loadPlace()
    }
    function loadPlace() { now = sample ? { x: -1.2, y: 1.1, km: 2.7, distance: "2.7 km" } : rootItem.routePlace() }
    Component.onCompleted: load()
    onVisibleChanged: if (visible) load()
    Connections {
        target: rootItem
        function onRouteChanged() { if (tileItem.visible) tileItem.load() }
        function onRoutePlaceChanged() { if (tileItem.visible) tileItem.loadPlace() }
    }
    onNowChanged: canvas.requestPaint()

    readonly property color main: sample ? window.ui.textMuted : window.ui.textMain
    readonly property string distance: loaded ? now.distance || "" : ""
    readonly property string total: loaded ? now.total || "" : ""
    readonly property string remaining: loaded ? now.left || "" : ""
    //: Tile without a loaded GPX route
    readonly property string noRoute: qsTr("No route")
    // For a screen reader
    readonly property string spoken: loaded ? [distance, total].filter(function(s) { return s !== "" }).join(" ") : noRoute

    readonly property real cardWidth: width / zoom
    readonly property real cardHeight: height / zoom
    // One row high: the line is on the right, over the whole height, the texts on the left
    readonly property bool low: !tall
    // What the buttons of the edit mode take in the corners: they stop shrinking at 75 %
    readonly property real corner: badges ? 38 * Math.min(1, Math.max(zoom, 0.75)) / zoom : 0
    // The room of the line in units of a tile of 100 %: [x, y, width, height]
    readonly property var place: {
        if (tall)
            return wide ? [18, 50, cardWidth - 36, cardHeight - 100] : [16, 42, cardWidth - 32, cardHeight - 120]
        // in the edit mode beside the buttons, or between them where there is no such room
        if (wide)
            return [cardWidth * 0.4, 12, cardWidth * 0.6 - 10 - corner, cardHeight - 18]
        var y = Math.max(12, corner), under = Math.max(6, corner)
        return [92, y, cardWidth - 98, cardHeight - y - under]
    }
    readonly property real stroke: wide && tall ? 5 : 4
    readonly property real dot: wide && tall ? 7 : 6

    // The scale of a line turned by `angle` degrees in a room of w x h pixels, and the middle of the turned line
    function fitted(line, angle, w, h) {
        var c = Math.cos(angle * Math.PI / 180), s = Math.sin(angle * Math.PI / 180)
        var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (var i = 0; i < line.length; i += 3) {
            var x = line[i] * c - line[i + 1] * s, y = line[i] * s + line[i + 1] * c
            x0 = Math.min(x0, x)
            x1 = Math.max(x1, x)
            y0 = Math.min(y0, y)
            y1 = Math.max(y1, y)
        }
        // 1 m: a file of one place
        return { angle: angle, c: c, s: s, x: (x0 + x1) / 2, y: (y0 + y1) / 2,
                 scale: Math.max(0, Math.min(w / Math.max(0.001, x1 - x0), h / Math.max(0.001, y1 - y0))) }
    }
    // The room of the line in pixels
    readonly property real roomWidth: (place[2] - 2 * (dot + 2)) * zoom
    readonly property real roomHeight: (place[3] - 2 * (dot + 2)) * zoom
    readonly property var upright: loaded ? fitted(route.line, 0, roomWidth, roomHeight) : null
    // Turned: the angle that makes the line the largest, the smallest one of equal angles, and none for less than 15 %.
    // Apart from the place of the workout: it changes every second, the angle does not
    readonly property var largest: {
        if (!loaded || sample || upright === null)
            return upright
        var best = upright, least = best.scale * 1.15
        for (var i = 1; i <= 60; i++) {
            var other = fitted(route.line, (i % 2 ? 1 : -1) * Math.ceil(i / 2) * 3, roomWidth, roomHeight)
            if (other.scale > least) {
                best = other
                least = other.scale * 1.001
            }
        }
        return best
    }
    readonly property bool turned: now.turned === true
    readonly property var view: turned ? largest : upright
    onViewChanged: canvas.requestPaint()
    readonly property real angle: view ? view.angle : 0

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

    Canvas {
        id: canvas
        anchors.fill: parent
        visible: tileItem.loaded
        readonly property color done: tileItem.sample ? window.ui.textMuted : window.ui.accent
        readonly property color ahead: Qt.tint(window.ui.surface, Qt.rgba(done.r, done.g, done.b, 0.4))
        readonly property color card: window.ui.surface
        readonly property color line: tileItem.main
        onDoneChanged: requestPaint()
        onAheadChanged: requestPaint()
        onLineChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        function pixelX(view, x, y) {
            return (tileItem.place[0] + tileItem.place[2] / 2) * tileItem.zoom + (x * view.c - y * view.s - view.x) * view.scale
        }
        function pixelY(view, x, y) {
            return (tileItem.place[1] + tileItem.place[3] / 2) * tileItem.zoom - (x * view.s + y * view.c - view.y) * view.scale
        }
        // The points of the line up to `km`, all of them without it
        function trace(ctx, view, line, km) {
            ctx.beginPath()
            ctx.moveTo(pixelX(view, line[0], line[1]), pixelY(view, line[0], line[1]))
            for (var i = 3; i < line.length && (km === undefined || line[i + 2] < km); i += 3)
                ctx.lineTo(pixelX(view, line[i], line[i + 1]), pixelY(view, line[i], line[i + 1]))
        }
        function disc(ctx, x, y, r, color) {
            ctx.beginPath()
            ctx.arc(x, y, r, 0, 2 * Math.PI)
            ctx.fillStyle = color
            ctx.fill()
        }
        // The direction of the line at its start, as the angle on the tile: to the first point 4 or more away
        function startAngle(view, line) {
            var x = pixelX(view, line[0], line[1]), y = pixelY(view, line[0], line[1]), dx = 0, dy = 0
            for (var i = 3; i < line.length; i += 3) {
                dx = pixelX(view, line[i], line[i + 1]) - x
                dy = pixelY(view, line[i], line[i + 1]) - y
                if (Math.sqrt(dx * dx + dy * dy) > 4 * tileItem.zoom)
                    break
            }
            return Math.atan2(dy, dx)
        }
        // A circuit: one bar over the line. Another route: a ring at the start, a flag at the finish
        function ends(ctx, view, line, unit) {
            var last = line.length - 3
            var x0 = pixelX(view, line[0], line[1]), y0 = pixelY(view, line[0], line[1])
            var x1 = pixelX(view, line[last], line[last + 1]), y1 = pixelY(view, line[last], line[last + 1])
            var big = tileItem.wide && tileItem.tall
            if (Math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)) < 8 * unit) {
                var half = (big ? 10 : 8) * unit, thick = (big ? 3.9 : 3.4) * unit
                ctx.save()
                ctx.translate(x1, y1)
                ctx.rotate(startAngle(view, line))
                ctx.fillStyle = card
                ctx.fillRect(-thick / 2 - 1.5 * unit, -half - 1.5 * unit, thick + 3 * unit, 2 * half + 3 * unit)
                ctx.fillStyle = canvas.line
                ctx.fillRect(-thick / 2, -half, thick, 2 * half)
                ctx.restore()
                return
            }
            disc(ctx, x0, y0, 4.6 * unit, canvas.line)
            disc(ctx, x0, y0, 2.6 * unit, card)
            var size = (big ? 1.15 : 1) * unit
            ctx.beginPath()
            ctx.moveTo(x1, y1)
            ctx.lineTo(x1, y1 - 14 * size)
            ctx.lineTo(x1 + 9 * size, y1 - 10.5 * size)
            ctx.lineTo(x1, y1 - 7 * size)
            ctx.lineJoin = "round"
            ctx.lineWidth = 3.4 * size
            ctx.strokeStyle = card
            ctx.stroke()
            ctx.fillStyle = canvas.line
            ctx.fill()
            ctx.lineWidth = 1.6 * size
            ctx.strokeStyle = canvas.line
            ctx.stroke()
        }
        // No functions inside: a crash of Qt 5.15.0 on arm64 phones (QTBUG-111935, see ChartTile)
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var view = tileItem.view, line = tileItem.route.line, unit = tileItem.zoom
            if (!view || !line || view.scale <= 0)
                return
            ctx.lineWidth = tileItem.stroke * unit
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.strokeStyle = ahead
            trace(ctx, view, line)
            ctx.stroke()
            var km = tileItem.now.km || 0, x = tileItem.now.x || 0, y = tileItem.now.y || 0
            if (km > 0) {
                ctx.strokeStyle = done
                trace(ctx, view, line, km)
                ctx.lineTo(pixelX(view, x, y), pixelY(view, x, y))
                ctx.stroke()
            }
            ends(ctx, view, line, unit)
            disc(ctx, pixelX(view, x, y), pixelY(view, x, y), (tileItem.dot + 2) * unit, card)
            disc(ctx, pixelX(view, x, y), pixelY(view, x, y), tileItem.dot * unit, done)
        }
    }

    // Where north is, on a turned route only
    Item {
        id: north
        visible: tileItem.loaded && tileItem.angle !== 0 && !tileItem.badges
        readonly property real half: (tileItem.tall ? (tileItem.wide ? 12 : 10) : tileItem.wide ? 9 : 8) * tileItem.zoom
        x: (tileItem.tall ? tileItem.cardWidth - (tileItem.wide ? 24 : 20) : tileItem.wide ? tileItem.cardWidth * 0.4 - 6 : 82) * tileItem.zoom - half
        y: (tileItem.tall ? (tileItem.wide ? 26 : 24) : tileItem.wide ? 19 : 104) * tileItem.zoom - half
        width: 2 * half
        height: width
        Canvas {
            id: needle
            anchors.fill: parent
            rotation: -tileItem.angle
            readonly property color dark: window.ui.textMain
            readonly property color light: window.ui.textMuted
            onDarkChanged: requestPaint()
            onLightChanged: requestPaint()
            onWidthChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            function side(ctx, r, x, color) {
                ctx.beginPath()
                ctx.moveTo(r, 0)
                ctx.lineTo(r + x, 1.8 * r)
                ctx.lineTo(r, 1.4 * r)
                ctx.closePath()
                ctx.fillStyle = color
                ctx.fill()
            }
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                side(ctx, width / 2, 0.6 * width / 2, light)
                side(ctx, width / 2, -0.6 * width / 2, dark)
            }
        }
        Text {
            visible: tileItem.wide || tileItem.tall
            anchors.right: parent.left
            anchors.rightMargin: 2 * tileItem.zoom
            anchors.verticalCenter: parent.verticalCenter
            //: The north on a compass, as short as possible
            text: qsTr("N")
            color: window.ui.textMuted
            font.pixelSize: Math.max(8, 11 * tileItem.zoom)
            font.weight: Font.Medium
            Accessible.ignored: true
        }
    }

    // One row high: the km done and of how many
    Line {
        visible: tileItem.loaded && tileItem.low
        room: tileItem.place[0] - 20
        x: 14 * tileItem.zoom
        base: tileItem.wide ? 74 : 70
        size: tileItem.wide ? 32 : 22
        text: tileItem.distance
        font.bold: true
    }
    Line {
        // the button of the edit mode is there
        visible: tileItem.loaded && tileItem.low && !tileItem.badges
        room: tileItem.place[0] - 20
        x: 14 * tileItem.zoom
        base: tileItem.wide ? 97 : 90
        size: tileItem.wide ? 15 : 13
        text: tileItem.total
        color: window.ui.textMuted
    }

    // 1x2: under the line
    Line {
        visible: tileItem.loaded && tileItem.tall && !tileItem.wide
        room: tileItem.cardWidth - 24
        x: 12 * tileItem.zoom
        base: tileItem.cardHeight - 42
        size: 30
        text: tileItem.distance
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
    }
    Line {
        visible: tileItem.loaded && tileItem.tall && !tileItem.wide
        room: tileItem.cardWidth - 2 * Math.max(12, tileItem.corner)
        x: Math.max(12, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 15
        text: tileItem.total
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignHCenter
    }

    // 2x2: the km done and the km left in the lower corners
    Line {
        visible: tileItem.loaded && tileItem.tall && tileItem.wide
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.corner)
        x: Math.max(16, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 24
        text: tileItem.distance
        font.bold: true
    }
    Line {
        visible: tileItem.loaded && tileItem.tall && tileItem.wide
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.corner)
        x: parent.width - width - Math.max(16, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 17
        text: tileItem.remaining
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignRight
    }

    Line {
        visible: !tileItem.loaded
        room: tileItem.cardWidth - 24
        x: 12 * tileItem.zoom
        base: tileItem.cardHeight / 2 + 14
        size: 15
        text: tileItem.noRoute
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignHCenter
    }
}
