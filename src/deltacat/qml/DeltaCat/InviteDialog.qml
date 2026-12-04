import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// QR code + link for joining a group or starting a chat with you.
Popup {
    id: dialog

    property var info: ({})

    function show(i) {
        info = i
        open()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(400, parent.width - 32)
    modal: true
    focus: true
    padding: 20

    onOpened: contentItem.forceActiveFocus()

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

        Text {
            Layout.fillWidth: true
            text: dialog.info.title || ""
            color: Theme.text
            font.pointSize: Theme.fs(18)
            font.weight: Font.Bold
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            text: dialog.info.text || ""
            color: Theme.buttonText
            font.pointSize: Theme.fs(12)
            wrapMode: Text.Wrap
        }

        // White background so the code can be scanned in the dark theme too.
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            // The image picks a size near the requested one so its modules are whole pixels.
            Layout.preferredWidth: qrImage.implicitWidth + 28
            Layout.preferredHeight: qrImage.implicitHeight + 28
            color: "white"
            radius: 6

            Image {
                id: qrImage
                anchors.centerIn: parent
                source: dialog.info.qrImage || ""
                sourceSize: Qt.size(232, 232)
                smooth: false
            }
        }

        // The link itself, selectable.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: linkText.implicitHeight + 16
            radius: 3
            color: Theme.base

            TextEdit {
                id: linkText
                x: 8
                y: 8
                width: parent.width - 16
                text: dialog.info.link || ""
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                color: Theme.text
                selectionColor: Theme.highlight
                selectedTextColor: Theme.highlightedText
                font.pointSize: Theme.fs(12)
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8

            NButton {
                text: qsTr("Copy link")
                primary: false
                onClicked: {
                    Backend.copyText(dialog.info.link || "")
                    Backend.showNotice(qsTr("Invite link copied to clipboard"))
                }
            }

            NButton {
                text: qsTr("Close")
                onClicked: dialog.close()
            }
        }
    }
}
