import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: composer

    property var emojiPicker

    signal sent
    readonly property bool editing: !!Backend.reply.editId
    readonly property bool replying: !!Backend.reply.msgId
    // A file in the chat's draft (put there by an app's "send to chat").
    readonly property bool hasDraftFile: !editing && !!Backend.draft.file
    readonly property color accent: editing ? Theme.highlight : Backend.reply.color || Theme.highlight
    readonly property bool draftIsImage: Backend.draft.viewType === "Image" || Backend.draft.viewType === "Gif"

    implicitHeight: column.implicitHeight
    color: Theme.window

    // Bottom-aligned, so it stays put while the input grows.
    component BarButton: IconButton {
        Layout.alignment: Qt.AlignBottom
        Layout.bottomMargin: (Theme.bottomBarHeight - 32) / 2
    }

    function focusInput() {
        input.forceActiveFocus()
    }

    function setText(text) {
        input.text = text
        input.cursorPosition = text.length
    }

    function startEdit(msgId) {
        setText(Backend.startEdit(msgId))
        focusInput()
    }

    function send() {
        const text = input.text
        if (text.trim() === "" && !hasDraftFile)
            return
        input.clear()
        if (Backend.sendText(text))
            sent()
        else
            setText(text) // Kept for a retry.
    }

    function cancel() {
        if (editing)
            input.clear()
        Backend.clearReply()
    }

    Connections {
        target: Backend
        function onChatChanged() {
            input.clear()
            Qt.callLater(composer.focusInput)
        }
        // The chat's draft was loaded (chat switched, editing ended, or an app changed it).
        function onDraftReplaced() {
            if (composer.editing)
                return
            const text = Backend.draft.text || ""
            composer.setText(text)
            if (text !== "" || !!Backend.draft.file)
                Qt.callLater(composer.focusInput)
        }
    }

    Column {
        id: column
        width: parent.width

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.separator
        }

        // Reply / edit preview
        Item {
            width: parent.width
            height: visible ? 52 : 0
            visible: composer.editing || composer.replying

            Rectangle {
                x: Theme.paddingLarge
                y: 8
                width: 3
                height: parent.height - 12
                color: composer.accent
            }

            Column {
                x: Theme.paddingLarge + 12
                y: 8
                width: parent.width - x - 56
                spacing: 2

                Text {
                    width: parent.width
                    text: composer.editing ? qsTr("Editing message") : qsTr("Replying to %1").arg(Backend.reply.sender || "")
                    color: composer.accent
                    font.pointSize: Theme.fs(12)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: Backend.reply.text || ""
                    color: Theme.buttonText
                    font.pointSize: Theme.fs(13)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                iconName: "close"
                tip: qsTr("Cancel")
                onClicked: composer.cancel()
            }
        }

        // Draft attachment
        Item {
            width: parent.width
            height: visible ? 60 : 0
            visible: composer.hasDraftFile

            Rectangle {
                x: Theme.paddingLarge
                y: 8
                width: Math.min(parent.width - 2 * Theme.paddingLarge, 380)
                height: 48
                radius: 4
                color: Theme.alternateBase

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 10

                    MediaIcon {
                        size: 36
                        iconSize: 20
                        iconName: Backend.draft.viewType === "Webxdc" ? "apps" : "file"
                        source: composer.draftIsImage ? Backend.draft.fileUrl : ""
                    }

                    CardLabel {
                        title: Backend.draft.fileName || ""
                        titleElide: Text.ElideMiddle
                        subtitle: Backend.draft.fileSize || ""
                    }

                    IconButton {
                        iconName: "close"
                        tip: qsTr("Remove attachment")
                        onClicked: Backend.clearDraft()
                    }
                }
            }
        }

        RowLayout {
            x: 2 * Theme.paddingSmall
            width: parent.width - 4 * Theme.paddingSmall
            // Matches the chat list footer when empty, grows with multi-line input.
            height: Math.min(Math.max(Theme.bottomBarHeight, input.implicitHeight + 8), 220)
            spacing: Theme.paddingSmall

            BarButton {
                iconName: "attach"
                tip: qsTr("Send a file")
                onClicked: fileDialog.open()
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                TextArea {
                    id: input
                    placeholderText: composer.editing ? qsTr("Edit message…") : qsTr("Write a message…")
                    placeholderTextColor: Theme.buttonText
                    color: Theme.text
                    selectionColor: Theme.highlight
                    selectedTextColor: Theme.highlightedText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    verticalAlignment: TextEdit.AlignVCenter
                    font.pointSize: Theme.fs(14)
                    background: null
                    // Saved as the chat's draft when leaving the chat (see Backend.save_draft).
                    onTextChanged: Backend.setComposerText(text)
                    ContextMenu.onRequested: position => Theme.adjustTextMenu(ContextMenu.menu, pointer, position)

                    // Replaces TextArea.paste() for Qt's right-click menu: an image or file from
                    // the clipboard becomes the attachment, anything else is pasted as text.
                    function paste() {
                        if (Backend.pasteAttachment())
                            return
                        if (selectedText !== "")
                            remove(selectionStart, selectionEnd)
                        insert(cursorPosition, Backend.clipboardText())
                    }

                    HoverHandler {
                        id: pointer
                    }

                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier))
                            composer.send()
                        else if (event.key === Qt.Key_Up && input.text === "")
                            composer.setText(Backend.editLastMessage() || "")
                        else if (event.key === Qt.Key_Escape && (composer.editing || composer.replying))
                            composer.cancel()
                        else if (event.matches(StandardKey.Paste) && Backend.pasteAttachment())
                            composer.focusInput()
                        else
                            return
                        event.accepted = true
                    }
                }
            }

            BarButton {
                visible: Backend.webxdc.available
                iconName: "apps"
                tip: qsTr("Add an app from the app store")
                onClicked: Backend.webxdc.openStore(Backend.currentChatId)
            }

            BarButton {
                id: emojiButton
                iconName: "emoji"
                tip: qsTr("Emoji")
                onClicked: composer.emojiPicker.openFor(emojiButton, emoji => {
                    input.insert(input.cursorPosition, emoji)
                    input.forceActiveFocus()
                }, false)
            }

            BarButton {
                iconName: composer.editing ? "check" : "send"
                iconColor: input.text.trim() !== "" || composer.hasDraftFile ? Theme.highlight : Theme.buttonText
                tip: composer.editing ? qsTr("Save") : qsTr("Send")
                onClicked: composer.send()
            }
        }
    }

    NFileDialog {
        id: fileDialog
        title: qsTr("Select files to send")
        acceptLabel: qsTr("Send")
        multiple: true
        // One file goes into the draft, to add a caption; several are sent right away.
        onAccepted: urls => {
            if (urls.length === 1) {
                Backend.attachFile(urls[0])
                return
            }
            for (const f of urls)
                Backend.sendFile(f)
            composer.sent()
        }
    }
}
