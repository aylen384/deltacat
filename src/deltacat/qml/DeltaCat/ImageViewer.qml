import QtQuick
import QtQuick.Controls

// Full-window image viewer: wheel zooms around the cursor, drag pans, double-click toggles
// fit / 100 %, Esc or a click on the background closes, Left/Right step through the chat's
// images. Videos play here too (VideoView.qml): Space plays/pauses, M mutes.
Popup {
    id: viewer

    // Images to step through (Backend.chatImages() items, oldest first) and the shown one.
    property var images: []
    property int index: 0
    // "All chats": also say in which chat an image was posted.
    property bool showChat: false
    readonly property var current: images[index] || ({})
    // Derived from `current`, so it never lags behind `isVideo` while stepping.
    readonly property string url: current.file || ""
    readonly property bool isVideo: current.viewType === "Video"
    // Images that aren't a message's (avatars) have no msgId but a path.
    readonly property bool canSave: !!current.msgId || !!current.path
    property real zoom: 1
    readonly property real minZoom: 0.1
    readonly property real maxZoom: 20
    readonly property bool pannable: img.width > stage.width + 0.5 || img.height > stage.height + 0.5

    signal saveRequested(int msgId, string fileName, string path)

    parent: Overlay.overlay
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape

    component WhiteButton: IconButton {
        iconSize: 24
        iconColor: "white"
    }

    function save() {
        saveRequested(current.msgId || 0, current.fileName || "", current.path || "")
    }

    // `msgId` picks the image in `list` (identical images share one file).
    function show(u, list, withChat, msgId) {
        const i = (list || []).findIndex(it => msgId ? it.msgId === msgId : it.file === u)
        const video = /\.(mp4|m4v|mov|webm|mkv|avi|3gp)$/i.test(u)
        images = i >= 0 ? list : [{ file: u, viewType: video ? "Video" : "Image" }]
        index = Math.max(0, i)
        showChat = !!withChat
        open()
    }

    function step(delta) {
        const i = index + delta
        if (i < 0 || i >= images.length)
            return
        index = i
        zoom = 1
    }

    function resetView() {
        zoom = 1
        moveTo(0, 0)
    }

    // Keeps the image in view: a larger one can't move past its edges, a smaller one stays centered.
    function clampPos(pos, size, space) {
        return size <= space ? (space - size) / 2 : Math.min(0, Math.max(space - size, pos))
    }

    function moveTo(x, y) {
        img.x = clampPos(x, img.width, stage.width)
        img.y = clampPos(y, img.height, stage.height)
    }

    // Zoom by `factor` keeping the point (px, py) of the stage fixed.
    function zoomAt(factor, px, py) {
        const z = Math.max(minZoom, Math.min(maxZoom, zoom * factor))
        const f = z / zoom
        const x = px - (px - img.x) * f
        const y = py - (py - img.y) * f
        zoom = z
        moveTo(x, y)
    }

    function zoomBy(factor) {
        zoomAt(factor, stage.width / 2, stage.height / 2)
    }

    onOpened: {
        resetView()
        stage.forceActiveFocus()
    }
    onClosed: {
        images = []
    }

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
            if (viewer.isVideo && videoLoader.item && event.key === Qt.Key_Space)
                videoLoader.item.togglePlay()
            else if (viewer.isVideo && videoLoader.item && event.key === Qt.Key_M)
                videoLoader.item.toggleMute()
            else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)
                viewer.zoomBy(1.25)
            else if (event.key === Qt.Key_Minus)
                viewer.zoomBy(0.8)
            else if (event.key === Qt.Key_0)
                viewer.resetView()
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_PageUp)
                viewer.step(-1)
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_PageDown || event.key === Qt.Key_Space)
                viewer.step(1)
            else if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier) && viewer.canSave)
                viewer.save()
            else if (event.key === Qt.Key_Home)
                viewer.step(-viewer.index)
            else if (event.key === Qt.Key_End)
                viewer.step(viewer.images.length - 1 - viewer.index)
            else
                return
            event.accepted = true
        }

        onWidthChanged: if (viewer.opened) viewer.moveTo(img.x, img.y)
        onHeightChanged: if (viewer.opened) viewer.moveTo(img.x, img.y)

        AnimatedImage {
            id: img

            // Size that fits the window at zoom 1 (never upscaled beyond the original).
            readonly property real fitScale: sourceSize.width > 0 ? Math.min(1, (stage.width - 96) / sourceSize.width, (stage.height - 96) / sourceSize.height) : 1

            source: viewer.opened && !viewer.isVideo ? viewer.url : ""
            asynchronous: true
            smooth: true
            mipmap: true
            width: sourceSize.width * fitScale * viewer.zoom
            height: sourceSize.height * fitScale * viewer.zoom
            onStatusChanged: if (status === Image.Ready) viewer.resetView()
        }

        // All mouse input below the buttons, in one MouseArea so no competing handlers
        // take a drag over halfway.
        MouseArea {
            id: mouse

            property real pressX
            property real pressY
            property real startX
            property real startY
            property bool dragging: false

            function insideImage(x, y) {
                const p = img.mapFromItem(mouse, x, y)
                return p.x >= 0 && p.y >= 0 && p.x <= img.width && p.y <= img.height
            }

            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            cursorShape: !viewer.pannable ? Qt.ArrowCursor : pressed && dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onPressed: m => {
                pressX = m.x
                pressY = m.y
                startX = img.x
                startY = img.y
                dragging = false
            }
            onPositionChanged: m => {
                if (!pressed)
                    return
                const dx = m.x - pressX
                const dy = m.y - pressY
                if (!dragging && Math.abs(dx) < 4 && Math.abs(dy) < 4)
                    return
                dragging = true
                viewer.moveTo(startX + dx, startY + dy)
            }
            onClicked: m => {
                if (!dragging && !insideImage(m.x, m.y))
                    viewer.close()
            }
            onDoubleClicked: m => {
                if (viewer.isVideo || !insideImage(m.x, m.y))
                    return
                if (Math.abs(viewer.zoom - 1) > 0.01)
                    viewer.resetView()
                else
                    viewer.zoomAt(1 / img.fitScale > 1.01 ? 1 / img.fitScale : 2, m.x, m.y)
            }
            onWheel: w => {
                if (!viewer.isVideo)
                    viewer.zoomAt(Math.pow(1.2, w.angleDelta.y / 120), w.x, w.y)
            }
        }

        // Videos: the player with its own controls, above the mouse handling.
        Loader {
            id: videoLoader
            anchors.fill: parent
            active: viewer.opened && viewer.isVideo
            source: "VideoView.qml"
            onLoaded: item.source = Qt.binding(() => viewer.isVideo ? viewer.url : "")
        }

        Connections {
            target: videoLoader.item
            function onBackgroundClicked() {
                viewer.close()
            }
        }

        PinchHandler {
            enabled: !viewer.isVideo
            target: null
            property real lastScale: 1
            onActiveChanged: lastScale = 1
            onActiveScaleChanged: {
                viewer.zoomAt(activeScale / lastScale, centroid.position.x, centroid.position.y)
                lastScale = activeScale
            }
        }

        // Position and zoom (videos have their controls there).
        Rectangle {
            visible: !viewer.isVideo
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
                text: (viewer.images.length > 1 ? qsTr("%1 / %2").arg(viewer.index + 1).arg(viewer.images.length) + "   ·   " : "") + Math.round(img.fitScale * viewer.zoom * 100) + " %"
            }
        }

        // Who posted the image, when (and where, in the "all chats" view)
        Rectangle {
            visible: !!viewer.current.postedBy
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8
            width: caption.width + 20
            height: caption.height + 12
            radius: 6
            color: Qt.rgba(0, 0, 0, 0.6)

            Column {
                id: caption
                x: 10
                y: 6
                spacing: 2

                Text {
                    width: Math.min(implicitWidth, stage.width / 2)
                    text: (viewer.showChat ? viewer.current.postedWhere : viewer.current.postedBy) || ""
                    color: "white"
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: Math.min(implicitWidth, stage.width / 2)
                    text: viewer.current.fullTime || ""
                    color: Qt.rgba(1, 1, 1, 0.7)
                    font.pointSize: Theme.fs(12)
                    elide: Text.ElideRight
                }
            }
        }

        // Previous / next image
        Repeater {
            model: viewer.images.length > 1 ? [-1, 1] : []

            delegate: AbstractButton {
                id: navButton

                required property int modelData

                readonly property bool available: modelData < 0 ? viewer.index > 0 : viewer.index < viewer.images.length - 1

                anchors.verticalCenter: parent.verticalCenter
                x: modelData < 0 ? 12 : stage.width - width - 12
                width: 48
                height: 48
                visible: available
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                onClicked: viewer.step(modelData)

                background: Rectangle {
                    radius: width / 2
                    color: Qt.rgba(0, 0, 0, navButton.hovered ? 0.75 : 0.5)
                }

                contentItem: Item {
                    Icon {
                        anchors.centerIn: parent
                        width: 32
                        height: 32
                        color: "white"
                        iconName: navButton.modelData < 0 ? "chevronLeft" : "chevronRight"
                    }
                }

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }

                ToolTip.visible: hovered
                ToolTip.delay: 600
                ToolTip.text: modelData < 0 ? qsTr("Previous (←)") : qsTr("Next (→)")
            }
        }

        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            spacing: 4

            WhiteButton {
                visible: !viewer.isVideo
                iconName: "add"
                tip: qsTr("Zoom in (+)")
                onClicked: viewer.zoomBy(1.25)
            }

            WhiteButton {
                visible: !viewer.isVideo
                iconName: "remove"
                tip: qsTr("Zoom out (-)")
                onClicked: viewer.zoomBy(0.8)
            }

            WhiteButton {
                visible: !viewer.isVideo
                iconName: "fit"
                tip: qsTr("Fit to window (0)")
                onClicked: viewer.resetView()
            }

            WhiteButton {
                visible: viewer.canSave
                iconName: "download"
                tip: qsTr("Save as… (Ctrl+S)")
                onClicked: viewer.save()
            }

            WhiteButton {
                iconName: "openExternal"
                tip: viewer.isVideo ? qsTr("Open in external player") : qsTr("Open in external viewer")
                onClicked: Qt.openUrlExternally(viewer.url)
            }

            WhiteButton {
                iconName: "close"
                tip: qsTr("Close (Esc)")
                onClicked: viewer.close()
            }
        }
    }
}
