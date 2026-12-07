import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: composer

    property var emojiPicker

    signal sent
    readonly property bool editing: !!Backend.reply.editId
    readonly property bool replying: !!Backend.reply.msgId
    // A file waiting in the chat's draft (put there by an app's "send to chat").
    readonly property bool hasDraftFile: !editing && !!Backend.draft.file

    implicitHeight: column.implicitHeight
    color: Theme.window

    function focusInput() {
        input.forceActiveFocus()
    }

    function startEdit(msgId) {
        const text = Backend.startEdit(msgId)
        input.text = text
        input.cursorPosition = text.length
        focusInput()
    }

    function send() {
        const text = input.text
        if (text.trim() === "" && !hasDraftFile)
            return
        input.clear()
        if (Backend.sendText(text)) {
            sent()
        } else {
            // Not sent: keep the text so it can be retried.
            input.text = text
            input.cursorPosition = text.length
        }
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
            input.text = text
            if (text !== "" || !!Backend.draft.file) {
                input.cursorPosition = text.length
                Qt.callLater(composer.focusInput)
            }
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
                color: composer.editing ? Theme.highlight : Backend.reply.color || Theme.highlight
            }

            Column {
                x: Theme.paddingLarge + 12
                y: 8
                width: parent.width - x - 56
                spacing: 2

                Text {
                    width: parent.width
                    text: composer.editing ? qsTr("Editing message") : qsTr("Replying to %1").arg(Backend.reply.sender || "")
                    color: composer.editing ? Theme.highlight : Backend.reply.color || Theme.highlight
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

                    Image {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        visible: Backend.draft.viewType === "Image" || Backend.draft.viewType === "Gif"
                        source: visible ? Backend.draft.fileUrl : ""
                        sourceSize: Qt.size(72, 72)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        visible: !(Backend.draft.viewType === "Image" || Backend.draft.viewType === "Gif")
                        radius: 18
                        color: Theme.highlight

                        Icon {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            color: "white"
                            iconName: Backend.draft.viewType === "Webxdc" ? "apps" : "file"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: Backend.draft.fileName || ""
                            color: Theme.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                        }

                        Text {
                            text: Backend.draft.fileSize || ""
                            color: Theme.buttonText
                            font.pointSize: Theme.fs(12)
                        }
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
            width: parent.width
            // Matches the chat list footer when empty, grows with multi-line input.
            height: Math.min(Math.max(Theme.bottomBarHeight, input.implicitHeight + 8), 220)
            spacing: Theme.paddingSmall

            Item {
                Layout.preferredWidth: Theme.paddingSmall
            }

            IconButton {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: (Theme.bottomBarHeight - 32) / 2
                iconName: "attach"
                tip: qsTr("Send a file")
                onClicked: fileDialog.open()
            }


            ScrollView {
                id: scroll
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

                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                            composer.send()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up && input.text === "") {
                            const text = Backend.editLastMessage()
                            if (text) {
                                input.text = text
                                input.cursorPosition = text.length
                            }
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape && (composer.editing || composer.replying)) {
                            composer.cancel()
                            event.accepted = true
                        }
                    }
                }
            }

            IconButton {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: (Theme.bottomBarHeight - 32) / 2
                visible: Backend.webxdc.available
                iconName: "apps"
                tip: qsTr("Add an app from the app store")
                onClicked: Backend.webxdc.openStore(Backend.currentChatId)
            }

            IconButton {
                id: emojiButton
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: (Theme.bottomBarHeight - 32) / 2
                iconName: "emoji"
                tip: qsTr("Emoji")
                onClicked: composer.emojiPicker.openFor(emojiButton, emoji => {
                    input.insert(input.cursorPosition, emoji)
                    input.forceActiveFocus()
                }, false)
            }

            IconButton {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: (Theme.bottomBarHeight - 32) / 2
                iconName: composer.editing ? "check" : "send"
                iconColor: input.text.trim() !== "" || composer.hasDraftFile ? Theme.highlight : Theme.buttonText
                tip: composer.editing ? qsTr("Save") : qsTr("Send")
                onClicked: composer.send()
            }

            Item {
                Layout.preferredWidth: Theme.paddingSmall
            }
        }
    }

    NFileDialog {
        id: fileDialog
        title: qsTr("Select files to send")
        acceptLabel: qsTr("Send")
        multiple: true
        onAccepted: urls => {
            for (const f of urls)
                Backend.sendFile(f)
            composer.sent()
        }
    }
}
