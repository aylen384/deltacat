import QtQuick
import QtQuick.Layouts

ModalDialog {
    id: dialog

    property string title
    property string label
    property string placeholder
    property string acceptText: qsTr("OK")
    property var handler: null
    property string errorText

    focusOnOpen: false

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

    contentItem: ColumnLayout {
        spacing: 12

        DialogTitle {
            text: dialog.title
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

        DialogButtons {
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
