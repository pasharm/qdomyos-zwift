import QtQuick 2.15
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

    // Position of this item on the screen: the cutout is in screen coordinates. In main.qml the item
    // is in the contentItem of the window, below the header (its height is the status bar)
    property real screenX: 0
    property real screenY: 0

    property var cutout: ({ shape: "" })
    function refresh() {
        cutout = AndroidStatusBar.cutoutLogo()
    }

    // The outline [x0, y0, x1, y1, ...] and its bounding box
    readonly property var outline: cutout.shape === "outline" && cutout.outline ? cutout.outline : []
    readonly property rect outlineBox: {
        if (outline.length < 2)
            return Qt.rect(0, 0, 0, 0)
        var x0 = outline[0], y0 = outline[1], x1 = x0, y1 = y0
        for (var i = 2; i + 1 < outline.length; i += 2) {
            x0 = Math.min(x0, outline[i])
            x1 = Math.max(x1, outline[i])
            y0 = Math.min(y0, outline[i + 1])
            y1 = Math.max(y1, outline[i + 1])
        }
        return Qt.rect(Math.floor(x0), Math.floor(y0), Math.ceil(x1) - Math.floor(x0), Math.ceil(y1) - Math.floor(y0))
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
        x: -root.screenX
        y: -root.screenY
        visible: root.cutout.shape !== ""

        // Canvas, not QtQuick.Shapes: the iOS Xcode project does not link the Shapes plugin
        // (UiIcon.qml left Shapes for that, commit 29dcc5e36)
        Canvas {
            id: outlineCanvas
            visible: root.cutout.shape === "outline"
            x: root.outlineBox.x
            y: root.outlineBox.y
            width: root.outlineBox.width
            height: root.outlineBox.height
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                var o = root.outline
                if (o.length < 6)
                    return
                ctx.fillStyle = "black"
                ctx.beginPath()
                ctx.moveTo(o[0] - x, o[1] - y)
                for (var i = 2; i + 1 < o.length; i += 2)
                    ctx.lineTo(o[i] - x, o[i + 1] - y)
                ctx.closePath()
                ctx.fill()
            }
            Connections {
                target: root
                function onOutlineChanged() { outlineCanvas.requestPaint() }
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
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
