import QtQuick
import DeltaCat.Native

// File dialog using Qt's file chooser (QFileDialog, see filedialog.py).
Item {
    id: root

    // Never takes space: layouts skip invisible items (the dialogs are separate windows).
    visible: false

    property string title
    property string acceptLabel
    property bool multiple: false
    property bool saveMode: false
    property bool selectFolder: false
    property string currentName
    property var nameFilters: []

    // Selected file URLs (strings); for single selection use urls[0].
    signal accepted(var urls)
    signal rejected

    function open() {
        dialog.open()
    }

    // Glob patterns for ".ext", "type/subtype" and "type/*" entries.
    function patterns(types) {
        return dialog.patterns(types)
    }

    NativeFileDialog {
        id: dialog
        title: root.title
        acceptLabel: root.acceptLabel
        multiple: root.multiple
        saveMode: root.saveMode
        directory: root.selectFolder
        currentName: root.currentName
        nameFilters: root.nameFilters
        onAccepted: urls => root.accepted(urls)
        onRejected: root.rejected()
    }
}
