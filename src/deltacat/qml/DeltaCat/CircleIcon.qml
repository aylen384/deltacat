import QtQuick

// A white icon on a filled circle (a rounded square with a smaller radius).
Rectangle {
    property real size: 40
    property alias iconName: icon.iconName
    property alias iconSize: icon.width

    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: Theme.highlight

    Icon {
        id: icon
        anchors.centerIn: parent
        width: 22
        height: width
        color: "white"
    }
}
