import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    signal encryptionInfoRequested
    signal deleteChatRequested
    signal leaveGroupRequested
    signal membersRequested
    signal userRequested(int contactId)
    signal searchRequested
    signal mediaRequested

    readonly property var info: Backend.chatInfo
    // Clicking the bar opens group settings, or the user info in a 1:1 chat.
    readonly property bool clickable: !!info.isMulti || !!info.contactId
    readonly property bool canCall: !!info.contactId && !!info.canSend && Backend.calls.available && !Backend.calls.active

    function openDetails() {
        if (info.isMulti)
            membersRequested()
        else if (info.contactId)
            userRequested(info.contactId)
    }

    // Plus the separator, to line up with the profile header.
    implicitHeight: Theme.topBarHeight + 1
    color: Theme.window

    // Clickable area: all but the menu button (and a little gap).
    Item {
        anchors.fill: parent
        anchors.rightMargin: Theme.paddingMedium + menuButton.width + Theme.paddingSmall

        HoverHandler {
            cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        }

        TapHandler {
            onTapped: root.openDetails()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.paddingLarge
        anchors.rightMargin: Theme.paddingMedium
        spacing: Theme.paddingMedium + 4

        Avatar {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            url: root.info.avatar || ""
            name: root.info.name || ""
            avatarColor: root.info.color || Theme.highlight
            showOnline: !!root.info.recentlySeen
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: root.info.name || ""
                color: Theme.text
                font.pointSize: Theme.fs(15)
                font.weight: Font.Bold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.info.subtitle || ""
                color: Theme.buttonText
                font.pointSize: Theme.fs(12)
                elide: Text.ElideRight
            }
        }

        IconButton {
            iconName: "search"
            tip: qsTr("Search in chat (Ctrl+F)")
            onClicked: root.searchRequested()
        }

        IconButton {
            iconName: "apps"
            tip: qsTr("Apps & media")
            onClicked: root.mediaRequested()
        }

        // Calls (1:1 chats)
        IconButton {
            visible: root.canCall
            iconName: "call"
            tip: qsTr("Voice call")
            onClicked: Backend.calls.startCall(false)
        }

        IconButton {
            visible: root.canCall
            iconName: "video"
            tip: qsTr("Video call")
            onClicked: Backend.calls.startCall(true)
        }

        IconButton {
            id: menuButton
            iconName: "more"
            onClicked: chatMenu.popup(menuButton, menuButton.width - chatMenu.width, menuButton.height)
        }
    }

    Rectangle {
        width: parent.width
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.separator
    }

    NMenu {
        id: chatMenu

        NMenuItem {
            text: !root.info.isMulti ? qsTr("Contact info") : root.info.isChannel ? qsTr("Channel settings") : qsTr("Group settings")
            visible: root.clickable
            onTriggered: root.openDetails()
        }
        NMenuItem {
            text: qsTr("Apps & media")
            onTriggered: root.mediaRequested()
        }
        NMenuItem {
            text: qsTr("Invite with QR code")
            visible: !!root.info.canInvite
            onTriggered: Backend.showGroupInvite()
        }
        NMenuItem {
            text: root.info.isPinned ? qsTr("Unpin") : qsTr("Pin")
            onTriggered: Backend.setVisibility(Backend.currentChatId, root.info.isPinned ? "Normal" : "Pinned")
        }
        NMenuItem {
            text: root.info.isMuted ? qsTr("Unmute") : qsTr("Mute")
            onTriggered: Backend.setMuted(Backend.currentChatId, !root.info.isMuted)
        }
        NMenuItem {
            text: root.info.isArchived ? qsTr("Unarchive") : qsTr("Archive")
            onTriggered: Backend.setVisibility(Backend.currentChatId, root.info.isArchived ? "Normal" : "Archived")
        }
        NMenuItem {
            text: qsTr("Encryption info")
            onTriggered: root.encryptionInfoRequested()
        }
        MenuSeparator {}
        NMenuItem {
            text: root.info.isChannel ? qsTr("Leave channel") : qsTr("Leave group")
            destructive: true
            visible: !!root.info.canLeave
            onTriggered: root.leaveGroupRequested()
        }
        NMenuItem {
            text: root.info.deleteKind === "channel" ? qsTr("Delete channel") : root.info.deleteKind === "leave" ? qsTr("Delete and leave chat") : qsTr("Delete chat")
            destructive: true
            onTriggered: root.deleteChatRequested()
        }
    }
}
