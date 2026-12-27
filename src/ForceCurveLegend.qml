import QtQuick 2.12

// The curves of a ForceCurveChart by name, each with a piece of its line: the colours alone do not tell them apart.
// In one row, smaller when it does not fit; twoColumns: two in a row, on a narrow tile
Item {
    id: legend

    property var curves: ({})
    // the chart with the colours
    property var chart: null
    property real zoom: 1
    property real textSize: 11
    property bool twoColumns: false

    // [name, colour, length of a dash, gap]
    readonly property var entries: {
        var c = curves, out = []
        if (!chart || !c.last || c.last.length === 0)
            return out
        //: Legend of the force curve of a rowing stroke: the last stroke. Lower case, short
        out.push([qsTr("last"), chart.lastColor, 0, 0])
        if (c.previousShown && c.previous.length)
            //: Legend of the force curve of a rowing stroke: the stroke before the last one. Lower case, short
            out.push([qsTr("previous"), chart.previousColor, 2, 3])
        if (c.average.length)
            //: Legend of the force curve of a rowing stroke: the average of the whole workout ("average 5" - of the last 5 strokes). Lower case, short
            out.push([c.averageKind === "workout" ? qsTr("workout average") : qsTr("average 5"), chart.averageColor, 0, 0])
        if (c.goal.length)
            //: Legend of the force curve of a rowing stroke: the curve to aim at, from the best strokes of the user ("goal" - a calculated arch). Lower case, short
            out.push([c.goalKind === "best" ? qsTr("my best") : qsTr("goal"), chart.goalColor, 7, 4])
        return out
    }
    readonly property real rowHeight: Math.round(textSize * 1.36 * zoom)

    implicitWidth: grid.width
    implicitHeight: twoColumns ? Math.ceil(entries.length / 2) * rowHeight : rowHeight

    Grid {
        id: grid
        columns: legend.twoColumns ? 2 : Math.max(1, legend.entries.length)
        columnSpacing: 12 * legend.zoom
        transformOrigin: Item.TopLeft
        scale: legend.twoColumns ? 1 : Math.min(1, legend.width / Math.max(1, width))
        Repeater {
            model: legend.entries.length
            Item {
                id: item
                readonly property var entry: legend.entries[index] || ["", "transparent", 0, 0]
                readonly property real sampleWidth: 18 * legend.zoom
                width: legend.twoColumns ? (legend.width - grid.columnSpacing) / 2 : sampleWidth + 4 * legend.zoom + nameText.implicitWidth
                height: legend.rowHeight
                Repeater {
                    // the dashes of the line, one piece for a solid one
                    model: item.entry[2] > 0 ? Math.ceil(18 / (item.entry[2] + item.entry[3])) : 1
                    Rectangle {
                        x: index * (item.entry[2] + item.entry[3]) * legend.zoom
                        anchors.verticalCenter: parent.verticalCenter
                        width: item.entry[2] > 0 ? Math.min(item.entry[2] * legend.zoom, item.sampleWidth - x) : item.sampleWidth
                        height: Math.max(1, 2.5 * legend.zoom)
                        color: item.entry[1]
                    }
                }
                Text {
                    id: nameText
                    x: item.sampleWidth + 4 * legend.zoom
                    width: legend.twoColumns ? item.width - x : implicitWidth
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: item.entry[0]
                    color: window.ui.textMuted
                    font.pixelSize: Math.max(1, legend.textSize * legend.zoom)
                    fontSizeMode: legend.twoColumns ? Text.HorizontalFit : Text.FixedSize
                    minimumPixelSize: 6
                    elide: legend.twoColumns ? Text.ElideRight : Text.ElideNone
                    Accessible.ignored: true
                }
            }
        }
    }
}
