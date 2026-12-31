import QtQuick 2.12

// The Elevation tile in the modern look, over its card: the profile of the loaded GPX route, the part done and the place on it
// (homeform::route, routePlace), the height there and the climb still ahead. The icon and the name are those of the tile
// (Home.qml)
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
    readonly property real nameRoom: wide && !tall && loaded ? cardWidth * (badges ? 0.28 : 0.6) * zoom : 0
    readonly property real circle: 32
    readonly property real circleY: 59

    property var route: ({})
    property var now: ({})
    // km and metres of each point one after another
    readonly property bool loaded: route.profile !== undefined && route.profile.length >= 4
    function load() {
        route = sample ? { line: [0, 0, 0], profile: [0, 40, 1, 60, 2.2, 50, 4, 180, 5, 160, 6, 210, 8, 90, 9.3, 40], low: 40, high: 210 }
                       : rootItem.route()
        loadPlace()
    }
    function loadPlace() { now = sample ? { km: 3.3, altitude: 129, height: "129 m" } : rootItem.routePlace() }
    Component.onCompleted: load()
    onVisibleChanged: if (visible) load()
    Connections {
        target: rootItem
        function onRouteChanged() { if (tileItem.visible) tileItem.load() }
        function onRoutePlaceChanged() { if (tileItem.visible) tileItem.loadPlace() }
    }
    onRouteChanged: canvas.requestPaint()
    // the edit mode has another room for the profile
    onPlaceChanged: canvas.requestPaint()
    onNowChanged: canvas.requestPaint()

    readonly property color main: sample ? window.ui.textMuted : window.ui.textMain
    readonly property string high: loaded ? now.height || "" : ""
    readonly property string climb: loaded ? now.climb || "" : ""
    readonly property string climbLeft: loaded ? now.climbLeft || "" : ""
    readonly property string empty: route.line === undefined
                                    //: Tile without a loaded GPX route
                                    ? qsTr("No route")
                                    //: Elevation tile: the loaded GPX file has no heights
                                    : qsTr("No elevation data")
    // For a screen reader. The arrow is not read
    readonly property string spoken: !loaded ? empty : high + (now.climbSpoken ? ", " + now.climbSpoken : "")

    readonly property real cardWidth: width / zoom
    readonly property real cardHeight: height / zoom
    // What the buttons of the edit mode take in the corners: they stop shrinking at 75 %
    readonly property real corner: badges ? 38 * Math.min(1, Math.max(zoom, 0.75)) / zoom : 0
    // The room of the profile in units of a tile of 100 %: [x, y, width, height]
    readonly property var place: {
        if (tall)
            return wide ? [16, 52, cardWidth - 32, cardHeight - 106] : [12, 44, cardWidth - 24, cardHeight - 128]
        var side = Math.max(wide ? 14 : 12, corner)
        return wide ? [side, 44, cardWidth - 2 * side, cardHeight - 56] : [side, 66, cardWidth - 2 * side, cardHeight - 76]
    }
    readonly property real stroke: wide && tall ? 3 : 2.4
    readonly property real dot: wide && tall ? 7 : 5.5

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
        readonly property color card: window.ui.surface
        function over(alpha) { return Qt.tint(card, Qt.rgba(done.r, done.g, done.b, alpha)) }
        readonly property color ahead: over(0.4)
        readonly property color aheadFill: over(0.18)
        readonly property color doneFill: over(0.5)
        onDoneChanged: requestPaint()
        onCardChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        // The axis is 60 m at least: a flat route is a line and not mountains. 5 stay free under the lowest point, for the dot
        // over the highest one too
        function pixelX(km, total) { return (tileItem.place[0] + tileItem.place[2] * km / total) * tileItem.zoom }
        function pixelY(metres) {
            var low = tileItem.route.low, high = tileItem.route.high, range = Math.max(60, (high - low) * 1.06)
            var bottom = low - Math.max(0, 60 - (high - low)) / 2
            return (tileItem.place[1] + (tileItem.place[3] - 5) * (1 - (metres - bottom) / range)) * tileItem.zoom
        }
        // The profile from one distance to another, both with their heights: a line, or closed down to the bottom
        function trace(ctx, list, total, from, fromHeight, to, toHeight, closed) {
            var bottom = (tileItem.place[1] + tileItem.place[3]) * tileItem.zoom
            ctx.beginPath()
            if (closed) {
                ctx.moveTo(pixelX(from, total), bottom)
                ctx.lineTo(pixelX(from, total), pixelY(fromHeight))
            } else {
                ctx.moveTo(pixelX(from, total), pixelY(fromHeight))
            }
            for (var i = 0; i < list.length; i += 2) {
                if (list[i] > from && list[i] < to)
                    ctx.lineTo(pixelX(list[i], total), pixelY(list[i + 1]))
            }
            ctx.lineTo(pixelX(to, total), pixelY(toHeight))
            if (closed) {
                ctx.lineTo(pixelX(to, total), bottom)
                ctx.closePath()
            }
        }
        function disc(ctx, x, y, r, color) {
            ctx.beginPath()
            ctx.arc(x, y, r, 0, 2 * Math.PI)
            ctx.fillStyle = color
            ctx.fill()
        }
        // No functions inside: a crash of Qt 5.15.0 on arm64 phones (QTBUG-111935, see ChartTile)
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var list = tileItem.route.profile
            if (!list || list.length < 4)
                return
            var last = list.length - 2, total = list[last], unit = tileItem.zoom
            if (total <= 0 || tileItem.place[2] <= 0 || tileItem.place[3] <= 5)
                return
            var km = Math.max(0, Math.min(total, tileItem.now.km || 0))
            var here = tileItem.now.altitude === undefined ? list[1] : tileItem.now.altitude
            ctx.lineWidth = tileItem.stroke * unit
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            if (km < total) {
                trace(ctx, list, total, km, here, total, list[last + 1], true)
                ctx.fillStyle = aheadFill
                ctx.fill()
            }
            if (km > 0) {
                trace(ctx, list, total, 0, list[1], km, here, true)
                ctx.fillStyle = doneFill
                ctx.fill()
            }
            if (km < total) {
                trace(ctx, list, total, km, here, total, list[last + 1], false)
                ctx.strokeStyle = ahead
                ctx.stroke()
            }
            if (km > 0) {
                trace(ctx, list, total, 0, list[1], km, here, false)
                ctx.strokeStyle = done
                ctx.stroke()
            }
            disc(ctx, pixelX(km, total), pixelY(here), (tileItem.dot + 2) * unit, card)
            disc(ctx, pixelX(km, total), pixelY(here), tileItem.dot * unit, done)
        }
    }

    // 1x1: over the profile
    Line {
        visible: tileItem.loaded && !tileItem.tall && !tileItem.wide
        room: (tileItem.cardWidth - 26) * 0.56
        x: 14 * tileItem.zoom
        base: 54
        size: 24
        text: tileItem.high
        font.bold: true
    }
    Line {
        visible: tileItem.loaded && !tileItem.tall && !tileItem.wide && !tileItem.badges
        room: (tileItem.cardWidth - 26) * 0.42
        x: parent.width - width - 12 * tileItem.zoom
        base: 53
        size: 13
        text: tileItem.climb
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignRight
    }

    // 2x1: in the line of the name
    Line {
        id: wideHigh
        visible: tileItem.loaded && !tileItem.tall && tileItem.wide
        room: tileItem.cardWidth * 0.28
        x: parent.width - width - Math.max(14, tileItem.badges ? 40 / tileItem.zoom : 0) * tileItem.zoom
        base: 28
        size: 24
        text: tileItem.high
        font.bold: true
        horizontalAlignment: Text.AlignRight
    }
    Line {
        visible: tileItem.loaded && !tileItem.tall && tileItem.wide && !tileItem.badges
        room: tileItem.cardWidth * 0.3
        x: wideHigh.x + wideHigh.width - wideHigh.contentWidth - width - 12 * tileItem.zoom
        base: 27
        size: 14
        text: tileItem.climbLeft
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignRight
    }

    // 1x2: under the profile
    Line {
        visible: tileItem.loaded && tileItem.tall && !tileItem.wide
        room: tileItem.cardWidth - 24
        x: 12 * tileItem.zoom
        base: tileItem.cardHeight - 42
        size: 30
        text: tileItem.high
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
    }
    Line {
        visible: tileItem.loaded && tileItem.tall && !tileItem.wide
        room: tileItem.cardWidth - 2 * Math.max(12, tileItem.corner)
        x: Math.max(12, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 15
        text: tileItem.climbLeft
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignHCenter
    }

    // 2x2: in the lower corners
    Line {
        visible: tileItem.loaded && tileItem.tall && tileItem.wide
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.corner)
        x: Math.max(16, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 24
        text: tileItem.high
        font.bold: true
    }
    Line {
        visible: tileItem.loaded && tileItem.tall && tileItem.wide
        room: tileItem.cardWidth / 2 - 6 - Math.max(16, tileItem.corner)
        x: parent.width - width - Math.max(16, tileItem.corner) * tileItem.zoom
        base: tileItem.cardHeight - 20
        size: 17
        text: tileItem.climbLeft
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignRight
    }

    Line {
        visible: !tileItem.loaded
        room: tileItem.cardWidth - 24
        x: 12 * tileItem.zoom
        base: tileItem.cardHeight / 2 + 14
        size: 15
        text: tileItem.empty
        color: window.ui.textMuted
        horizontalAlignment: Text.AlignHCenter
    }
}
