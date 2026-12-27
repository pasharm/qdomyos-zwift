import QtQuick 2.12
import QtQuick.Controls 2.5

// The force curve of a rower over the whole page, from a tap on its tile: to be read from the seat. The header of the app
// is folded away (chartFullscreen, headerToolbar.folded in main.qml), the name and Close are here
Page {
    id: page

    // read by main.qml
    readonly property bool chartFullscreen: true
    readonly property var curves: rootItem.forceCurve
    readonly property bool side: width > height
    readonly property real margin: Math.max(16, window.contentSideMargin)
    readonly property var numbers: {
        //: Force curve of a rowing stroke: its highest force, e.g. "Peak 649 N"
        var out = [[qsTr("Peak"), newtons(curves.peak)]]
        return out.concat(curves.numbers || [])
    }

    title: qsTr("Force Curve")
    background: Rectangle { color: window.ui.modern ? window.ui.bg : window.color }

    function newtons(value) {
        //: A force in newtons
        return qsTr("%1 N").arg(value)
    }
    function close() { window.navigateBack(true) }

    // the screen reader starts at the name, as on the other pages
    // the icon of the tile in the colour of the theme: the picture is white, and the tile recolours it
    Canvas {
        id: titleIcon
        x: page.margin
        anchors.verticalCenter: closeButton.verticalCenter
        width: 24
        height: 24
        readonly property color ink: window.ui.textMuted
        onInkChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.strokeStyle = ink
            ctx.lineWidth = 2
            ctx.lineCap = "round"
            ctx.beginPath()
            ctx.moveTo(2, 19)
            ctx.bezierCurveTo(8, 19, 7, 5, 12, 5)
            ctx.bezierCurveTo(17, 5, 16, 19, 22, 19)
            ctx.stroke()
        }
        Accessible.ignored: true
    }
    Text {
        id: titleText
        x: titleIcon.x + titleIcon.width + 12
        anchors.verticalCenter: closeButton.verticalCenter
        width: closeButton.x - x - 8
        // with the unit, as on the tile
        text: qsTranslate("homeform", "Force Curve (N)")
        color: window.ui.textMain
        font.pixelSize: window.ui.fontTitle
        font.weight: Font.Medium
        elide: Text.ElideRight
        Accessible.role: Accessible.Heading
        Accessible.name: page.title
        Accessible.focusable: true
    }
    // 48 of touch around an icon of 24, which ends 16 from the edge
    Item {
        id: closeButton
        anchors.right: parent.right
        anchors.rightMargin: page.margin - 12
        y: 4
        width: 48
        height: 48
        Rectangle {
            anchors.centerIn: parent
            width: 40
            height: 40
            radius: 20
            color: window.ui.textMuted
            opacity: 0.10
            visible: closeArea.pressed
        }
        UiIcon {
            anchors.centerIn: parent
            name: "close"
            color: window.ui.textMuted
        }
        MouseArea {
            id: closeArea
            anchors.fill: parent
            onClicked: page.close()
            Accessible.ignored: true
        }
        Accessible.role: Accessible.Button
        Accessible.name: qsTranslate("WorkoutsHistory", "Close")
        Accessible.focusable: true
        Accessible.onPressAction: page.close()
    }

    ForceCurveLegend {
        id: legend
        x: page.margin
        y: 56
        width: page.width - 2 * x
        curves: page.curves
        chart: chart
        textSize: 14
    }

    ForceCurveChart {
        id: chart
        x: page.margin + axisMetrics.width + 8
        y: 86
        width: (page.side ? numbersGrid.x - 24 : page.width - page.margin) - x
        height: Math.max(0, (page.side ? page.height - 32 : Math.min(page.height - numbersGrid.height - 56, y + 380)) - y)
        curves: page.curves
        base: page.background.color
        gridValues: {
            // a line each 100 or 200 N, up to 1000 and over
            var step = highestShown > 1200 ? 400 : highestShown > 400 ? 200 : 100, out = []
            for (var v = step; v < highestShown; v += step)
                out.push(v)
            return out
        }
    }
    TextMetrics {
        id: axisMetrics
        font.pixelSize: window.ui.fontBodySmall
        text: page.newtons("8888")
    }
    Repeater {
        model: chart.gridValues.length
        Text {
            readonly property real value: chart.gridValues[index] || 0
            anchors.right: chart.left
            anchors.rightMargin: 8
            y: chart.y + chart.height * (1 - value / chart.highestShown) - height / 2
            text: page.newtons(value)
            color: window.ui.textMuted
            font.pixelSize: window.ui.fontBodySmall
            Accessible.ignored: true
        }
    }
    Text {
        anchors.left: chart.left
        anchors.top: chart.bottom
        anchors.topMargin: 4
        //: Force curve of a rowing stroke, the left end of the time axis: the start of the drive (the catch)
        text: qsTr("catch")
        color: window.ui.textMuted
        font.pixelSize: window.ui.fontBodySmall
        Accessible.ignored: true
    }
    Text {
        anchors.right: chart.right
        anchors.top: chart.bottom
        anchors.topMargin: 4
        //: Force curve of a rowing stroke, the right end of the time axis: the end of the drive (the finish)
        text: qsTr("finish")
        color: window.ui.textMuted
        font.pixelSize: window.ui.fontBodySmall
        Accessible.ignored: true
    }

    // Right of the curve one under another, under it two in a row
    Grid {
        id: numbersGrid
        columns: page.side ? 1 : 2
        x: page.side ? page.width - page.margin - width : page.margin
        y: page.side ? chart.y - 4 : chart.y + chart.height + 40
        readonly property real cellWidth: page.side ? 132 : (page.width - 2 * page.margin) / 2
        readonly property real cellHeight: page.side ? Math.min(74, chart.height / Math.max(1, page.numbers.length)) : 72
        Repeater {
            model: page.numbers.length
            Item {
                readonly property var number: page.numbers[index] || ["", ""]
                width: numbersGrid.cellWidth
                height: numbersGrid.cellHeight
                Text {
                    id: numberName
                    width: parent.width - 8
                    height: 18
                    verticalAlignment: Text.AlignVCenter
                    text: number[0]
                    color: window.ui.textMuted
                    font.pixelSize: window.ui.fontLabelLarge
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 9
                    elide: Text.ElideRight
                    Accessible.ignored: true
                }
                Text {
                    anchors.top: numberName.bottom
                    width: parent.width - 8
                    height: Math.min(40, parent.height - numberName.height)
                    verticalAlignment: Text.AlignVCenter
                    text: number[1]
                    color: window.ui.textMain
                    // style-check: ok read from the seat, as the values of the tiles
                    font.pixelSize: page.side ? 30 : 34
                    font.bold: true
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 12
                    Accessible.ignored: true
                }
                Accessible.role: Accessible.StaticText
                Accessible.name: number[0] + " " + number[1]
                Accessible.focusable: true
            }
        }
    }
}
