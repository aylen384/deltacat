import QtQuick
import QtQuick.Controls

// Text field with an underline style.
TextField {
    id: control

    property string label

    color: Theme.text
    placeholderTextColor: Theme.buttonText
    selectionColor: Theme.highlight
    selectedTextColor: Theme.highlightedText
    leftPadding: 8
    rightPadding: 8
    topPadding: label ? 22 : 10
    bottomPadding: 10
    ContextMenu.onRequested: position => Theme.adjustTextMenu(ContextMenu.menu, pointer, position)

    HoverHandler {
        id: pointer
    }

    background: Rectangle {
        color: Theme.base
        radius: 2

        Text {
            visible: control.label.length > 0
            text: control.label
            x: 8
            y: 5
            font.pointSize: Theme.fs(11)
            color: control.activeFocus ? Theme.highlight : Theme.buttonText
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: control.activeFocus ? 2 : 1
            color: control.activeFocus ? Theme.highlight : Theme.separator
        }
    }
}
