import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ModalDialog {
    id: dialog

    property string title
    property string text

    preferredWidth: 560
    height: fitHeight(520)

    function show(title, text) {
        dialog.title = title
        dialog.text = text
        open()
    }

    contentItem: ColumnLayout {
        spacing: 12

        DialogTitle {
            text: dialog.title
            font.weight: Font.DemiBold
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            CodeView {
                text: dialog.text
            }
        }

        DialogButtons {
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
