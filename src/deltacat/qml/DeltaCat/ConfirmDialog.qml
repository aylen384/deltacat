import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: dialog

    property string title
    property string text
    property string action
    property var callback: null

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(420, parent.width - 32)
    modal: true
    // Take keyboard focus so Esc closes the dialog right away.
    onOpened: contentItem.forceActiveFocus()
    focus: true
    padding: 20

    function ask(title, text, action, callback) {
        dialog.title = title
        dialog.text = text
        dialog.action = action
        dialog.callback = callback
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

        Text {
            Layout.fillWidth: true
            text: dialog.text
            color: Theme.text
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
                text: dialog.action
                destructive: true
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
