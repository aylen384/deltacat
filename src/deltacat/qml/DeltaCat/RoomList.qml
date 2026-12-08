import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    signal startChatRequested
    signal createGroupRequested
    signal createChannelRequested
    signal removeAccountRequested
    signal deleteChatRequested(int chatId, string kind)
    signal searchRequested
    signal qrRequested
    signal settingsRequested
    signal profileRequested
    signal allMediaRequested

    color: Theme.window

    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.separator
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Own profile; clicking it opens the profile settings.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.topBarHeight
            color: profileHover.hovered ? Theme.hover : Theme.window

            Item {
                anchors.fill: parent
                // Without the menu button.
                anchors.rightMargin: Theme.paddingMedium + profileButton.width + Theme.paddingSmall

                HoverHandler {
                    id: profileHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: root.profileRequested()
                }

                ToolTip.visible: profileHover.hovered
                ToolTip.delay: 600
                ToolTip.text: qsTr("Edit profile")
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.paddingLarge
                anchors.rightMargin: Theme.paddingMedium
                spacing: Theme.paddingMedium + 4

                Item {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34

                    Avatar {
                        anchors.fill: parent
                        url: Backend.selfInfo.avatar || ""
                        name: Backend.selfInfo.name || ""
                        avatarColor: Backend.selfInfo.color || Theme.highlight
                    }

                    Rectangle {
                        width: 12
                        height: 12
                        radius: 6
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        border.width: 2
                        border.color: Theme.window
                        color: Backend.connectivity >= 4000 ? Theme.green : Backend.connectivity >= 2000 ? Theme.orange : Theme.red
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: Backend.selfInfo.name || ""
                        color: Theme.text
                        font.pointSize: Theme.fs(15)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Backend.connectivity >= 4000 ? qsTr("Connected") : Backend.connectivity >= 3000 ? qsTr("Updating…") : Backend.connectivity >= 2000 ? qsTr("Connecting…") : qsTr("Not connected")
                        color: Theme.buttonText
                        font.pointSize: Theme.fs(12)
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    id: profileButton
                    iconName: "more"
                    onClicked: profileMenu.popup(profileButton, 0, profileButton.height)
                }
            }

            NMenu {
                id: profileMenu

                NMenuItem {
                    text: qsTr("Settings")
                    onTriggered: root.settingsRequested()
                }
                NMenuItem {
                    text: qsTr("Show my invite code")
                    onTriggered: Backend.showMyInvite()
                }
                NMenuItem {
                    text: Theme.dark ? qsTr("Use light theme") : qsTr("Use dark theme")
                    onTriggered: Theme.dark = !Theme.dark
                }
                MenuSeparator {}
                NMenuItem {
                    text: qsTr("Remove profile from device")
                    destructive: true
                    onTriggered: root.removeAccountRequested()
                }
                NMenuItem {
                    text: qsTr("Quit")
                    onTriggered: Qt.quit()
                }
            }
        }

        Separator {}

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: Backend.showArchived
            color: Theme.window

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.paddingMedium
                spacing: Theme.paddingMedium

                IconButton {
                    iconName: "back"
                    tip: qsTr("Back to chats")
                    onClicked: Backend.setShowArchived(false)
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Archived chats")
                    color: Theme.text
                    font.weight: Font.DemiBold
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: Backend.chats
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: list
            }

            // Keep the selected chat visible (e.g. Ctrl+PgUp/PgDown).
            Connections {
                target: Backend
                function onChatChanged() {
                    const i = Backend.chats.indexOf("chatId", Backend.currentChatId)
                    if (i >= 0)
                        list.positionViewAtIndex(i, ListView.Contain)
                }
            }

            delegate: RoomDelegate {
                onContextMenuRequested: (chatId, muted, pinned, deleteKind) => {
                    roomMenu.chatId = chatId
                    roomMenu.muted = muted
                    roomMenu.pinned = pinned
                    roomMenu.deleteKind = deleteKind
                    roomMenu.popup()
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("No chats yet.\nStart one with the + button below.")
                color: Theme.buttonText
            }
        }

        NMenu {
            id: roomMenu

            property int chatId
            property bool muted
            property bool pinned
            property string deleteKind

            NMenuItem {
                text: roomMenu.pinned ? qsTr("Unpin") : qsTr("Pin")
                onTriggered: Backend.setVisibility(roomMenu.chatId, roomMenu.pinned ? "Normal" : "Pinned")
            }
            NMenuItem {
                text: roomMenu.muted ? qsTr("Unmute") : qsTr("Mute")
                onTriggered: Backend.setMuted(roomMenu.chatId, !roomMenu.muted)
            }
            NMenuItem {
                text: Backend.showArchived ? qsTr("Unarchive") : qsTr("Archive")
                onTriggered: Backend.setVisibility(roomMenu.chatId, Backend.showArchived ? "Normal" : "Archived")
            }
            MenuSeparator {}
            NMenuItem {
                text: roomMenu.deleteKind === "channel" ? qsTr("Delete channel") : roomMenu.deleteKind === "leave" ? qsTr("Delete and leave chat") : qsTr("Delete chat")
                destructive: true
                onTriggered: root.deleteChatRequested(roomMenu.chatId, roomMenu.deleteKind)
            }
        }

        Separator {}

        // Footer, as high as the message input bar next to it.
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.bottomBarHeight
            Layout.leftMargin: Theme.paddingMedium
            Layout.rightMargin: Theme.paddingMedium

            IconButton {
                id: addButton
                iconName: "add"
                tip: qsTr("Start a new chat")
                onClicked: addMenu.popup(addButton, 0, -addMenu.implicitHeight)
            }

            IconButton {
                iconName: "search"
                tip: qsTr("Search chats (Ctrl+K)")
                onClicked: root.searchRequested()
            }

            IconButton {
                iconName: "qr"
                tip: qsTr("QR code: show your invite or scan one")
                onClicked: root.qrRequested()
            }

            IconButton {
                iconName: "apps"
                tip: qsTr("Apps & media of all chats")
                onClicked: root.allMediaRequested()
            }

            Item {
                Layout.fillWidth: true
            }

            IconButton {
                iconName: "archive"
                checkable: true
                checked: Backend.showArchived
                tip: qsTr("Archived chats")
                onClicked: Backend.setShowArchived(!Backend.showArchived)
            }
        }

        NMenu {
            id: addMenu

            NMenuItem {
                text: qsTr("Start new chat")
                onTriggered: root.startChatRequested()
            }
            NMenuItem {
                text: qsTr("Create new group")
                onTriggered: root.createGroupRequested()
            }
            NMenuItem {
                text: qsTr("Create new channel")
                onTriggered: root.createChannelRequested()
            }
            NMenuItem {
                text: qsTr("Show my invite code")
                onTriggered: Backend.showMyInvite()
            }
        }
    }
}
