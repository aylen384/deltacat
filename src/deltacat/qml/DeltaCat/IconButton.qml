import QtQuick
import QtQuick.Controls

AbstractButton {
    id: control

    property string iconName
    property color iconColor: Theme.buttonText
    property color hoverColor: Theme.highlight
    property string tip
    property int iconSize: 20

    implicitWidth: iconSize + 12
    implicitHeight: iconSize + 12
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    contentItem: Item {
        Icon {
            anchors.centerIn: parent
            width: control.iconSize
            height: control.iconSize
            iconName: control.iconName
            color: control.hovered || control.checked ? control.hoverColor : control.iconColor
        }
    }

    background: Rectangle {
        radius: width / 2
        color: control.down ? Qt.alpha(Theme.highlight, 0.2) : "transparent"
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    ToolTip.visible: tip.length > 0 && hovered
    ToolTip.text: tip
    ToolTip.delay: 600
}
