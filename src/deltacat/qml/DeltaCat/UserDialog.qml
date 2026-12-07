import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// User info: avatar, name, status, last seen, shared groups and actions.
Popup {
    id: dialog

    property var info: ({})
    property int contactId: 0
    property bool renaming: false

    signal textRequested(string title, string text)
    signal mediaRequested(int chatId, string name)
    signal avatarRequested(string path, string name)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(440, parent.width - 32)
    height: Math.min(implicitHeight, parent.height - 32)
    modal: true
    // Take keyboard focus so Esc closes the dialog right away.
    onOpened: contentItem.forceActiveFocus()
    focus: true
    padding: 20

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

    background: Rectangle {
        color: Theme.window
        radius: 6
        border.color: Theme.separator
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.5)
    }

    contentItem: ColumnLayout {
        spacing: 10

        Avatar {
            id: contactAvatar
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 96
            Layout.preferredHeight: 96
            url: dialog.info.avatar || ""
            name: dialog.info.name || ""
            avatarColor: dialog.info.color || Theme.highlight

            // A picture (not the colored initial) opens in the image viewer.
            HoverHandler {
                id: contactAvatarHover
                enabled: contactAvatar.url !== ""
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                enabled: contactAvatar.url !== ""
                onTapped: dialog.avatarRequested(contactAvatar.url, contactAvatar.name)
            }

            ToolTip.visible: contactAvatarHover.hovered
            ToolTip.text: qsTr("View picture")
            ToolTip.delay: 500

            Rectangle {
                visible: !!dialog.info.recentlySeen
                width: 20
                height: 20
                radius: 10
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 4
                color: Theme.green
                border.width: 3
                border.color: Theme.window
            }
        }

        // Name, or the rename field
        RowLayout {
            visible: !dialog.renaming
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: false
            spacing: 6

            Text {
                Layout.maximumWidth: dialog.availableWidth - 40
                text: dialog.info.name || ""
                color: Theme.text
                font.pointSize: Theme.fs(18)
                font.weight: Font.Bold
                elide: Text.ElideRight
            }

            Rectangle {
                visible: !!dialog.info.isBot
                implicitWidth: botLabel.implicitWidth + 10
                implicitHeight: botLabel.implicitHeight + 4
                radius: 3
                color: Qt.alpha(Theme.highlight, 0.25)

                Text {
                    id: botLabel
                    anchors.centerIn: parent
                    text: qsTr("Bot")
                    color: Theme.text
                    font.pointSize: Theme.fs(11)
                    font.weight: Font.Bold
                }
            }

            IconButton {
                visible: !dialog.info.isSelf
                iconName: "edit"
                iconSize: 16
                tip: qsTr("Rename contact")
                onClicked: {
                    renameField.text = dialog.info.localName || dialog.info.name || ""
                    dialog.renaming = true
                    renameField.forceActiveFocus()
                    renameField.selectAll()
                }
            }
        }

        RowLayout {
            visible: dialog.renaming
            Layout.fillWidth: true
            spacing: 6

            NTextField {
                id: renameField
                Layout.fillWidth: true
                placeholderText: dialog.info.authName || qsTr("Name")
                onAccepted: saveName.clicked()
                Keys.onEscapePressed: dialog.renaming = false
            }

            IconButton {
                id: saveName
                iconName: "check"
                tip: qsTr("Save (empty resets to their own name)")
                onClicked: {
                    Backend.renameContact(dialog.contactId, renameField.text)
                    dialog.renaming = false
                    dialog.reload()
                }
            }

            IconButton {
                iconName: "close"
                tip: qsTr("Cancel")
                onClicked: dialog.renaming = false
            }
        }

        Text {
            visible: !!dialog.info.localName && !!dialog.info.authName
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Calls themselves “%1”").arg(dialog.info.authName || "")
            color: Theme.buttonText
            font.pointSize: Theme.fs(12)
        }

        Text {
            visible: text !== ""
            Layout.alignment: Qt.AlignHCenter
            text: dialog.info.isSelf ? "" : dialog.info.recentlySeen ? qsTr("Recently seen") : dialog.info.lastSeen ? qsTr("Last seen %1").arg(dialog.info.lastSeen) : ""
            color: dialog.info.recentlySeen ? Theme.green : Theme.buttonText
            font.pointSize: Theme.fs(12)
        }

        Text {
            visible: !!dialog.info.isBlocked
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Blocked")
            color: Theme.red
            font.weight: Font.Bold
        }

        // Status / bio
        Rectangle {
            visible: (dialog.info.status || "") !== ""
            Layout.fillWidth: true
            implicitHeight: statusText.implicitHeight + 16
            radius: 4
            color: Theme.base

            TextEdit {
                id: statusText
                x: 8
                y: 8
                width: parent.width - 16
                text: dialog.info.status || ""
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: Theme.text
                selectionColor: Theme.highlight
                textFormat: TextEdit.PlainText
            }
        }

        RowLayout {
            visible: !dialog.info.isSelf
            Layout.alignment: Qt.AlignHCenter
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
