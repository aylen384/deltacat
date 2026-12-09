import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Multi-line text field styled like NTextField; grows with its text up to maxHeight.
Rectangle {
    id: root

    property string label
    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property alias readOnly: area.readOnly
    property int minHeight: 64
    property int maxHeight: 140

    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(Math.max(minHeight, area.implicitHeight + 24), maxHeight)
    color: Theme.base
    radius: 2

    Text {
        x: 8
        y: 5
        text: root.label
        font.pointSize: Theme.fs(11)
        color: area.activeFocus ? Theme.highlight : Theme.buttonText
    }

    ScrollView {
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.bottomMargin: 2

        TextArea {
            id: area
            placeholderTextColor: Theme.buttonText
            color: Theme.text
            selectionColor: Theme.highlight
            selectedTextColor: Theme.highlightedText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            leftPadding: 8
            rightPadding: 8
            topPadding: 2
            background: null
            ContextMenu.onRequested: position => Theme.adjustTextMenu(ContextMenu.menu, pointer, position)

            HoverHandler {
                id: pointer
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: area.activeFocus ? 2 : 1
        color: area.activeFocus ? Theme.highlight : Theme.separator
    }
}
