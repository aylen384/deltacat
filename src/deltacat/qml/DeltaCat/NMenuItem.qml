import QtQuick
import QtQuick.Controls

MenuItem {
    id: item

    property bool destructive: false

    implicitHeight: visible ? 34 : 0
    height: visible ? implicitHeight : 0

    contentItem: Text {
        leftPadding: 8
        text: item.text
        font.pointSize: Theme.fontSize
        color: !item.enabled ? Theme.buttonText : item.destructive ? Theme.red : Theme.text
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 3
        color: item.highlighted ? Theme.hover : "transparent"
    }
}
