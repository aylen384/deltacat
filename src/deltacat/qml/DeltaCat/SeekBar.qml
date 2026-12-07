import QtQuick
import QtQuick.Controls

// Playback position slider (audio messages, video player): thin track, small handle.
Slider {
    id: control

    property color fillColor: Theme.highlight
    // The not yet played part; clearly visible on the message cards.
    property color trackColor: Theme.dark ? "#5f6570" : "#c2c6cc"
    readonly property real handleSize: pressed || hovered ? 14 : 12
    // The handle's center moves between 7 px from both ends (fixed, so it doesn't shift
    // when it grows on hover).
    readonly property real handleCenter: 7 + visualPosition * (availableWidth - 14)
    // The line is a bit shorter than that, so the handle always covers its ends.
    readonly property real lineInset: 1

    implicitHeight: 16
    padding: 0
    focusPolicy: Qt.NoFocus

    background: Item {
        x: control.leftPadding + control.lineInset
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.availableWidth - 2 * control.lineInset
        height: 4

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: control.trackColor
        }

        Rectangle {
            width: control.handleCenter - control.lineInset
            visible: control.visualPosition > 0
            height: parent.height
            radius: height / 2
            color: control.fillColor
        }
    }

    handle: Rectangle {
        x: control.leftPadding + control.handleCenter - width / 2
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.handleSize
        height: width
        radius: width / 2
        color: control.fillColor
        visible: control.enabled
    }

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
}
