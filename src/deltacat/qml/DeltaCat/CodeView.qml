import QtQuick
import QtQuick.Controls

// Read-only monospace text, e.g. core's raw info.
TextArea {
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
    ContextMenu.onRequested: position => Theme.adjustTextMenu(ContextMenu.menu, pointer, position)

    HoverHandler {
        id: pointer
    }
}
