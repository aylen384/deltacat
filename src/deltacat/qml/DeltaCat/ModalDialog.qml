import QtQuick
import QtQuick.Controls

// Centered modal popup with the common dialog look.
Popup {
    id: dialog

    // Width if the window is wide enough.
    property int preferredWidth: 440
    // Take keyboard focus on open so Esc closes the dialog right away.
    property bool focusOnOpen: true

    // Height capped to the window.
    function fitHeight(h) {
        return Math.min(h, dialog.parent.height - 32)
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(preferredWidth, parent.width - 32)
    modal: true
    focus: true
    padding: 20
    onOpened: if (focusOnOpen) contentItem.forceActiveFocus()

    background: Rectangle {
        color: Theme.window
        radius: 6
        border.color: Theme.separator
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.5)
    }
}
