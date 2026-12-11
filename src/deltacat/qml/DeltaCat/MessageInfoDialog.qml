import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Message info like Delta Chat Desktop: who sent it when, who read it when,
// plus a "Developer" tab with core's raw text info.
ModalDialog {
    id: dialog

    property var details: ({})
    property bool developer: false

    signal userRequested(int contactId)

    // Real contacts and yourself have info; core's special contacts (device chat etc.) don't.
    function hasInfo(contactId) {
        return contactId === 1 || contactId > 9
    }

    preferredWidth: 520
    height: fitHeight(implicitHeight)

    function show(msgId) {
        const d = Backend.messageDetails(msgId)
        if (!d.msgId)
            return
        details = d
        developer = false
        open()
    }

    component InfoRow: RowLayout {
        property string label
        property string value
        property color valueColor: Theme.text

        Layout.fillWidth: true
        visible: value !== ""
        spacing: Theme.paddingMedium

        Text {
            Layout.preferredWidth: 90
            Layout.alignment: Qt.AlignTop
            text: parent.label
            color: Theme.buttonText
        }

        Text {
            Layout.fillWidth: true
            text: parent.value
            color: parent.valueColor
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    contentItem: ColumnLayout {
        spacing: 12

        RowLayout {
            Layout.fillWidth: true

            DialogTitle {
                Layout.fillWidth: true
                text: qsTr("Message info")
                font.weight: Font.DemiBold
            }

            TabBar {
                id: tabs
                currentIndex: dialog.developer ? 1 : 0
                onCurrentIndexChanged: dialog.developer = currentIndex === 1
                background: null

                Repeater {
                    model: [qsTr("Info"), qsTr("Developer")]

                    delegate: TabButton {
                        id: tab

                        required property string modelData

                        text: modelData
                        width: implicitWidth

                        contentItem: Text {
                            text: tab.text
                            color: tab.checked ? Theme.highlight : Theme.buttonText
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                        }

                        background: Rectangle {
                            color: "transparent"

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 2
                                color: tab.checked ? Theme.highlight : "transparent"
                            }
                        }

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }
        }

        // Info view
        ColumnLayout {
            visible: !dialog.developer
            Layout.fillWidth: true
            spacing: 8

            ContactRow {
                Layout.fillWidth: true
                enabled: dialog.hasInfo(dialog.details.senderId || 0)
                avatar: dialog.details.senderAvatar || ""
                name: dialog.details.senderName || ""
                avatarColor: dialog.details.senderColor || Theme.highlight
                nameColor: dialog.details.senderColor || Theme.text
                onClicked: dialog.userRequested(dialog.details.senderId)
            }

            InfoRow {
                label: qsTr("Sent")
                value: dialog.details.sent || ""
            }

            InfoRow {
                label: qsTr("Received")
                value: dialog.details.received || ""
            }

            InfoRow {
                label: qsTr("State")
                value: (dialog.details.state || "") + (dialog.details.encrypted ? ", " + qsTr("encrypted") : "")
            }

            InfoRow {
                label: qsTr("Error")
                value: dialog.details.error || ""
                valueColor: Theme.red
            }

            RowLayout {
                visible: !!dialog.details.outgoing
                Layout.topMargin: 6
                spacing: 6

                readonly property bool anyRead: (dialog.details.readBy || []).length > 0

                Icon {
                    visible: parent.anyRead
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    iconName: "checkAll"
                    color: Theme.buttonText
                }

                Text {
                    text: parent.anyRead ? qsTr("Read by") : qsTr("Not read by anyone yet")
                    color: Theme.buttonText
                    font.weight: Font.DemiBold
                }
            }

            ListView {
                id: readList
                visible: count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 6 * 48)
                clip: true
                model: dialog.details.readBy || []
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}

                WheelScroll {
                    flickable: readList
                }

                delegate: ContactRow {
                    required property var modelData

                    enabled: dialog.hasInfo(modelData.contactId)
                    avatar: modelData.avatar
                    name: modelData.name
                    avatarColor: modelData.color
                    suffix: modelData.time
                    onClicked: dialog.userRequested(modelData.contactId)
                }
            }
        }

        // Developer view: core's text representation
        ScrollView {
            visible: dialog.developer
            Layout.fillWidth: true
            Layout.preferredHeight: 320

            CodeView {
                text: dialog.details.info || ""
            }
        }

        DialogButtons {
            NButton {
                visible: dialog.developer
                text: qsTr("Copy")
                primary: false
                onClicked: Backend.copyText(dialog.details.info || "")
            }

            NButton {
                text: qsTr("Close")
                onClicked: dialog.close()
            }
        }
    }
}
