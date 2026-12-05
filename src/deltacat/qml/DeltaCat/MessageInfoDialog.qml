import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Message info like Delta Chat Desktop: who sent it when, who read it when,
// plus a "Developer" tab with core's raw text info.
Popup {
    id: dialog

    property var details: ({})
    property bool developer: false

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(520, parent.width - 32)
    height: Math.min(implicitHeight, parent.height - 32)
    modal: true
    // Take keyboard focus so Esc closes the dialog right away.
    onOpened: contentItem.forceActiveFocus()
    focus: true
    padding: 20

    function show(msgId) {
        const d = Backend.messageDetails(msgId)
        if (!d.msgId)
            return
        details = d
        developer = false
        open()
    }

    background: Rectangle {
        color: Theme.window
        radius: 6
        border.color: Theme.separator
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.5)
    }

    component InfoRow: RowLayout {
        property string label
        property string value
        property color valueColor: Theme.text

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

            Text {
                Layout.fillWidth: true
                text: qsTr("Message info")
                color: Theme.text
                font.pointSize: Theme.fs(18)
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

        // --- Info view
        ColumnLayout {
            visible: !dialog.developer
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                spacing: Theme.paddingMedium

                Avatar {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    url: dialog.details.senderAvatar || ""
                    name: dialog.details.senderName || ""
                    avatarColor: dialog.details.senderColor || Theme.highlight
                }

                Text {
                    text: dialog.details.senderName || ""
                    color: dialog.details.senderColor || Theme.text
                    font.weight: Font.DemiBold
                }
            }

            InfoRow {
                Layout.fillWidth: true
                label: qsTr("Sent")
                value: dialog.details.sent || ""
            }

            InfoRow {
                Layout.fillWidth: true
                label: qsTr("Received")
                value: dialog.details.received || ""
            }

            InfoRow {
                Layout.fillWidth: true
                label: qsTr("State")
                value: (dialog.details.state || "") + (dialog.details.encrypted ? ", " + qsTr("encrypted") : "")
            }

            InfoRow {
                Layout.fillWidth: true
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
                    color: Theme.highlight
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

                delegate: RowLayout {
                    required property var modelData

                    width: ListView.view.width
                    height: 48
                    spacing: Theme.paddingMedium

                    Avatar {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        url: modelData.avatar
                        name: modelData.name
                        avatarColor: modelData.color
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: modelData.name
                            color: Theme.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.time
                            color: Theme.buttonText
                            font.pointSize: Theme.fs(12)
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        // --- Developer view: core's text representation
        ScrollView {
            visible: dialog.developer
            Layout.fillWidth: true
            Layout.preferredHeight: 320

            TextArea {
                text: dialog.details.info || ""
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: Theme.text
                selectionColor: Theme.highlight
                font.family: "monospace"
                font.pointSize: Theme.fs(12)
                background: Rectangle {
                    color: Theme.base
                    radius: 3
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8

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
