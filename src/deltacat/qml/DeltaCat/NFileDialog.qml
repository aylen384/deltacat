import QtQuick
import DeltaCat.Native

// Qt's file chooser (QFileDialog, see filedialog.py).
Item {
    id: root

    // Layouts skip invisible items; the dialog is a separate window.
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
        // Qt's own dialog in the dark theme; in the light one it keeps the desktop's colors.
        colors: Theme.dark ? {
            window: Theme.window,
            base: Theme.base,
            alternateBase: Theme.alternateBase,
            button: Theme.alternateBase,
            text: Theme.text,
            disabled: Theme.buttonText,
            highlight: Theme.highlight,
            highlightedText: Theme.highlightedText,
            separator: Theme.separator
        } : {}
        onAccepted: urls => root.accepted(urls)
        onRejected: root.rejected()
    }
}
