import QtQuick
import QtQuick.Controls

// A list hanging below its parent bar (pinned messages, search results).
Rectangle {
    id: dropdown

    property int rowHeight: 56
    property alias model: list.model
    property alias delegate: list.delegate
    property alias view: list
    // Scroll to the current item whenever it changes.
    property bool followCurrent: false

    x: Theme.paddingLarge
    y: parent.height
    width: parent.width - 2 * Theme.paddingLarge
    height: Math.min(list.contentHeight, 6 * rowHeight) + 8
    radius: 6
    color: Theme.window
    border.color: Theme.separator

    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        onCurrentIndexChanged: if (dropdown.followCurrent) positionViewAtIndex(currentIndex, ListView.Contain)

        WheelScroll {
            flickable: list
        }
    }
}
