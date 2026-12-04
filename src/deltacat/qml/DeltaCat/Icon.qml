import QtQuick

Item {
    property string iconName
    property color color: Theme.buttonText

    implicitWidth: 20
    implicitHeight: 20

    Image {
        anchors.fill: parent
        source: parent.iconName ? "image://icon/" + parent.iconName + "/" + Theme.hex(parent.color) : ""
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
}
