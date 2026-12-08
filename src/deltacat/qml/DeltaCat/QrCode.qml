import QtQuick

// QR code on white, so scanners can read it in the dark theme too.
Rectangle {
    id: root

    property alias source: image.source
    property int size: 224
    property int margin: 12

    // The image picks a size near the requested one so its modules are whole pixels.
    implicitWidth: image.implicitWidth + 2 * margin
    implicitHeight: image.implicitHeight + 2 * margin
    color: "white"
    radius: 4

    Image {
        id: image
        anchors.centerIn: parent
        sourceSize: Qt.size(root.size, root.size)
        smooth: false
    }
}
