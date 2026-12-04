import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: dialog

    property string title
    property string label
    property string placeholder
    property string acceptText: qsTr("OK")
    property var handler: null
    property string errorText

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(440, parent.width - 32)
    modal: true
    padding: 20

    function ask(title, label, placeholder, text, acceptText, handler) {
        dialog.title = title
        dialog.label = label
        dialog.placeholder = placeholder
        dialog.acceptText = acceptText || qsTr("OK")
        dialog.handler = handler
        dialog.errorText = ""
        field.text = text || ""
        open()
        field.forceActiveFocus()
        field.selectAll()
    }

    function accept() {
        const err = handler ? handler(field.text) : ""
        if (err)
            errorText = err
        else
            close()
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

        Text {
            Layout.fillWidth: true
            visible: dialog.label !== ""
            text: dialog.label
            color: Theme.buttonText
            wrapMode: Text.Wrap
        }

        NTextField {
            id: field
            Layout.fillWidth: true
            placeholderText: dialog.placeholder
            onAccepted: dialog.accept()
        }

        Text {
            Layout.fillWidth: true
            visible: dialog.errorText !== ""
            text: dialog.errorText
            color: Theme.red
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8

            NButton {
                text: qsTr("Cancel")
                primary: false
                onClicked: dialog.close()
            }

            NButton {
                text: dialog.acceptText
                onClicked: dialog.accept()
            }
        }
    }
}
