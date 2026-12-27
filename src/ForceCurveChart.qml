import QtQuick 2.12

// The force curve of the last stroke of a rower with the curves it is compared with (homeform::updateForceCurve): the
// stroke before, an average and the goal. Left to right is the time of the drive, every stroke as wide as the others;
// one scale for the workout, so the height of a stroke says how strong it was
Item {
    id: chart

    property var curves: ({})
    property real zoom: 1
    // of the curve of the last stroke, the others are thinner
    property real lineWidth: 3
    // the lines of the force, at these newtons
    property var gridValues: []
    // The top of the scale in newtons
    readonly property real highestShown: canvas.scaleTop
    // What the chart lies on: the ring around the peak
    property color base: window.ui.surface

    readonly property bool modern: window.ui.modern
    readonly property color lastColor: modern ? window.ui.accent : "aqua"
    readonly property color previousColor: window.ui.textMuted
    readonly property color averageColor: window.ui.warning
    readonly property color goalColor: window.ui.ok

    onCurvesChanged: canvas.requestPaint()
    onLastColorChanged: canvas.requestPaint()
    onPreviousColorChanged: canvas.requestPaint()
    onBaseChanged: canvas.requestPaint()
    onGridValuesChanged: canvas.requestPaint()
    onZoomChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Accessible.ignored: true

        readonly property real scaleTop: {
            var all = [chart.curves.goal, chart.curves.average], top = Math.max(100, chart.curves.highest || 0)
            for (var i = 0; i < all.length; i++) {
                for (var k = 0; all[i] && k < all[i].length; k++)
                    top = Math.max(top, all[i][k])
            }
            return top * 1.04
        }

        // where the points of a curve are on the canvas: the line stays inside it
        function placed(points) {
            var edge = chart.lineWidth * chart.zoom / 2, out = []
            for (var i = 0; points && i < points.length; i++)
                out.push([edge + (width - 2 * edge) * i / (points.length - 1), height - edge - (height - 2 * edge) * points[i] / scaleTop])
            return out
        }

        function trace(ctx, places) {
            ctx.moveTo(places[0][0], places[0][1])
            for (var i = 1; i < places.length; i++)
                ctx.lineTo(places[i][0], places[i][1])
        }

        // dashes measured along the line, whatever its slope
        function dashed(ctx, places, on, off) {
            var drawing = true, left = on
            ctx.moveTo(places[0][0], places[0][1])
            for (var i = 1; i < places.length; i++) {
                var x = places[i - 1][0], y = places[i - 1][1]
                var dx = places[i][0] - x, dy = places[i][1] - y
                var length = Math.sqrt(dx * dx + dy * dy), done = 0
                while (length - done > left) {
                    done += left
                    if (drawing)
                        ctx.lineTo(x + dx * done / length, y + dy * done / length)
                    else
                        ctx.moveTo(x + dx * done / length, y + dy * done / length)
                    drawing = !drawing
                    left = drawing ? on : off
                }
                left -= length - done
                if (drawing)
                    ctx.lineTo(places[i][0], places[i][1])
            }
        }

        function stroke(ctx, points, color, thickness, on, off) {
            if (!points || points.length < 2)
                return
            ctx.beginPath()
            if (on > 0)
                dashed(ctx, placed(points), on * chart.zoom, off * chart.zoom)
            else
                trace(ctx, placed(points))
            ctx.lineCap = on > 0 ? "butt" : "round"
            ctx.lineWidth = thickness * chart.zoom
            ctx.strokeStyle = color
            ctx.stroke()
        }

        // No functions inside onPaint: the JIT of Qt 5.15.0 leaves garbage on the JS stack for them (see ChartTile.qml)
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (width < 10 || height < 10)
                return
            ctx.lineJoin = "round"

            ctx.strokeStyle = window.ui.outline
            ctx.lineWidth = 1
            ctx.beginPath()
            for (var g = 0; g < chart.gridValues.length; g++) {
                var gy = Math.round(placed([0, chart.gridValues[g]])[1][1]) + 0.5
                ctx.moveTo(0, gy)
                ctx.lineTo(width, gy)
            }
            ctx.moveTo(0, height - 0.5)
            ctx.lineTo(width, height - 0.5)
            ctx.stroke()

            var last = placed(chart.curves.last)
            if (last.length > 1) {
                ctx.globalAlpha = 0.18
                ctx.beginPath()
                trace(ctx, last)
                ctx.lineTo(last[last.length - 1][0], height)
                ctx.lineTo(last[0][0], height)
                ctx.closePath()
                ctx.fillStyle = chart.lastColor
                ctx.fill()
                ctx.globalAlpha = 1
            }
            if (chart.curves.previousShown)
                stroke(ctx, chart.curves.previous, chart.previousColor, 1.5, 2, 3)
            stroke(ctx, chart.curves.average, chart.averageColor, 2, 0, 0)
            stroke(ctx, chart.curves.goal, chart.goalColor, 2, 7, 4)
            stroke(ctx, chart.curves.last, chart.lastColor, chart.lineWidth, 0, 0)

            if (last.length > 1) {
                var peak = 0
                for (var i = 1; i < last.length; i++) {
                    if (last[i][1] < last[peak][1])
                        peak = i
                }
                ctx.beginPath()
                ctx.arc(last[peak][0], Math.max(last[peak][1], 4.75 * chart.zoom), 4 * chart.zoom, 0, 2 * Math.PI)
                ctx.fillStyle = chart.lastColor
                ctx.fill()
                ctx.strokeStyle = chart.base
                ctx.lineWidth = 1.5 * chart.zoom
                ctx.stroke()
            }
        }
    }
}
