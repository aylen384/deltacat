import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Search in the current chat (Ctrl+F): matches are listed below the bar;
// Enter / Shift+Enter (or the arrows) step through them in the timeline.
Rectangle {
    id: bar

    property var results: []
    // Index of the match shown in the timeline (-1: none yet).
    property int current: -1
    // Selection in the results list while it is open.
    property int listIndex: 0
    property bool listOpen: false
    readonly property int currentMsgId: current >= 0 && current < results.length ? results[current].msgId : 0

    signal jumpRequested(int msgId)

    implicitHeight: 48
    color: Theme.window
    visible: false
    // The results list hangs over the timeline below.
    z: 2

    function open() {
        visible = true
        field.forceActiveFocus()
        field.selectAll()
        if (results.length > 0)
            listOpen = true
    }

    function close() {
        visible = false
        listOpen = false
        field.text = ""
        results = []
        current = -1
    }

    function refresh() {
        results = Backend.searchInChat(field.text)
        current = -1
        listIndex = 0
        listOpen = field.text.trim() !== ""
        dropdown.view.positionViewAtBeginning()
    }

    // Results are newest first: "older" moves down the list.
    function go(i) {
        if (results.length === 0)
            return
        current = (i + results.length) % results.length
        listIndex = current
        listOpen = false
        jumpRequested(results[current].msgId)
    }

    // From no match, older starts at the newest and newer at the oldest.
    function older() {
        go(current + 1)
    }

    function newer() {
        go(current < 0 ? results.length - 1 : current - 1)
    }

    Connections {
        target: Backend
        function onChatChanged() {
            bar.close()
        }
    }

    component MatchButton: IconButton {
        enabled: bar.results.length > 0
        opacity: enabled ? 1 : 0.4
    }

    Timer {
        id: searchTimer
        interval: 250
        onTriggered: bar.refresh()
    }

    Rectangle {
        width: parent.width
        height: 1
        anchors.bottom: parent.bottom
        color: Theme.separator
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.paddingLarge
        anchors.rightMargin: Theme.paddingMedium
        spacing: Theme.paddingSmall

        Icon {
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
            iconName: "search"
        }

        NTextField {
            id: field
            Layout.fillWidth: true
            topPadding: 6
            bottomPadding: 6
            placeholderText: qsTr("Search in this chat…")
            onTextChanged: searchTimer.restart()

            Keys.onPressed: event => {
                const shift = event.modifiers & Qt.ShiftModifier
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (searchTimer.running) {
                        searchTimer.stop()
                        bar.refresh()
                    }
                    if (shift)
                        bar.newer()
                    else if (bar.listOpen)
                        bar.go(bar.listIndex)
                    else
                        bar.older()
                } else if (event.key === Qt.Key_Escape) {
                    if (bar.listOpen)
                        bar.listOpen = false
                    else
                        bar.close()
                } else if (event.key === Qt.Key_Down) {
                    if (bar.listOpen)
                        bar.listIndex = Math.min(bar.results.length - 1, bar.listIndex + 1)
                    else
                        bar.newer()
                } else if (event.key === Qt.Key_Up) {
                    if (bar.listOpen)
                        bar.listIndex = Math.max(0, bar.listIndex - 1)
                    else
                        bar.older()
                } else {
                    return
                }
                event.accepted = true
            }
        }

        Text {
            Layout.leftMargin: Theme.paddingSmall
            visible: field.text.trim() !== "" && !searchTimer.running
            text: bar.results.length === 0 ? qsTr("No results") : bar.current >= 0 ? qsTr("%1 of %2").arg(bar.current + 1).arg(bar.results.length) : bar.results.length === 1 ? qsTr("1 result") : qsTr("%1 results").arg(bar.results.length)
            color: Theme.buttonText
            font.pointSize: Theme.fs(12)
        }

        MatchButton {
            iconName: "up"
            tip: qsTr("Older match (Enter)")
            onClicked: bar.older()
        }

        MatchButton {
            iconName: "down"
            tip: qsTr("Newer match (Shift+Enter)")
            onClicked: bar.newer()
        }

        MatchButton {
            iconName: "list"
            checked: bar.listOpen
            tip: qsTr("Show all matches")
            onClicked: bar.listOpen = !bar.listOpen
        }

        IconButton {
            iconName: "close"
            tip: qsTr("Close search (Esc)")
            onClicked: bar.close()
        }
    }

    DropdownList {
        id: dropdown
        visible: bar.listOpen && bar.results.length > 0
        rowHeight: 60
        model: bar.results
        view.currentIndex: bar.listIndex
        view.highlightMoveDuration: 0
        followCurrent: true

        delegate: Rectangle {
            id: result

            required property var modelData
            required property int index

            width: ListView.view.width
            height: 60
            radius: 4
            color: index === bar.listIndex ? Theme.hover : "transparent"

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: if (hovered) bar.listIndex = result.index
            }

            TapHandler {
                onTapped: bar.go(result.index)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: Theme.paddingMedium

                Avatar {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 8
                    url: result.modelData.senderAvatar
                    name: result.modelData.senderName
                    avatarColor: result.modelData.senderColor
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: result.modelData.senderName
                            color: result.modelData.senderColor
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            text: result.modelData.time
                            color: Theme.buttonText
                            font.pointSize: Theme.fs(12)
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: result.modelData.snippet
                        textFormat: Text.StyledText
                        color: Theme.text
                        font.pointSize: Theme.fs(13)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
        }
    }
}
