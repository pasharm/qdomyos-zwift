import QtQuick 2.12

// The Force Curve tile of a rower, over its card as ChartTile over the card of the other tiles: the curve of the last
// stroke with the ones it is compared with, its peak in the corner, the numbers and the names of the lines where the size
// of the tile leaves room for them. The icon and the name are those of the tile (Home.qml)
Item {
    id: tileItem

    property QtObject tile: null
    property var curves: ({})
    property real zoom: 1
    // The edit mode: a round button in the top right corner of the card, the drag handle in the bottom right one
    property bool badges: false
    // The width the button of the edit mode takes in the bottom left corner of the card, 0 without it
    property real infoRoom: 0
    // A card of the tiles to add
    property bool sample: false
    property bool wide: false
    property bool tall: false

    readonly property bool modern: window.ui.modern
    readonly property bool big: wide && tall
    readonly property bool narrow: tall && !wide
    // the card in units of a tile of 100 %
    readonly property real unitsWide: width / zoom
    readonly property real units: height / zoom
    // no - and + buttons here: the values of ChartTile that Home.qml asks for
    readonly property real circle: 32
    readonly property real circleY: 59

    readonly property var numbers: curves.numbersShown && (wide || tall) && curves.numbers ? curves.numbers : []
    // the edit mode takes the lower corners: 38 at each side
    readonly property real corner: badges ? 38 * Math.min(1, Math.max(zoom, 0.75)) / zoom : 0

    // The peak in the top right corner (the classic look: beside the name, at the bottom), before the button of the edit
    // mode where the name keeps 40 of the width
    readonly property real peakSize: big ? 40 : wide || !modern ? 27 : 22
    readonly property real peakWidth: Math.max(peakText.implicitWidth, peakMetrics.advanceWidth("888"))
    readonly property bool peakShown: !(badges && width - 40 < (38 + 40 + 8) * zoom + peakWidth)
    readonly property real nameRoom: peakShown ? peakWidth + (modern ? 8 : 14) * zoom : 0
    FontMetrics {
        id: peakMetrics
        font: peakText.font
    }

    Text {
        id: peakText
        visible: tileItem.peakShown
        anchors.right: parent.right
        anchors.rightMargin: tileItem.modern && tileItem.badges ? 40 : 10 * tileItem.zoom
        // on the line of the name, the large one from the top of the card
        y: (tileItem.modern ? (tileItem.big ? 6 : 20) : 101) * tileItem.zoom - (tileItem.modern && tileItem.big ? 0 : height / 2)
        text: tileItem.tile ? tileItem.tile.value : ""
        color: tileItem.sample ? window.ui.textMuted : window.ui.textMain
        font.pixelSize: tileItem.peakSize * tileItem.zoom
        font.bold: true
        Accessible.ignored: true
    }

    // 2x2: under the name; 2x1: under the curve; 1x2: two in a row under the name
    ForceCurveLegend {
        id: legend
        visible: tileItem.modern && (tileItem.wide || tileItem.tall)
        curves: tileItem.curves
        chart: curve
        zoom: tileItem.zoom
        textSize: tileItem.big ? 11 : 10
        twoColumns: tileItem.narrow
        x: tileItem.big || tileItem.narrow ? 12 * zoom : curve.x
        y: (tileItem.big ? 34 : tileItem.narrow ? 33 : tileItem.units - 18) * zoom
        width: tileItem.big ? parent.width - 24 * zoom - tileItem.nameRoom - (tileItem.badges ? 30 : 0)
               : tileItem.narrow ? parent.width - 20 * zoom : curve.width
    }

    ForceCurveChart {
        id: curve
        curves: tileItem.curves
        zoom: tileItem.zoom
        lineWidth: tileItem.big ? 3 : 2.5
        // the classic card has a colour of its own
        base: tileItem.modern ? window.ui.surface : "#303030"
        x: (tileItem.wide && !tileItem.tall && tileItem.numbers.length ? 104 + (tileItem.corner ? tileItem.corner - 12 : 0)
            : tileItem.tall ? 12 : Math.max(12, tileItem.corner)) * zoom
        y: (!tileItem.modern ? 8 : tileItem.big ? 58 : tileItem.narrow ? 38 + legend.implicitHeight / zoom : 36) * zoom
        width: Math.max(0, parent.width - x - (tileItem.tall ? 12 : Math.max(12, tileItem.corner)) * zoom)
        readonly property real below: !tileItem.modern ? tileItem.units - 74
                                      : tileItem.big ? (tileItem.numbers.length ? 56 : Math.max(14, tileItem.corner + 4))
                                      : tileItem.narrow ? columnNumbers.room + (tileItem.numbers.length ? 16 : 12)
                                      : tileItem.wide ? 20 : 12
        height: Math.max(0, parent.height - y - below * zoom)
    }

    // 2x2: the numbers in a row under the curve
    Row {
        id: rowNumbers
        visible: tileItem.big
        x: (tileItem.corner ? tileItem.corner + 10 : 12) * tileItem.zoom
        width: parent.width - 2 * x
        Repeater {
            model: tileItem.big ? tileItem.numbers.length : 0
            Item {
                readonly property var number: tileItem.numbers[index] || ["", ""]
                width: rowNumbers.width / Math.max(1, tileItem.numbers.length)
                // Row leaves out an item without a height
                height: tileItem.height
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 4
                    y: (tileItem.units - 37) * tileItem.zoom - baselineOffset
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: number[0]
                    color: window.ui.textMuted
                    font.pixelSize: 12 * tileItem.zoom
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 7
                    elide: Text.ElideRight
                    Accessible.ignored: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (tileItem.units - 13) * tileItem.zoom - baselineOffset
                    text: number[1]
                    color: tileItem.sample ? window.ui.textMuted : window.ui.textMain
                    font.pixelSize: 22 * tileItem.zoom
                    font.bold: true
                    Accessible.ignored: true
                }
            }
        }
    }

    // 2x1: each number under its name, left of the curve; 1x2: a name and its number in a line under the curve
    Repeater {
        id: columnNumbers
        // over the button of the options and the drag handle in the edit mode
        readonly property real up: tileItem.narrow && tileItem.corner ? tileItem.corner : 0
        readonly property real room: tileItem.numbers.length * 20 + up
        model: tileItem.modern && !tileItem.big ? tileItem.numbers.length : 0
        Item {
            readonly property var number: tileItem.numbers[index] || ["", ""]
            readonly property real line: tileItem.units - 12 - columnNumbers.up - (tileItem.numbers.length - 1 - index) * 20
            x: (tileItem.narrow ? 12 : Math.max(12, tileItem.corner)) * tileItem.zoom
            width: tileItem.narrow ? parent.width - 2 * x : 84 * tileItem.zoom
            Text {
                id: numberName
                y: (tileItem.narrow ? line : 43 + index * 26) * tileItem.zoom - baselineOffset
                width: tileItem.narrow ? parent.width - numberValue.implicitWidth - 6 * tileItem.zoom : parent.width
                verticalAlignment: Text.AlignVCenter
                text: number[0]
                color: window.ui.textMuted
                font.pixelSize: (tileItem.narrow ? 12 : 10) * tileItem.zoom
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 6
                elide: Text.ElideRight
                Accessible.ignored: true
            }
            Text {
                id: numberValue
                x: tileItem.narrow ? parent.width - width : 0
                y: (tileItem.narrow ? line : 56 + index * 26) * tileItem.zoom - baselineOffset
                text: number[1]
                color: tileItem.sample ? window.ui.textMuted : window.ui.textMain
                font.pixelSize: (tileItem.narrow ? 15 : 13.5) * tileItem.zoom
                font.bold: true
                Accessible.ignored: true
            }
        }
    }
}
