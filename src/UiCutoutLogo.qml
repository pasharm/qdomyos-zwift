import QtQuick 2.15
import QtQuick.Shapes 1.15
import AndroidStatusBar 1.0

// The QZ logo under the cutout at the top of the screen (modern look; T-894): the cutout filled black
// and the round app icon inside it. On the screen the cutout itself hides all of it; a screenshot or
// a screen recording has no cutout and shows the logo in its place. Black, the colour of the cutout:
// an edge a little off the cutout makes it look a hair larger, not a coloured rim.
// Android 12+ (API 31): the outline the system gives (CustomQtActivity.sendCutoutLogo()); iPhone
// with a Dynamic Island: the island from a table of models (lockscreen.mm). Nothing elsewhere, held
// sideways, and on Android below 12, where the window does not reach the cutout.
// Fills its parent, the window; nothing to touch or read: no input, hidden from TalkBack and VoiceOver
Item {
    id: root

    // Position of the window on the screen: the cutout is in screen coordinates
    property real windowX: 0
    property real windowY: 0

    property var cutout: ({ shape: "" })
    function refresh() {
        cutout = AndroidStatusBar.cutoutLogo()
    }

    // [x0, y0, x1, y1, ...] as points of a closed polyline
    readonly property var outlinePoints: {
        var points = []
        var outline = cutout.shape === "outline" ? cutout.outline : []
        for (var i = 0; i + 1 < outline.length; i += 2)
            points.push(Qt.point(outline[i], outline[i + 1]))
        if (points.length > 0)
            points.push(points[0])
        return points
    }

    enabled: false
    Accessible.ignored: true

    Component.onCompleted: refresh()
    Connections {
        target: AndroidStatusBar
        function onCutoutLogoChanged() { root.refresh() }
        // iOS: the phone turned, the window resized
        function onSafeAreaChanged() { root.refresh() }
    }
    // iOS: the window is put on the whole screen after start-up
    onWidthChanged: refresh()
    onHeightChanged: refresh()

    Item {
        x: -root.windowX
        y: -root.windowY
        visible: root.cutout.shape !== ""

        Shape {
            visible: root.cutout.shape === "outline"
            ShapePath {
                fillColor: "black"
                strokeWidth: -1
                PathPolyline { path: root.outlinePoints }
            }
        }

        Rectangle {
            visible: root.cutout.shape === "pill"
            x: root.cutout.x || 0
            y: root.cutout.y || 0
            width: root.cutout.width || 0
            height: root.cutout.height || 0
            radius: height / 2
            color: "black"
        }

        Image {
            readonly property real size: root.cutout.logoSize || 0
            x: (root.cutout.logoX || 0) - size / 2
            y: (root.cutout.logoY || 0) - size / 2
            width: size
            height: size
            source: "qrc:/icons/icons/qz-logo-round.png"
            sourceSize: Qt.size(192, 192)
            smooth: true
            mipmap: true
            fillMode: Image.PreserveAspectFit
        }
    }
}
