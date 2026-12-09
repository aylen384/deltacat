import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// User info: header (picture, name, own name, last seen), bio, actions and shared chats.
ModalDialog {
    id: dialog

    property var info: ({})
    property int contactId: 0
    property bool renaming: false

    signal textRequested(string title, string text)
    signal mediaRequested(int chatId, string name)
    signal avatarRequested(string path, string name)

    preferredWidth: 520
    height: fitHeight(implicitHeight)

    function show(id) {
        contactId = id
        renaming = false
        reload()
        if (info.contactId)
            open()
    }

    function reload() {
        info = Backend.contactInfo(contactId)
    }

    function startRenaming() {
        header.nameField.text = info.localName || info.name || ""
        renaming = true
        header.nameField.forceActiveFocus()
        header.nameField.selectAll()
    }

    function saveName() {
        Backend.renameContact(contactId, header.nameField.text)
        renaming = false
        reload()
    }

    function cancelRenaming() {
        renaming = false
        dialog.contentItem.forceActiveFocus()
    }

    Connections {
        target: Backend
        enabled: dialog.opened
        function onChatInfoChanged() {
            dialog.reload()
        }
        function onChatChanged() {
            dialog.close()
        }
    }

    contentItem: ColumnLayout {
        spacing: 10

        InfoHeader {
            id: header
            title: dialog.info.name || ""
            url: dialog.info.avatar || ""
            avatarColor: dialog.info.color || Theme.highlight
            avatarEditable: false
            // A picture (not the colored initial) opens in the image viewer.
            avatarInteractive: !!dialog.info.avatar
            avatarTip: qsTr("View picture")
            online: !!dialog.info.recentlySeen
            bot: !!dialog.info.isBot
            canEdit: !dialog.info.isSelf
            editTip: qsTr("Rename contact")
            editing: dialog.renaming
            saveTip: qsTr("Save (empty resets to their own name)")
            nameField.placeholderText: dialog.info.authName || qsTr("Name")
            onAvatarTapped: dialog.avatarRequested(dialog.info.avatar, dialog.info.name || "")
            onEditRequested: dialog.startRenaming()
            onEditAccepted: dialog.saveName()
            onEditCanceled: dialog.cancelRenaming()

            Text {
                Layout.fillWidth: true
                visible: !!dialog.info.localName && !!dialog.info.authName
                text: qsTr("Calls themselves “%1”").arg(dialog.info.authName || "")
                color: Theme.buttonText
                elide: Text.ElideRight
            }

            Text {
                visible: text !== ""
                text: dialog.info.isSelf ? "" : dialog.info.recentlySeen ? qsTr("Recently seen") : dialog.info.lastSeen ? qsTr("Last seen %1").arg(dialog.info.lastSeen) : ""
                color: dialog.info.recentlySeen ? Theme.green : Theme.buttonText
            }

            Text {
                visible: !!dialog.info.isBlocked
                text: qsTr("Blocked")
                color: Theme.red
                font.weight: Font.Bold
            }
        }

        // Status / bio
        InfoTextBox {
            visible: (dialog.info.status || "") !== ""
            html: dialog.info.statusHtml || ""
        }

        RowLayout {
            visible: !dialog.info.isSelf
            Layout.alignment: Qt.AlignLeft
            Layout.fillWidth: false
            spacing: 8

            NButton {
                text: qsTr("Message")
                visible: !dialog.info.isBlocked
                onClicked: {
                    const id = dialog.contactId
                    dialog.close()
                    Backend.openContactChat(id)
                }
            }

            NButton {
                text: qsTr("Share")
                primary: false
                onClicked: {
                    const id = dialog.contactId
                    dialog.close()
                    Backend.requestShareContact(id)
                }
            }

            NButton {
                text: qsTr("Encryption")
                primary: false
                onClicked: dialog.textRequested(qsTr("Encryption info"), Backend.contactEncryptionInfo(dialog.contactId))
            }

            NButton {
                text: dialog.info.isBlocked ? qsTr("Unblock") : qsTr("Block")
                primary: false
                destructive: !dialog.info.isBlocked
                onClicked: {
                    Backend.setContactBlocked(dialog.contactId, !dialog.info.isBlocked)
                    dialog.reload()
                }
            }
        }

        // Apps & media of the 1:1 chat
        Item {
            visible: !!dialog.info.dmChatId
            Layout.fillWidth: true
            Layout.topMargin: 6
            implicitHeight: 48

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: mediaHover.hovered ? Theme.hover : "transparent"
            }

            HoverHandler {
                id: mediaHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: dialog.mediaRequested(dialog.info.dmChatId, dialog.info.name || "")
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 4
                spacing: Theme.paddingMedium

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: Theme.alternateBase

                    Icon {
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        iconName: "apps"
                        color: Theme.text
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Apps & media")
                    color: Theme.text
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }
        }

        Text {
            visible: (dialog.info.commonGroups || []).length > 0
            Layout.topMargin: 6
            text: qsTr("Chats in common")
            color: Theme.text
            font.weight: Font.Bold
        }

        ListView {
            id: groupList
            visible: count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 4 * 48)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: dialog.info.commonGroups || []
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: groupList
            }

            delegate: ContactRow {
                required property var modelData

                avatar: modelData.avatar
                name: modelData.name
                avatarColor: modelData.color
                onClicked: {
                    dialog.close()
                    if (Backend.showArchived)
                        Backend.setShowArchived(false)
                    Backend.selectChat(modelData.chatId)
                }
            }
        }

        NButton {
            Layout.alignment: Qt.AlignRight
            text: qsTr("Close")
            onClicked: dialog.close()
        }
    }
}
