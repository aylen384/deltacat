import QtQuick
import QtQuick.Controls

// Dropdown styled like the rest of the app. Model: [{text, value}].
ComboBox {
    id: combo

    textRole: "text"
    valueRole: "value"
    implicitWidth: 220
    font.pointSize: Theme.fontSize

    background: Rectangle {
        radius: 3
        color: combo.hovered ? Theme.hover : Theme.base
        border.color: combo.activeFocus ? Theme.highlight : Theme.separator
    }

    contentItem: Text {
        leftPadding: 8
        text: combo.displayText
        font: combo.font
        color: Theme.text
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    delegate: ItemDelegate {
        id: comboItem

        required property var modelData
        required property int index

        width: ListView.view ? ListView.view.width : combo.width
        highlighted: combo.highlightedIndex === index
        hoverEnabled: true

        contentItem: Text {
            text: comboItem.modelData.text
            font: combo.font
            color: Theme.text
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            color: comboItem.highlighted || comboItem.hovered ? Theme.hover : "transparent"
        }
    }

    popup.background: Rectangle {
        color: Theme.window
        border.color: Theme.separator
        radius: 3
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
