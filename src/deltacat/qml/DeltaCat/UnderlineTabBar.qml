import QtQuick
import QtQuick.Controls

// Tab bar with a line under each tab, highlighted for the current one.
TabBar {
    id: bar

    // Tab labels.
    property var tabs: []

    background: null

    Repeater {
        model: bar.tabs

        delegate: TabButton {
            id: tab

            required property string modelData

            text: modelData

            contentItem: Text {
                text: tab.text
                color: tab.checked ? Theme.highlight : Theme.buttonText
                font.pointSize: Theme.fontSize
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }

            background: Rectangle {
                color: "transparent"

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2
                    color: tab.checked ? Theme.highlight : Theme.separator
                }
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
        }
    }
}
