import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: tl

    property int highlightedMsgId: 0
    property int menuMsgId: 0
    // The search match shown in the timeline (stays highlighted while searching).
    readonly property int searchMsgId: searchBar.visible ? searchBar.currentMsgId : 0
    property int pendingScrollMsgId: 0

    signal textDialogRequested(string title, string text)
    signal confirmRequested(string title, string text, string action, var callback, bool destructive)

    color: Theme.window

    // Scroll to a message of the current chat (loading older messages if needed).
    function scrollToMessage(msgId, highlight = true) {
        if (!Backend.revealMessage(msgId)) {
            Backend.showNotice(qsTr("The message is not available any more"))
            return
        }
        messageView.stick = false
        pendingScrollMsgId = msgId
        scrollTimer.passes = 0
        scrollTimer.restart()
        if (highlight) {
            highlightedMsgId = msgId
            highlightTimer.restart()
        }
    }

    // Open a chat (any chat of this profile) at a message.
    function showMessage(chatId, msgId) {
        if (chatId !== Backend.currentChatId)
            Backend.openChat(chatId)
        if (Backend.currentChatId === chatId)
            scrollToMessage(msgId)
    }

    // Ask where to save a message's file, or (msgId 0) a copy of the local file `path`,
    // e.g. an avatar.
    function saveFile(msgId, fileName, path = "") {
        saveDialog.msgId = msgId
        saveDialog.sourcePath = path
        saveDialog.currentName = fileName
        saveDialog.open()
    }

    function openMedia(chatId, name) {
        mediaDialog.show(chatId, name)
    }

    function openMessageMenu(delegate, anchorItem) {
        messageMenu.msg = delegate
        menuMsgId = delegate.msgId
        if (anchorItem)
            messageMenu.popup(anchorItem, anchorItem.width - messageMenu.width, anchorItem.height)
        else
            messageMenu.popup()
    }

    function openReactionPicker(msgId, anchorItem) {
        menuMsgId = msgId
        picker.openFor(anchorItem, emoji => Backend.react(msgId, emoji), true)
    }

    function openMessageInfo(msgId) {
        messageInfoDialog.show(msgId)
    }

    function openUserInfo(contactId) {
        userDialog.show(contactId)
    }

    // A contact shared in a message (vCard): add them and open the chat with them.
    function startVcardChat(msgId, name) {
        tl.confirmRequested(qsTr("Chat with %1?").arg(name || qsTr("this contact")), qsTr("The contact is added to your contacts and the chat with them is opened."), qsTr("Start chat"), () => Backend.openVcardChat(msgId), false)
    }

    function openGroupDialog() {
        groupDialog.open()
    }

    // Images of `chatId` (0: all chats; default: the current chat) can be stepped through.
    function openImage(url, chatId, msgId) {
        const id = chatId === undefined ? Backend.currentChatId : chatId
        imageViewer.show(url, Backend.chatImages(id), id === 0, msgId)
    }

    // A contact's or group's picture (file path), captioned with its name.
    function openAvatar(path, name) {
        const url = Backend.fileUrl(path)
        if (!url)
            return
        // Saved as "<name>.<ext>" rather than under the blob's hash name.
        const ext = (path.match(/\.[A-Za-z0-9]+$/) || [".png"])[0]
        const base = (name || "").replace(/[\/\\:*?"<>|\x00-\x1f]/g, "_").trim() || qsTr("picture")
        imageViewer.show(url, [{ file: url, postedBy: name, path: path, fileName: base + ext }], false, 0)
    }

    // The shared audio player (null until something was played).
    readonly property var audio: audioLoader.item

    function toggleAudio(msgId, url) {
        audioLoader.active = true
        audioLoader.item.toggle(msgId, url)
    }

    function seekAudio(msgId, url, ms) {
        audioLoader.active = true
        audioLoader.item.seek(msgId, url, ms)
    }

    Loader {
        id: audioLoader
        active: false
        source: "AudioPlayer.qml"
    }

    function replyTo(msgId) {
        Backend.replyTo(msgId)
        composer.focusInput()
    }

    Timer {
        id: highlightTimer
        interval: 1500
        onTriggered: tl.highlightedMsgId = 0
    }

    // Positions after the view has handled model changes (and once more after the
    // delegates around the target got their real heights).
    Timer {
        id: scrollTimer

        property int passes: 0

        interval: passes === 0 ? 0 : 60
        onTriggered: {
            const i = Backend.messages.indexOf("msgId", tl.pendingScrollMsgId)
            if (i < 0)
                return
            messageView.stick = false
            messageView.positionViewAtIndex(i, ListView.Center)
            if (++passes < 2)
                restart()
        }
    }

    Connections {
        target: Backend
        function onMessageRequested(chatId, msgId) {
            tl.showMessage(chatId, msgId)
        }
        function onChatChanged() {
            if (tl.audio)
                tl.audio.stop()
        }
    }

    Shortcut {
        sequences: [StandardKey.Find]
        enabled: Backend.currentChatId !== 0
        onActivated: searchBar.open()
    }

    // Shown when no chat is open.
    Column {
        anchors.centerIn: parent
        visible: Backend.currentChatId === 0
        spacing: Theme.paddingLarge

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "deltacat.svg"
            width: 128
            height: 128
            sourceSize: Qt.size(256, 256)
            opacity: 0.6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("No chat selected")
            color: Theme.text
            font.pointSize: Theme.fs(20)
            font.weight: Font.DemiBold
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Select a chat on the left or start a new one.")
            color: Theme.buttonText
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: Backend.currentChatId !== 0
        spacing: 0

        TopBar {
            Layout.fillWidth: true
            onEncryptionInfoRequested: tl.textDialogRequested(qsTr("Encryption info"), Backend.encryptionInfo())
            onDeleteChatRequested: {
                const chatId = Backend.currentChatId
                tl.confirmRequested(qsTr("Delete chat"), qsTr("Delete this chat and all its messages from this device? Groups and channels are left first, so the others see you're gone."), qsTr("Delete"), () => Backend.deleteChat(chatId), true)
            }
            onMembersRequested: groupDialog.open()
            onUserRequested: contactId => userDialog.show(contactId)
            onLeaveGroupRequested: tl.confirmRequested(qsTr("Leave group"), qsTr("Leave this group? You won't receive its messages any more."), qsTr("Leave"), () => Backend.leaveGroup(), true)
            onSearchRequested: searchBar.visible ? searchBar.close() : searchBar.open()
            onMediaRequested: tl.openMedia(Backend.currentChatId, Backend.chatInfo.name)
        }

        PinnedBar {
            Layout.fillWidth: true
            onJumpRequested: msgId => tl.scrollToMessage(msgId)
        }

        ChatSearchBar {
            id: searchBar
            Layout.fillWidth: true
            onJumpRequested: msgId => tl.scrollToMessage(msgId, false)
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.timeline

            ListView {
                id: messageView
                objectName: "messageView"
                anchors.fill: parent
                clip: true
                model: Backend.messages
                verticalLayoutDirection: ListView.BottomToTop
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 800
                reuseItems: false
                ScrollBar.vertical: ScrollBar {
                    onPressedChanged: messageView.stick = !pressed && messageView.atYEnd
                }

                // Stay at the newest message while the user hasn't scrolled away.
                property bool stick: true

                function scrollToEnd() {
                    stick = true
                    positionViewAtBeginning()
                }

                WheelScroll {
                    flickable: messageView
                    onScrollStarted: messageView.stick = false
                    onScrolled: messageView.stick = messageView.atYEnd
                }

                onMovementStarted: stick = false
                onMovementEnded: stick = atYEnd
                onHeightChanged: if (stick) Qt.callLater(scrollToEnd)
                onCountChanged: if (stick) Qt.callLater(scrollToEnd)
                onContentHeightChanged: if (stick) Qt.callLater(scrollToEnd)

                Connections {
                    target: Backend
                    function onChatChanged() {
                        messageView.stick = true
                    }
                }

                header: Item {
                    height: 10
                }

                footer: Item {
                    width: ListView.view.width
                    height: 48

                    BusyIndicator {
                        anchors.centerIn: parent
                        visible: Backend.messages.hasMore
                        running: visible
                        height: 32
                        width: 32
                    }
                }

                delegate: MessageDelegate {
                    timeline: tl
                }
            }

            Rectangle {
                id: jumpButton
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Theme.paddingLarge
                width: 40
                height: 40
                radius: 20
                color: Theme.highlight
                visible: !messageView.atYEnd && messageView.count > 0
                opacity: jumpHover.hovered ? 1 : 0.85

                Icon {
                    anchors.centerIn: parent
                    iconName: "down"
                    width: 26
                    height: 26
                    color: "white"
                }

                HoverHandler {
                    id: jumpHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: messageView.scrollToEnd()
                }
            }

            DropArea {
                id: dropArea
                anchors.fill: parent
                enabled: !!Backend.chatInfo.canSend
                onDropped: drop => {
                    for (const url of drop.urls)
                        Backend.sendFile(url.toString())
                    drop.accept()
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: dropArea.containsDrag
                color: Qt.alpha(Theme.highlight, 0.15)
                border.color: Theme.highlight
                border.width: 2

                Text {
                    anchors.centerIn: parent
                    text: qsTr("Drop to send")
                    color: Theme.text
                    font.pointSize: Theme.fs(20)
                    font.weight: Font.DemiBold
                }
            }
        }

        // Contact request, shown instead of the composer (like nheko's invite bar).
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: requestColumn.implicitHeight + 32
            visible: !!Backend.chatInfo.isContactRequest
            color: Theme.window

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
            }

            Column {
                id: requestColumn
                anchors.centerIn: parent
                spacing: Theme.paddingMedium + 4

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("%1 wants to chat with you").arg(Backend.chatInfo.name || "")
                    color: Theme.text
                    font.weight: Font.DemiBold
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.paddingMedium

                    NButton {
                        text: qsTr("Accept")
                        onClicked: Backend.acceptChat()
                    }

                    NButton {
                        text: qsTr("Block")
                        destructive: true
                        onClicked: Backend.blockChat()
                    }

                    NButton {
                        text: qsTr("Delete")
                        primary: false
                        onClicked: Backend.deleteChat(Backend.currentChatId)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            visible: !Backend.chatInfo.isContactRequest && !Backend.chatInfo.canSend
            color: Theme.window

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
            }

            Text {
                anchors.centerIn: parent
                text: Backend.chatInfo.isDeviceChat ? qsTr("This chat contains messages from your device.") : qsTr("You can't send messages in this chat.")
                color: Theme.buttonText
            }
        }

        Composer {
            id: composer
            Layout.fillWidth: true
            visible: !Backend.chatInfo.isContactRequest && !!Backend.chatInfo.canSend
            emojiPicker: picker
            onSent: messageView.scrollToEnd()
        }
    }

    EmojiPicker {
        id: picker
        onClosed: tl.menuMsgId = 0
    }

    ImageViewer {
        id: imageViewer
        onSaveRequested: (msgId, fileName, path) => tl.saveFile(msgId, fileName, path)
    }

    MessageInfoDialog {
        id: messageInfoDialog
        onUserRequested: contactId => userDialog.show(contactId)
    }

    UserDialog {
        id: userDialog
        onTextRequested: (title, text) => tl.textDialogRequested(title, text)
        onMediaRequested: (chatId, name) => tl.openMedia(chatId, name)
        onAvatarRequested: (path, name) => tl.openAvatar(path, name)
    }

    GroupDialog {
        id: groupDialog
        onUserRequested: contactId => userDialog.show(contactId)
        onMediaRequested: tl.openMedia(Backend.currentChatId, Backend.chatInfo.name)
        onAvatarRequested: (path, name) => tl.openAvatar(path, name)
        onLeaveRequested: tl.confirmRequested(qsTr("Leave group"), qsTr("Leave this group? You won't receive its messages any more."), qsTr("Leave"), () => Backend.leaveGroup(), true)
    }

    MediaDialog {
        id: mediaDialog
        onImageRequested: (url, msgId) => tl.openImage(url, mediaDialog.chatId, msgId)
        onSaveRequested: (msgId, fileName) => tl.saveFile(msgId, fileName)
        onDeleteRequested: msgId => tl.confirmRequested(qsTr("Delete message"), qsTr("Delete this message on all your devices?"), qsTr("Delete"), () => Backend.deleteMessage(msgId, false), true)
        onVcardRequested: (msgId, name) => {
            mediaDialog.close()
            tl.startVcardChat(msgId, name)
        }
        onShowInChatRequested: (chatId, msgId) => {
            mediaDialog.close()
            userDialog.close()
            groupDialog.close()
            tl.showMessage(chatId, msgId)
        }
    }

    NFileDialog {
        id: saveDialog

        property int msgId
        property string sourcePath

        title: qsTr("Save file")
        saveMode: true
        onAccepted: urls => Backend.saveFile(msgId, sourcePath, urls[0])
    }

    NMenu {
        id: messageMenu

        property var msg: null

        onClosed: tl.menuMsgId = 0

        NMenuItem {
            text: qsTr("React")
            onTriggered: tl.openReactionPicker(messageMenu.msg.msgId, messageMenu.msg)
        }
        NMenuItem {
            text: qsTr("Reply")
            visible: !!Backend.chatInfo.canSend
            onTriggered: tl.replyTo(messageMenu.msg.msgId)
        }
        NMenuItem {
            text: qsTr("Edit")
            visible: !!messageMenu.msg && messageMenu.msg.canEdit && !!Backend.chatInfo.canSend
            onTriggered: composer.startEdit(messageMenu.msg.msgId)
        }
        NMenuItem {
            text: !!messageMenu.msg && messageMenu.msg.viewType === "Webxdc" ? qsTr("Share app…") : qsTr("Forward…")
            visible: !!messageMenu.msg && !messageMenu.msg.isInfo && messageMenu.msg.viewType !== "Call"
            onTriggered: Backend.requestForward(messageMenu.msg.msgId)
        }
        NMenuItem {
            text: !!messageMenu.msg && messageMenu.msg.pinned ? qsTr("Unpin") : qsTr("Pin")
            visible: !!messageMenu.msg && messageMenu.msg.canPin && !!Backend.chatInfo.canSend
            onTriggered: Backend.setPinned(messageMenu.msg.msgId, !messageMenu.msg.pinned)
        }
        NMenuItem {
            text: qsTr("Copy text")
            visible: !!messageMenu.msg && messageMenu.msg.plainText !== ""
            onTriggered: Backend.copyText(messageMenu.msg.plainText)
        }
        NMenuItem {
            text: qsTr("Start app")
            visible: !!messageMenu.msg && messageMenu.msg.viewType === "Webxdc" && Backend.webxdc.available
            onTriggered: Backend.webxdc.open(messageMenu.msg.msgId)
        }
        NMenuItem {
            text: qsTr("Start chat")
            visible: !!messageMenu.msg && messageMenu.msg.isVcard
            onTriggered: tl.startVcardChat(messageMenu.msg.msgId, messageMenu.msg.vcardName)
        }
        NMenuItem {
            text: qsTr("Open file")
            visible: !!messageMenu.msg && messageMenu.msg.file !== "" && messageMenu.msg.viewType !== "Webxdc"
            onTriggered: Qt.openUrlExternally(messageMenu.msg.file)
        }
        NMenuItem {
            text: qsTr("Save file as…")
            visible: !!messageMenu.msg && messageMenu.msg.file !== ""
            onTriggered: tl.saveFile(messageMenu.msg.msgId, messageMenu.msg.fileName)
        }
        NMenuItem {
            text: qsTr("Message info")
            onTriggered: tl.openMessageInfo(messageMenu.msg.msgId)
        }
        MenuSeparator {}
        NMenuItem {
            text: qsTr("Delete for me")
            destructive: true
            onTriggered: {
                const id = messageMenu.msg.msgId
                tl.confirmRequested(qsTr("Delete message"), qsTr("Delete this message on all your devices?"), qsTr("Delete"), () => Backend.deleteMessage(id, false), true)
            }
        }
        NMenuItem {
            text: qsTr("Delete for everyone")
            destructive: true
            visible: !!messageMenu.msg && messageMenu.msg.outgoing
            onTriggered: {
                const id = messageMenu.msg.msgId
                tl.confirmRequested(qsTr("Delete message"), qsTr("Delete this message for everyone in the chat?"), qsTr("Delete"), () => Backend.deleteMessage(id, true), true)
            }
        }
    }
}
