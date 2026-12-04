import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: dialog

    property string title
    property string text

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(560, parent.width - 32)
    height: Math.min(520, parent.height - 32)
    modal: true
    // Take keyboard focus so Esc closes the dialog right away.
    onOpened: contentItem.forceActiveFocus()
    focus: true
    padding: 20

    function show(title, text) {
        dialog.title = title
        dialog.text = text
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

    contentItem: ColumnLayout {
        spacing: 12

        Text {
            text: dialog.title
            color: Theme.text
            font.pointSize: Theme.fs(18)
            font.weight: Font.DemiBold
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TextArea {
                text: dialog.text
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
                text: qsTr("Copy")
                primary: false
                onClicked: Backend.copyText(dialog.text)
            }

            NButton {
                text: qsTr("Close")
                onClicked: dialog.close()
            }
        }
    }
}
