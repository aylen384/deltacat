import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Group / channel info: header (picture, name, member count), topic and member management.
ModalDialog {
    id: dialog

    readonly property var info: Backend.chatInfo
    readonly property bool canManage: !!info.canManage
    readonly property bool isChannel: info.type === "OutBroadcast" || info.type === "InBroadcast"
    property var members: []
    property var candidates: []
    property bool adding: false
    // Filtering the member list by name.
    property bool searching: false
    readonly property var shownMembers: {
        const q = searchField.text.trim().toLowerCase()
        if (!searching || !q)
            return members
        return members.filter(m => m.name.toLowerCase().includes(q))
    }

    signal leaveRequested
    signal deleteRequested
    signal userRequested(int contactId)
    signal mediaRequested
    signal avatarRequested(string path, string name)

    preferredWidth: 520
    height: fitHeight(640)

    function reload() {
        members = Backend.chatMembers()
        if (adding)
            candidates = Backend.memberCandidates(searchField.text)
    }

    // Name and topic are being edited.
    property bool editing: false

    function startEditing() {
        header.nameField.text = info.name || ""
        topicField.text = info.description || ""
        editing = true
        header.nameField.forceActiveFocus()
    }

    function save() {
        if (header.nameField.text.trim() === "")
            return
        Backend.updateChat(header.nameField.text, topicField.text)
        editing = false
    }

    function cancelEditing() {
        editing = false
        dialog.contentItem.forceActiveFocus()
    }

    onOpened: {
        adding = false
        searching = false
        editing = false
        searchField.text = ""
        reload()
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
        spacing: 12

        InfoHeader {
            id: header
            title: dialog.info.name || ""
            url: dialog.info.avatar || ""
            avatarColor: dialog.info.color || Theme.highlight
            avatarEditable: dialog.canManage
            avatarInteractive: dialog.canManage || !!dialog.info.avatar
            avatarTip: dialog.canManage ? qsTr("Change picture") : qsTr("View picture")
            canEdit: dialog.canManage
            editTip: dialog.isChannel ? qsTr("Edit channel name and topic") : qsTr("Edit group name and topic")
            editing: dialog.editing
            canSave: header.nameField.text.trim() !== ""
            onAvatarTapped: dialog.canManage ? pictureMenu.popup() : dialog.avatarRequested(dialog.info.avatar, dialog.info.name || "")
            onEditRequested: dialog.startEditing()
            onEditAccepted: dialog.save()
            onEditCanceled: dialog.cancelEditing()

            Text {
                text: dialog.info.membersText || ""
                color: Theme.buttonText
            }

            NMenu {
                id: pictureMenu

                NMenuItem {
                    text: qsTr("View picture")
                    enabled: !!dialog.info.avatar
                    onTriggered: dialog.avatarRequested(dialog.info.avatar, dialog.info.name || "")
                }
                NMenuItem {
                    text: qsTr("Choose picture…")
                    onTriggered: pictureDialog.open()
                }
                NMenuItem {
                    text: qsTr("Remove picture")
                    enabled: !!dialog.info.avatar
                    onTriggered: Backend.setChatImage("")
                }
            }

            NFileDialog {
                id: pictureDialog
                title: dialog.isChannel ? qsTr("Choose a channel picture") : qsTr("Choose a group picture")
                nameFilters: [qsTr("Images (*.png *.jpg *.jpeg *.webp *.gif)")]
                onAccepted: urls => Backend.setChatImage(urls[0])
            }
        }

        InfoTextBox {
            visible: !dialog.editing
            html: dialog.info.descriptionHtml || ""
            placeholderText: qsTr("No topic")
        }

        LabeledTextArea {
            id: topicField
            visible: dialog.editing
            label: qsTr("Topic")
            placeholderText: qsTr("Describe what this chat is about")
            Keys.onEscapePressed: dialog.cancelEditing()
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.separator
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: dialog.adding ? qsTr("Add members") : dialog.isChannel ? qsTr("Recipients") : qsTr("Members")
                color: Theme.text
                font.weight: Font.Bold
            }

            IconButton {
                visible: !dialog.adding
                iconName: dialog.searching ? "close" : "search"
                tip: dialog.searching ? qsTr("Stop searching") : dialog.isChannel ? qsTr("Search recipients") : qsTr("Search members")
                onClicked: {
                    dialog.searching = !dialog.searching
                    searchField.text = ""
                    if (dialog.searching)
                        searchField.forceActiveFocus()
                }
            }

            IconButton {
                visible: !!dialog.info.canInvite
                iconName: "link"
                tip: qsTr("Invite with QR code")
                onClicked: Backend.showGroupInvite()
            }

            IconButton {
                // Channel recipients can only join via the invite link.
                visible: dialog.canManage && !dialog.isChannel
                iconName: dialog.adding ? "close" : "personAdd"
                tip: dialog.adding ? qsTr("Done adding") : qsTr("Add members")
                onClicked: {
                    dialog.adding = !dialog.adding
                    dialog.searching = false
                    searchField.text = ""
                    dialog.reload()
                    if (dialog.adding)
                        searchField.forceActiveFocus()
                }
            }
        }

        NTextField {
            id: searchField
            visible: dialog.adding || dialog.searching
            Layout.fillWidth: true
            placeholderText: dialog.adding ? qsTr("Search contacts…") : qsTr("Search by name…")
            onTextChanged: if (dialog.adding) dialog.candidates = Backend.memberCandidates(text)
            // Esc first ends the member search, then closes the dialog.
            Keys.onEscapePressed: event => {
                if (dialog.searching) {
                    dialog.searching = false
                    text = ""
                    dialog.contentItem.forceActiveFocus()
                } else {
                    event.accepted = false
                }
            }
        }

        ListView {
            id: memberList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 96
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: dialog.adding ? dialog.candidates : dialog.shownMembers
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: memberList
            }

            delegate: ContactRow {
                id: memberRow

                required property var modelData

                avatar: modelData.avatar
                name: modelData.isSelf ? qsTr("%1 (you)").arg(modelData.name) : modelData.name
                avatarColor: modelData.color
                onClicked: dialog.userRequested(modelData.contactId)

                IconButton {
                    visible: dialog.canManage && !memberRow.modelData.isSelf
                    iconName: dialog.adding ? "add" : "close"
                    tip: dialog.adding ? qsTr("Add to chat") : qsTr("Remove from chat")
                    onClicked: dialog.adding ? Backend.addMember(memberRow.modelData.contactId) : Backend.removeMember(memberRow.modelData.contactId)
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: memberList.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Theme.buttonText
                text: dialog.adding ? qsTr("No contacts to add. People need to have chatted with you (or scanned your invite link) before they can be added.")
                    : dialog.members.length > 0 ? qsTr("No members match")
                    : dialog.isChannel && dialog.canManage ? qsTr("No recipients yet. Share the channel's invite link to let people join.")
                    : qsTr("No members")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NButton {
                text: qsTr("Apps & media")
                primary: false
                onClicked: dialog.mediaRequested()
            }

            NButton {
                visible: !!dialog.info.canLeave
                text: dialog.isChannel ? qsTr("Leave channel") : qsTr("Leave group")
                destructive: true
                onClicked: {
                    dialog.close()
                    dialog.leaveRequested()
                }
            }

            NButton {
                visible: dialog.info.deleteKind === "channel"
                text: qsTr("Delete channel")
                destructive: true
                onClicked: {
                    dialog.close()
                    dialog.deleteRequested()
                }
            }

            Item {
                Layout.fillWidth: true
            }

            NButton {
                text: qsTr("Close")
                onClicked: dialog.close()
            }
        }
    }
}
