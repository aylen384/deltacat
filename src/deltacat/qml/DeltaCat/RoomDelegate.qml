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
    required property string deleteKind
    required property bool isContactRequest
    required property string msgState
    required property bool recentlySeen

    signal contextMenuRequested(int chatId, bool muted, bool pinned, string deleteKind)

    readonly property bool selected: chatId === Backend.currentChatId
    readonly property color textColor: selected ? Theme.highlightedText : Theme.text
    readonly property color subTextColor: selected ? Theme.highlightedText : Theme.buttonText

    // A bit more than two lines of text.
    readonly property int avatarSize: Math.round(Theme.fs(14) * 1.333 * 2.5)

    width: ListView.view.width
    height: avatarSize + 12
    padding: 0
    leftPadding: 2 + Theme.paddingMedium
    rightPadding: 4 + Theme.paddingMedium
    hoverEnabled: true

    component SmallIcon: Icon {
        Layout.preferredWidth: 14
        Layout.preferredHeight: 14
    }

    background: Rectangle {
        color: del.selected ? Theme.highlight : del.hovered ? Theme.hover : "transparent"

        Rectangle {
            width: 3
            height: parent.height
            visible: del.unread > 0 && !del.selected
            color: del.muted ? Theme.buttonText : Theme.highlight
        }
    }

    contentItem: RowLayout {
        spacing: Theme.paddingMedium

        Avatar {
            Layout.preferredWidth: del.avatarSize
            Layout.preferredHeight: del.avatarSize
            visible: !del.isArchiveLink
            url: del.avatar
            name: del.name
            avatarColor: del.color
            showOnline: del.recentlySeen
            onlineRingColor: del.selected ? Theme.highlight : del.hovered ? Theme.hover : Theme.window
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

                SmallIcon {
                    visible: del.pinned
                    iconName: "pin"
                    color: del.subTextColor
                }

                SmallIcon {
                    visible: del.muted
                    iconName: "muted"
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

                Text {
                    Layout.fillWidth: true
                    text: del.summary
                    color: del.subTextColor
                    font.pointSize: Theme.fs(13)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    textFormat: Text.PlainText
                }

                SmallIcon {
                    visible: del.msgState !== ""
                    iconName: del.msgState === "read" ? "checkAll" : del.msgState === "delivered" ? "check" : del.msgState === "failed" ? "error" : "clock"
                    color: del.msgState === "failed" ? Theme.red : del.subTextColor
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
    }

    onClicked: Backend.selectChat(chatId)

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: if (!del.isArchiveLink) del.contextMenuRequested(del.chatId, del.muted, del.pinned, del.deleteKind)
    }
}
