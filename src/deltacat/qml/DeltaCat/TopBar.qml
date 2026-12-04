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

    // Clicking the avatar/title opens group settings, or the user info in a 1:1 chat.
    readonly property bool clickable: !!info.isMulti || !!info.contactId
    readonly property bool canCall: !!info.contactId && !!info.canSend && Backend.calls.available && !Backend.calls.active

    function openDetails() {
        if (info.isMulti)
            membersRequested()
        else if (info.contactId)
            userRequested(info.contactId)
    }

    readonly property var info: Backend.chatInfo

    // Content plus the separator line drawn at the bottom, so it lines up with the
    // profile header (which has its separator below it).
    implicitHeight: Theme.topBarHeight + 1
    color: Theme.window

    // Clickable area: the whole bar height, from the left edge up to the menu button.
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // Leave the menu button (and a little gap) out.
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
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.separator
    }

    NMenu {
        id: chatMenu

        NMenuItem {
            text: root.info.isMulti ? (root.info.type === "OutBroadcast" || root.info.type === "InBroadcast" ? qsTr("Channel settings") : qsTr("Group settings")) : qsTr("Contact info")
            visible: root.clickable
            onTriggered: root.openDetails()
        }

        NMenuItem {
            text: qsTr("Apps & media")
            onTriggered: root.mediaRequested()
        }

        NMenuItem {
            text: qsTr("Invite with QR code")
            visible: !!root.info.isGroup && !!root.info.selfInGroup && !!root.info.isEncrypted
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
            text: qsTr("Leave group")
            destructive: true
            visible: !!root.info.isGroup && !!root.info.selfInGroup
            onTriggered: root.leaveGroupRequested()
        }
        NMenuItem {
            text: qsTr("Delete chat")
            destructive: true
            onTriggered: root.deleteChatRequested()
        }
    }
}
