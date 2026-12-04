import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ItemDelegate {
    id: del

    required property int index
    required property int chatId
    required property bool isArchiveLink
    required property string name
    required property string avatar
    required property string color
    required property string summary
    required property string time
    required property int unread
    required property bool muted
    required property bool pinned
    required property bool isContactRequest
    required property string msgState

    signal contextMenuRequested(int chatId, bool muted, bool pinned)

    readonly property bool selected: chatId === Backend.currentChatId
    readonly property color textColor: selected ? Theme.highlightedText : Theme.text
    readonly property color subTextColor: selected ? Theme.highlightedText : Theme.buttonText

    width: ListView.view.width
    height: avatarSize + 12
    padding: 0
    hoverEnabled: true

    // Like nheko: avatar a bit more than two lines of text, small padding.
    readonly property int avatarSize: Math.round(Theme.fs(14) * 1.333 * 2.5)

    background: Rectangle {
        color: del.selected ? Theme.highlight : del.hovered ? Theme.hover : "transparent"

        // nheko's unread indicator
        Rectangle {
            width: 3
            height: parent.height
            visible: del.unread > 0 && !del.selected
            color: del.muted ? Theme.buttonText : Theme.highlight
        }
    }

    contentItem: RowLayout {
        spacing: Theme.paddingMedium

        Item {
            Layout.preferredWidth: 2
        }

        Avatar {
            Layout.preferredWidth: del.avatarSize
            Layout.preferredHeight: del.avatarSize
            visible: !del.isArchiveLink
            url: del.avatar
            name: del.name
            avatarColor: del.color
        }

        Rectangle {
            Layout.preferredWidth: del.avatarSize
            Layout.preferredHeight: del.avatarSize
            visible: del.isArchiveLink
            radius: del.avatarSize / 2
            color: Theme.alternateBase

            Icon {
                anchors.centerIn: parent
                iconName: "archive"
                color: Theme.text
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: del.name
                    color: del.textColor
                    font.weight: del.unread > 0 ? Font.Bold : Font.DemiBold
                    font.pointSize: Theme.fontSize
                    elide: Text.ElideRight
                }

                Icon {
                    visible: del.pinned
                    iconName: "pin"
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    color: del.subTextColor
                }

                Icon {
                    visible: del.muted
                    iconName: "muted"
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    color: del.subTextColor
                }

                Text {
                    text: del.time
                    color: del.subTextColor
                    font.pointSize: Theme.fs(12)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    visible: del.isContactRequest
                    implicitWidth: requestLabel.implicitWidth + 8
                    implicitHeight: requestLabel.implicitHeight + 2
                    radius: 3
                    color: del.selected ? Qt.alpha("white", 0.25) : Qt.alpha(Theme.highlight, 0.25)

                    Text {
                        id: requestLabel
                        anchors.centerIn: parent
                        text: qsTr("Request")
                        font.pointSize: Theme.fs(10)
                        font.weight: Font.Bold
                        color: del.textColor
                    }
                }

                Icon {
                    visible: del.msgState !== ""
                    iconName: del.msgState === "read" ? "checkAll" : del.msgState === "delivered" ? "check" : del.msgState === "failed" ? "error" : "clock"
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    color: del.msgState === "failed" ? Theme.red : del.subTextColor
                }

                Text {
                    Layout.fillWidth: true
                    text: del.summary
                    color: del.subTextColor
                    font.pointSize: Theme.fs(13)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    textFormat: Text.PlainText
                }

                Badge {
                    implicitHeight: 16
                    count: del.unread
                    muted: del.muted
                    color: del.selected ? "white" : del.muted ? Theme.buttonText : Theme.highlight
                    textColor: del.selected ? Theme.highlight : "white"
                }
            }
        }

        Item {
            Layout.preferredWidth: 4
        }
    }

    onClicked: Backend.selectChat(chatId)

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: if (!del.isArchiveLink) del.contextMenuRequested(del.chatId, del.muted, del.pinned)
    }
}
