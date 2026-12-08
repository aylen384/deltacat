import QtQuick

// An image (thumbnail, app icon) or, without one, a CircleIcon.
Item {
    id: root

    property string source
    property real size: 40
    property alias iconName: circle.iconName
    property alias iconSize: circle.iconSize
    property alias radius: circle.radius

    implicitWidth: size
    implicitHeight: size

    Image {
        anchors.fill: parent
        visible: root.source !== ""
        source: root.source
        sourceSize: Qt.size(2 * root.size, 2 * root.size)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    CircleIcon {
        id: circle
        anchors.fill: parent
        visible: root.source === ""
        size: root.size
    }
}
