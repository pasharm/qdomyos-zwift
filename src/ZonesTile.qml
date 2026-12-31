import QtQuick 2.12

// The Heart Zones tile in the modern look, over its card: the time in each heart rate zone (homeform::heartZoneTimes). One
// bar of all the zones on a tile one cell high, a row for each zone on a tile two cells high. The icon and the name are
// those of the tile (Home.qml)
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
    readonly property real nameRoom: corner.visible ? corner.contentWidth + 8 * zoom : 0
    readonly property real circle: 32
    readonly property real circleY: 59

    property var times: ({})
    readonly property bool loaded: times.zones !== undefined
    readonly property int now: loaded ? times.now : 0
    function load() { times = rootItem.heartZoneTimes() }
    Component.onCompleted: load()
    onVisibleChanged: if (visible) load()
    Connections {
        target: rootItem
        function onHeartZoneTimesChanged() { if (tileItem.visible) tileItem.load() }
    }

    readonly property color main: sample ? window.ui.textMuted : window.ui.textMain
    // The zones that have a time, as the parts of the bar: [their sum, the largest percent]
    readonly property var sums: {
        var total = 0, most = 0
        for (var i = 0; loaded && i < times.zones.length; i++) {
            total += times.zones[i].seconds
            most = Math.max(most, times.zones[i].percent)
        }
        return [total, most]
    }
    function zone(i) { return loaded ? times.zones[i] : { name: "Z" + (i + 1), seconds: 0, time: "0:00", percent: 0, color: "" } }
    // the colour of a zone as a tint of the card: the text on it stays readable
    function tint(color) {
        return color === "" ? window.ui.surfaceHighest
                            : Qt.tint(window.ui.surface, window.ui.alpha(Qt.tint(color, "transparent"), sample ? 0.35 : 0.7))
    }
    function before(i) {
        var seconds = 0
        for (var k = 0; k < i; k++)
            seconds += zone(k).seconds
        return sums[0] > 0 ? seconds / sums[0] : 0
    }

    //: Heart Zones tile: the time in the heart rate zone 2 and in the zones above it
    readonly property string aboveText: loaded ? qsTr("Zone %1 and higher: %2").arg(2).arg(times.above) : ""
    readonly property string nowText: !loaded ? "" : now > 0 ? "Z" + now + " " + times.nowTime : times.total
    // For a screen reader: the zone of now, then those with a time
    readonly property string spoken: {
        if (!loaded)
            return ""
        var list = now > 0 ? [nowText] : []
        for (var i = 0; i < times.zones.length; i++) {
            if (times.zones[i].seconds > 0 && i + 1 !== now)
                list.push(times.zones[i].name + " " + times.zones[i].time)
        }
        return list.length > 0 ? list.join(", ") : times.total
    }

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

    // The time in all the zones
    Line {
        id: corner
        visible: tileItem.wide && tileItem.loaded
        room: 90
        x: parent.width - width - tileItem.cornerSide * tileItem.zoom
        base: 24
        size: 15
        text: tileItem.loaded ? tileItem.times.total : ""
        font.bold: true
        horizontalAlignment: Text.AlignRight
    }

    // 1x1: the zone of now and the time in it
    Line {
        visible: !tileItem.wide && !tileItem.tall
        room: tileItem.cardWidth - 20
        x: 10 * tileItem.zoom
        base: 70
        size: 33
        text: tileItem.nowText
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
    }

    // One cell high: the zones as the parts of one bar
    Item {
        id: bar
        readonly property real edge: Math.max(12, tileItem.wide ? 12 : tileItem.side)
        visible: !tileItem.tall
        x: edge * tileItem.zoom
        y: (tileItem.wide ? 42 : 85) * tileItem.zoom
        width: Math.max(0, parent.width - 2 * x)
        height: (tileItem.wide ? 38 : 22) * tileItem.zoom
        Rectangle {
            anchors.fill: parent
            visible: tileItem.sums[0] === 0
            radius: 4 * tileItem.zoom
            color: window.ui.surfaceHighest
            Accessible.ignored: true
        }
        Repeater {
            model: tileItem.tall ? 0 : 5
            Rectangle {
                readonly property var zone: tileItem.zone(index)
                visible: zone.seconds > 0
                x: tileItem.before(index) * bar.width
                // a line of the card between two parts
                width: Math.max(1, zone.seconds / Math.max(1, tileItem.sums[0]) * bar.width - (index < 4 ? 1.5 : 0))
                height: bar.height
                radius: Math.min(width / 2, 4 * tileItem.zoom)
                color: tileItem.tint(zone.color)
                border.width: tileItem.now === index + 1 ? Math.max(1, 1.5 * tileItem.zoom) : 0
                border.color: tileItem.main
                Accessible.ignored: true
            }
        }
    }
    // 2x1: the name and the time of each zone under the bar
    Repeater {
        model: tileItem.wide && !tileItem.tall ? 5 : 0
        Item {
            id: named
            readonly property var zone: tileItem.zone(index)
            readonly property bool current: tileItem.now === index + 1
            readonly property real start: Math.max(8, tileItem.side)
            readonly property real cell: (tileItem.cardWidth - 2 * start) / 5
            Line {
                room: named.cell - 4
                x: (named.start + index * named.cell + 2) * tileItem.zoom
                base: 97
                size: 12
                text: named.zone.name
                color: named.current ? tileItem.main : window.ui.textMuted
                font.weight: named.current ? Font.Bold : Font.Normal
                horizontalAlignment: Text.AlignHCenter
            }
            Line {
                room: named.cell - 4
                x: (named.start + index * named.cell + 2) * tileItem.zoom
                base: 113
                size: 13.5
                text: named.zone.time
                font.weight: named.current ? Font.Bold : Font.Normal
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // Two cells high: a row for each zone, the highest one first
    Repeater {
        model: tileItem.tall ? 5 : 0
        Item {
            id: row
            readonly property int number: 4 - index
            readonly property var zone: tileItem.zone(number)
            readonly property bool current: tileItem.now === number + 1
            readonly property real start: 42 + index * 34
            readonly property real barX: 40
            readonly property real barRoom: tileItem.cardWidth - barX - (tileItem.wide ? 118 : 62)
            Line {
                room: 24
                x: 13 * tileItem.zoom
                base: row.start + 20
                size: 15
                text: row.zone.name
                font.weight: row.current ? Font.Bold : Font.Normal
            }
            Rectangle {
                x: row.barX * tileItem.zoom
                y: (row.start + 2) * tileItem.zoom
                width: row.barRoom * tileItem.zoom
                height: 25 * tileItem.zoom
                radius: 5 * tileItem.zoom
                color: window.ui.alpha(window.ui.surfaceHighest, 0.6)
                Accessible.ignored: true
                Rectangle {
                    visible: row.zone.seconds > 0
                    // the longest zone fills the row, but not with less than two fifths of the time
                    width: Math.max(2 * radius, parent.width * row.zone.percent / Math.max(40, tileItem.sums[1]))
                    height: parent.height
                    radius: parent.radius
                    color: tileItem.tint(row.zone.color)
                    border.width: row.current ? Math.max(1, 1.5 * tileItem.zoom) : 0
                    border.color: tileItem.main
                    Accessible.ignored: true
                }
            }
            Line {
                room: 52
                x: tileItem.width - width - (tileItem.wide ? 58 : 10) * tileItem.zoom
                base: row.start + 20
                size: tileItem.wide ? 16 : 14
                text: row.zone.time
                font.weight: row.current ? Font.Bold : Font.Normal
                horizontalAlignment: Text.AlignRight
            }
            Line {
                visible: tileItem.wide
                room: 40
                x: tileItem.width - width - 14 * tileItem.zoom
                base: row.start + 20
                size: 14
                text: row.zone.percent + " %"
                color: window.ui.textMuted
                horizontalAlignment: Text.AlignRight
            }
        }
    }
    Line {
        readonly property real start: Math.max(12, tileItem.side)
        visible: tileItem.tall
        room: tileItem.cardWidth - 2 * start
        x: start * tileItem.zoom
        base: 233
        size: tileItem.wide ? 15 : 13
        text: tileItem.aboveText
        font.weight: Font.DemiBold
        horizontalAlignment: tileItem.wide ? Text.AlignLeft : Text.AlignHCenter
    }
}
