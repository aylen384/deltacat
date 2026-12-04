import QtQuick

Rectangle {
    property int count
    property bool muted: false
    property color textColor: "white"

    visible: count > 0
    implicitHeight: 18
    implicitWidth: Math.max(implicitHeight, label.implicitWidth + 10)
    radius: height / 2
    color: muted ? Theme.buttonText : Theme.highlight

    Text {
        id: label
        anchors.centerIn: parent
        text: count > 99 ? "99+" : count
        color: textColor
        font.pointSize: Theme.fs(11)
        font.weight: Font.Bold
    }
}
