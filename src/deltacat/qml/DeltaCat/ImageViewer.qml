import QtQuick
import QtQuick.Controls

// Full-window image viewer: wheel zooms around the cursor, drag pans,
// double-click toggles between fit and 100 %, Esc or a click on the background closes.
Popup {
    id: viewer

    property string url
    property real zoom: 1
    readonly property real minZoom: 0.1
    readonly property real maxZoom: 20

    parent: Overlay.overlay
    x: 0
    y: 0
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape

    function show(u) {
        url = u
        open()
    }

    function resetView() {
        zoom = 1
        img.x = (stage.width - img.width) / 2
        img.y = (stage.height - img.height) / 2
    }

    // Zoom by `factor` keeping the point (px, py) of the stage fixed.
    function zoomAt(factor, px, py) {
        const z = Math.max(minZoom, Math.min(maxZoom, zoom * factor))
        const f = z / zoom
        img.x = px - (px - img.x) * f
        img.y = py - (py - img.y) * f
        zoom = z
    }

    onOpened: {
        resetView()
        stage.forceActiveFocus()
    }
    onClosed: url = ""

    background: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.9)
    }

    Overlay.modal: Item {}

    contentItem: Item {
        id: stage

        focus: true
        clip: true

        Keys.onEscapePressed: viewer.close()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)
                viewer.zoomAt(1.25, width / 2, height / 2)
            else if (event.key === Qt.Key_Minus)
                viewer.zoomAt(0.8, width / 2, height / 2)
            else if (event.key === Qt.Key_0)
                viewer.resetView()
            else
                return
            event.accepted = true
        }

        onWidthChanged: if (viewer.opened) viewer.resetView()
        onHeightChanged: if (viewer.opened) viewer.resetView()

        TapHandler {
            onTapped: (eventPoint, button) => {
                const p = img.mapFromItem(stage, eventPoint.position.x, eventPoint.position.y)
                if (p.x < 0 || p.y < 0 || p.x > img.width || p.y > img.height)
                    viewer.close()
            }
        }

        AnimatedImage {
            id: img

            // Size that fits the window at zoom 1 (never upscaled beyond the original).
            readonly property real fitScale: sourceSize.width > 0 ? Math.min(1, (stage.width - 96) / sourceSize.width, (stage.height - 96) / sourceSize.height) : 1

            source: viewer.url
            asynchronous: true
            smooth: true
            mipmap: true
            width: sourceSize.width * fitScale * viewer.zoom
            height: sourceSize.height * fitScale * viewer.zoom
            onStatusChanged: if (status === Image.Ready) viewer.resetView()

            DragHandler {
                cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                onDoubleTapped: (eventPoint, button) => {
                    if (Math.abs(viewer.zoom - 1) > 0.01) {
                        viewer.resetView()
                    } else {
                        const p = img.mapToItem(stage, eventPoint.position.x, eventPoint.position.y)
                        viewer.zoomAt(1 / img.fitScale > 1.01 ? 1 / img.fitScale : 2, p.x, p.y)
                    }
                }
            }
        }

        WheelHandler {
            target: null
            onWheel: event => {
                const steps = event.angleDelta.y / 120
                viewer.zoomAt(Math.pow(1.2, steps), event.x, event.y)
                event.accepted = true
            }
        }

        PinchHandler {
            target: null
            property real lastScale: 1
            onActiveChanged: lastScale = 1
            onActiveScaleChanged: {
                viewer.zoomAt(activeScale / lastScale, centroid.position.x, centroid.position.y)
                lastScale = activeScale
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 16
            width: zoomLabel.implicitWidth + 20
            height: zoomLabel.implicitHeight + 8
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.6)

            Text {
                id: zoomLabel
                anchors.centerIn: parent
                color: "white"
                text: Math.round(img.fitScale * viewer.zoom * 100) + " %"
            }
        }

        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            spacing: 4

            IconButton {
                iconName: "add"
                iconSize: 24
                iconColor: "white"
                tip: qsTr("Zoom in (+)")
                onClicked: viewer.zoomAt(1.25, stage.width / 2, stage.height / 2)
            }

            IconButton {
                iconName: "remove"
                iconSize: 24
                iconColor: "white"
                tip: qsTr("Zoom out (-)")
                onClicked: viewer.zoomAt(0.8, stage.width / 2, stage.height / 2)
            }

            IconButton {
                iconName: "fit"
                iconSize: 24
                iconColor: "white"
                tip: qsTr("Fit to window (0)")
                onClicked: viewer.resetView()
            }

            IconButton {
                iconName: "openExternal"
                iconSize: 24
                iconColor: "white"
                tip: qsTr("Open in external viewer")
                onClicked: Qt.openUrlExternally(viewer.url)
            }

            IconButton {
                iconName: "close"
                iconSize: 24
                iconColor: "white"
                tip: qsTr("Close (Esc)")
                onClicked: viewer.close()
            }
        }
    }
}
