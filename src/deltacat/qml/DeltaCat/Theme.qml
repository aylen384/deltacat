pragma Singleton
import QtQuick
import QtQuick.Controls

// Built-in "dark" and "light" color themes.
QtObject {
    property bool dark: true

    readonly property color sidebar: dark ? "#2d3139" : "#eef0f3"
    readonly property color sidebarText: dark ? "#caccd1" : "#333333"
    readonly property color window: dark ? "#2d3139" : "#ffffff"
    readonly property color base: dark ? "#202228" : "#f2f2f2"
    readonly property color alternateBase: dark ? "#363b44" : "#eceef1"
    readonly property color hover: dark ? "#353a43" : "#f0f2f5"
    readonly property color timeline: dark ? "#202228" : "#ffffff"
    readonly property color messageHover: dark ? "#2d3139" : "#eeeeee"
    readonly property color text: dark ? "#caccd1" : "#333333"
    readonly property color buttonText: dark ? "#828284" : "#6b6b6f"
    readonly property color highlight: "#38a3d8"
    readonly property color highlightedText: "#ffffff"
    readonly property color separator: dark ? "#3a3f48" : "#e0e2e6"
    readonly property color red: dark ? "#d34b6b" : "#a82353"
    readonly property color green: "#4ab64d"
    readonly property color orange: "#fcbe05"
    readonly property color quoteBackground: dark ? "#262a31" : "#f3f4f6"
    readonly property color reactionBackground: dark ? "#363b44" : "#eef0f3"

    readonly property int avatarSize: 36
    // Profile header and chat top bar, without their 1 px separator.
    readonly property int topBarHeight: 52
    // Chat list footer and the empty message input bar.
    readonly property int bottomBarHeight: 40
    readonly property int paddingSmall: 4
    readonly property int paddingMedium: 8
    readonly property int paddingLarge: 16
    readonly property string emojiFont: "Noto Color Emoji"

    // Base font size in points (message text); other sizes scale with it.
    property real fontSize: 11

    // A size designed in pixels at a 14 px base, in points at fontSize.
    function fs(px) {
        return fontSize * px / 14
    }

    function hex(c) {
        return String(c).replace("#", "")
    }

    // Adjusts Qt's right-click menu of text inputs, from ContextMenu.onRequested (before Qt
    // opens it): inside the window (quicker), right of the mouse (`pointer`, a HoverHandler;
    // Qt's `position` is the text cursor's), with an arrow cursor instead of the editor's,
    // and without Undo / Redo.
    function adjustTextMenu(menu, pointer, position) {
        if (!menu)
            return
        menu.popupType = Popup.Item
        const at = pointer.hovered ? pointer.point.position : position
        Qt.callLater(() => {
            menu.x = at.x + 12
            menu.y = at.y + 4
        })
        // Undo, Redo and the separator after them come first.
        const icon = i => menu.itemAt(i)?.action?.icon.name
        if (icon(0) === "edit-undo" && icon(1) === "edit-redo") {
            menu.removeItem(menu.itemAt(0))
            menu.removeItem(menu.itemAt(0))
            if (menu.itemAt(0) instanceof MenuSeparator)
                menu.removeItem(menu.itemAt(0))
        }
        const bg = menu.background
        if (bg && !Array.from(bg.data).some(o => o.objectName === "arrowCursor"))
            arrowCursor.createObject(bg, { objectName: "arrowCursor" })
    }

    readonly property Component arrowCursor: Component {
        HoverHandler {
            cursorShape: Qt.ArrowCursor
        }
    }
}
