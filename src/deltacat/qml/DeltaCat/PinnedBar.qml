import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The chat's pinned messages, below the top bar. It shows the newest one; clicking it
// jumps to that message and moves on to the next older one (wrapping around), so the
// banner and the timeline go the same direction. The list button shows them all.
Rectangle {
    id: bar

    readonly property var pinned: Backend.pinnedMessages
    readonly property int count: pinned.length
    // Index (oldest first) of the message shown in the banner.
    property int current: -1
    // Kept apart from `shown`, to find the message again when the list changes.
    property int shownMsgId: 0
    // The pinned messages seen before (to notice newly pinned ones); empty after switching chats.
    property var knownIds: []
    property bool listOpen: false
    readonly property var shown: current >= 0 && current < count ? pinned[current] : null
    readonly property bool canUnpin: !!Backend.chatInfo.canSend

    signal jumpRequested(int msgId)

    implicitHeight: 52
    color: Theme.window
    visible: count > 0
    // The list hangs over the search bar and the timeline below.
    z: 3

    function setCurrent(i) {
        current = i
        shownMsgId = i >= 0 && i < pinned.length ? pinned[i].msgId : 0
    }

    function show(i) {
        if (pinned.length === 0)
            return
        listOpen = false
        jumpRequested(pinned[i].msgId)
        setCurrent((i - 1 + pinned.length) % pinned.length)
    }

    // Keeps showing the same message when others are (un)pinned; a newly pinned one is shown.
    onPinnedChanged: {
        const ids = pinned.map(p => p.msgId)
        const added = knownIds.length > 0 ? ids.filter(id => !knownIds.includes(id)) : []
        const i = ids.indexOf(added.length > 0 ? added[added.length - 1] : shownMsgId)
        setCurrent(i < 0 ? ids.length - 1 : i)
        knownIds = ids
        if (ids.length === 0)
            listOpen = false
    }

    Component.onCompleted: {
        setCurrent(pinned.length - 1)
        knownIds = pinned.map(p => p.msgId)
    }

    Connections {
        target: Backend
        function onChatChanged() {
            bar.listOpen = false
            bar.knownIds = []
            bar.setCurrent(bar.pinned.length - 1)
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        anchors.bottom: parent.bottom
        color: Theme.separator
    }

    HoverHandler {
        id: barHover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: bar.show(bar.current)
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: {
            pinMenu.msgId = bar.shownMsgId
            pinMenu.popup()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.paddingLarge
        anchors.rightMargin: Theme.paddingMedium
        spacing: Theme.paddingMedium

        // One segment per pinned message, the shown one highlighted (like the scrollbar
        // of the list it stands for: the newest at the bottom).
        Column {
            Layout.preferredWidth: 3
            Layout.preferredHeight: 36
            spacing: 2
            visible: bar.count > 1

            Repeater {
                model: Math.min(bar.count, 6)

                Rectangle {
                    required property int index

                    // With many messages the segments stand for the newest ones around the shown one.
                    readonly property int first: Math.max(0, Math.min(bar.current - 2, bar.count - 6))

                    width: 3
                    height: (36 - 2 * (Math.min(bar.count, 6) - 1)) / Math.min(bar.count, 6)
                    radius: 1
                    color: first + index === bar.current ? Theme.highlight : Qt.alpha(Theme.highlight, 0.35)
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: 3
            Layout.preferredHeight: 36
            visible: bar.count === 1
            radius: 1
            color: Theme.highlight
        }

        Image {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            visible: !!bar.shown && (bar.shown.thumbnail !== "" || bar.shown.webxdcIcon !== "")
            source: bar.shown ? bar.shown.thumbnail || bar.shown.webxdcIcon : ""
            sourceSize: Qt.size(72, 72)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        Rectangle {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            visible: !!bar.shown && bar.shown.viewType === "Webxdc" && bar.shown.webxdcIcon === ""
            radius: 6
            color: Theme.highlight

            Icon {
                anchors.centerIn: parent
                width: 22
                height: 22
                color: "white"
                iconName: "apps"
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: bar.count > 1 ? qsTr("Pinned message %1 of %2").arg(bar.current + 1).arg(bar.count) : qsTr("Pinned message")
                color: Theme.highlight
                font.pointSize: Theme.fs(12)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: bar.shown ? bar.shown.summary : ""
                color: barHover.hovered ? Theme.highlight : Theme.text
                font.pointSize: Theme.fs(13)
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
            }
        }

        NButton {
            visible: !!bar.shown && bar.shown.viewType === "Webxdc" && Backend.webxdc.available
            text: qsTr("Start")
            onClicked: Backend.webxdc.open(bar.shownMsgId)
        }

        IconButton {
            iconName: "list"
            visible: bar.count > 1
            checked: bar.listOpen
            tip: qsTr("All pinned messages")
            onClicked: bar.listOpen = !bar.listOpen
        }

        IconButton {
            id: moreButton
            iconName: "more"
            tip: qsTr("Options")
            onClicked: {
                pinMenu.msgId = bar.shownMsgId
                pinMenu.popup(moreButton, moreButton.width - pinMenu.width, moreButton.height)
            }
        }
    }

    NMenu {
        id: pinMenu

        property int msgId

        NMenuItem {
            text: qsTr("Show in chat")
            onTriggered: bar.jumpRequested(pinMenu.msgId)
        }
        NMenuItem {
            text: qsTr("Unpin")
            visible: bar.canUnpin
            onTriggered: Backend.setPinned(pinMenu.msgId, false)
        }
    }

    Rectangle {
        id: dropdown
        visible: bar.listOpen && bar.count > 0
        x: Theme.paddingLarge
        y: bar.height
        width: bar.width - 2 * Theme.paddingLarge
        height: Math.min(list.contentHeight, 6 * 56) + 8
        radius: 6
        color: Theme.window
        border.color: Theme.separator

        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            // Newest first.
            model: bar.pinned.slice().reverse()
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: list
            }

            delegate: Rectangle {
                id: entry

                required property var modelData
                required property int index

                width: ListView.view.width
                height: 56
                radius: 4
                color: entryHover.hovered ? Theme.hover : "transparent"

                HoverHandler {
                    id: entryHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: bar.show(bar.count - 1 - entry.index)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: Theme.paddingMedium

                    Image {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        visible: source != ""
                        source: entry.modelData.thumbnail || entry.modelData.webxdcIcon
                        sourceSize: Qt.size(72, 72)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: entry.modelData.senderName
                            color: entry.modelData.senderColor
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: entry.modelData.summary
                            color: Theme.text
                            font.pointSize: Theme.fs(13)
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                        }
                    }

                    NButton {
                        visible: entry.modelData.viewType === "Webxdc" && Backend.webxdc.available
                        text: qsTr("Start")
                        onClicked: Backend.webxdc.open(entry.modelData.msgId)
                    }

                    IconButton {
                        visible: bar.canUnpin && entryHover.hovered
                        iconName: "close"
                        iconSize: 18
                        tip: qsTr("Unpin")
                        onClicked: Backend.setPinned(entry.modelData.msgId, false)
                    }
                }
            }
        }
    }
}
