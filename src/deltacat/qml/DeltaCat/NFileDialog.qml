import QtQuick
import QtQuick.Dialogs
import DeltaCat.Native

// File dialog that uses the desktop's native chooser through xdg-desktop-portal,
// falling back to Qt's own dialog when no portal is available.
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
        portal.open()
    }

    PortalFileDialog {
        id: portal
        title: root.title
        acceptLabel: root.acceptLabel
        multiple: root.multiple
        saveMode: root.saveMode
        directory: root.selectFolder
        currentName: root.currentName
        nameFilters: root.nameFilters
        onAccepted: urls => root.accepted(urls)
        onRejected: root.rejected()
        onFailed: {
            if (root.selectFolder) {
                folderFallback.open()
                return
            }
            fallback.selectedFile = root.saveMode && root.currentName ? fallback.currentFolder + "/" + root.currentName : ""
            fallback.open()
        }
    }

    FileDialog {
        id: fallback
        title: root.title
        nameFilters: root.nameFilters
        fileMode: root.saveMode ? FileDialog.SaveFile : root.multiple ? FileDialog.OpenFiles : FileDialog.OpenFile
        onAccepted: root.accepted(root.saveMode || !root.multiple ? [selectedFile.toString()] : selectedFiles.map(f => f.toString()))
        onRejected: root.rejected()
    }

    FolderDialog {
        id: folderFallback
        title: root.title
        onAccepted: root.accepted([selectedFolder.toString()])
        onRejected: root.rejected()
    }
}
