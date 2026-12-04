import QtQuick
import QtQuick.Controls

Button {
    id: control

    property bool primary: true
    property bool destructive: false

    implicitHeight: 36
    leftPadding: 16
    rightPadding: 16
    hoverEnabled: true
    font.weight: Font.DemiBold
    font.capitalization: Font.AllUppercase

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.primary || control.destructive ? "white" : Theme.text
        opacity: control.enabled ? 1 : 0.5
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 4
        opacity: control.enabled ? 1 : 0.5
        color: {
            const c = control.destructive ? Theme.red : control.primary ? Theme.highlight : Theme.alternateBase
            return control.down ? Qt.darker(c, 1.2) : control.hovered ? Qt.lighter(c, 1.1) : c
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
