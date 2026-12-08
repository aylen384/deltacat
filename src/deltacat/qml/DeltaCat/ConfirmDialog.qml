import QtQuick
import QtQuick.Layouts

ModalDialog {
    id: dialog

    property string title
    property string text
    property string action
    property var callback: null
    // Red action button, for things that can't be undone.
    property bool destructive: true

    preferredWidth: 420

    function ask(title, text, action, callback, destructive = true) {
        dialog.title = title
        dialog.text = text
        dialog.action = action
        dialog.callback = callback
        dialog.destructive = destructive
        open()
    }

    contentItem: ColumnLayout {
        spacing: 12

        DialogTitle {
            text: dialog.title
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            text: dialog.text
            textFormat: Text.PlainText
            color: Theme.text
            // Long words (URLs) wrap too.
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }

        DialogButtons {
            NButton {
                text: qsTr("Cancel")
                primary: false
                onClicked: dialog.close()
            }

            NButton {
                text: dialog.action
                destructive: dialog.destructive
                onClicked: {
                    const cb = dialog.callback
                    dialog.close()
                    if (cb)
                        cb()
                }
            }
        }
    }
}
