import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Group / channel settings: name, topic (description) and member management.
Popup {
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
    signal userRequested(int contactId)
    signal mediaRequested
    signal avatarRequested(string path, string name)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(520, parent.width - 32)
    height: Math.min(640, parent.height - 32)
    modal: true
    focus: true
    padding: 20

    function reload() {
        members = Backend.chatMembers()
        if (adding)
            candidates = Backend.memberCandidates(searchField.text)
    }

    // Values last loaded into the fields; "dirty" means the user edited them since.
    property string loadedName
    property string loadedTopic

    function resetFields() {
        loadedName = info.name || ""
        loadedTopic = info.description || ""
        nameField.text = loadedName
        topicField.text = loadedTopic
    }

    readonly property bool dirty: nameField.text !== loadedName || topicField.text !== loadedTopic

    onOpened: {
        // Take keyboard focus so Esc closes the dialog right away.
        contentItem.forceActiveFocus()
        adding = false
        searching = false
        searchField.text = ""
        resetFields()
        reload()
    }

    Connections {
        target: Backend
        enabled: dialog.opened
        function onChatInfoChanged() {
            dialog.reload()
            if (!dialog.dirty)
                dialog.resetFields()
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
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.paddingLarge

            Item {
                Layout.preferredWidth: 56
                Layout.preferredHeight: 56

                Avatar {
                    id: groupAvatar
                    anchors.fill: parent
                    url: dialog.info.avatar || ""
                    name: dialog.info.name || ""
                    avatarColor: dialog.info.color || Theme.highlight
                }

                // Edit overlay, shown on hover when the picture can be changed.
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: dialog.canManage && avatarHover.hovered
                    color: Qt.rgba(0, 0, 0, 0.5)

                    Icon {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        iconName: "edit"
                        color: "white"
                    }
                }

                HoverHandler {
                    id: avatarHover
                    enabled: dialog.canManage || !!dialog.info.avatar
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    enabled: dialog.canManage || !!dialog.info.avatar
                    onTapped: dialog.canManage ? pictureMenu.popup() : dialog.avatarRequested(dialog.info.avatar, dialog.info.name || "")
                }

                ToolTip.visible: avatarHover.hovered
                ToolTip.text: dialog.canManage ? qsTr("Change picture") : qsTr("View picture")
                ToolTip.delay: 500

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
                    title: qsTr("Choose a group picture")
                    nameFilters: [qsTr("Images (*.png *.jpg *.jpeg *.webp *.gif)")]
                    onAccepted: urls => Backend.setChatImage(urls[0])
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: dialog.isChannel ? qsTr("Channel settings") : qsTr("Group settings")
                    color: Theme.text
                    font.pointSize: Theme.fs(18)
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }

                Text {
                    text: dialog.info.membersText || ""
                    color: Theme.buttonText
                }
            }
        }

        NTextField {
            id: nameField
            Layout.fillWidth: true
            label: qsTr("Name")
            readOnly: !dialog.canManage
        }

        // Topic: multi-line, styled like NTextField.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(Math.max(64, topicField.implicitHeight + 24), 140)
            color: Theme.base
            radius: 2

            Text {
                x: 8
                y: 5
                text: qsTr("Topic")
                font.pointSize: Theme.fs(11)
                color: topicField.activeFocus ? Theme.highlight : Theme.buttonText
            }

            ScrollView {
                anchors.fill: parent
                anchors.topMargin: 20
                anchors.bottomMargin: 2

                TextArea {
                    id: topicField
                    readOnly: !dialog.canManage
                    placeholderText: dialog.canManage ? qsTr("Describe what this chat is about") : qsTr("No topic")
                    placeholderTextColor: Theme.buttonText
                    color: Theme.text
                    selectionColor: Theme.highlight
                    selectedTextColor: Theme.highlightedText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    leftPadding: 8
                    rightPadding: 8
                    topPadding: 2
                    background: null
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: topicField.activeFocus ? 2 : 1
                color: topicField.activeFocus ? Theme.highlight : Theme.separator
            }
        }

        RowLayout {
            visible: dialog.canManage && dialog.dirty
            Layout.alignment: Qt.AlignRight
            spacing: 8

            NButton {
                text: qsTr("Revert")
                primary: false
                onClicked: dialog.resetFields()
            }

            NButton {
                text: qsTr("Save")
                enabled: nameField.text.trim() !== ""
                onClicked: {
                    Backend.updateChat(nameField.text, topicField.text)
                    dialog.resetFields()
                }
            }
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
                visible: dialog.canManage && dialog.info.isGroup
                iconName: "link"
                tip: qsTr("Invite with QR code")
                onClicked: Backend.showGroupInvite()
            }

            IconButton {
                visible: dialog.canManage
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
                text: dialog.adding ? qsTr("No contacts to add. People need to have chatted with you (or scanned your invite link) before they can be added.") : dialog.members.length > 0 ? qsTr("No members match") : qsTr("No members")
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
                visible: !!dialog.info.isGroup && !!dialog.info.selfInGroup
                text: qsTr("Leave group")
                destructive: true
                onClicked: {
                    dialog.close()
                    dialog.leaveRequested()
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
