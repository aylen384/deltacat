import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// "Apps & media" of a chat (or of all chats: chatId 0): apps, images & videos, audio and
// files, newest first.
Popup {
    id: dialog

    property int chatId: 0
    readonly property bool allChats: chatId === 0
    property string chatName
    property var media: ({})
    property string tab: "apps"

    readonly property var tabs: [
        { key: "apps", label: qsTr("Apps") },
        { key: "gallery", label: qsTr("Images & videos") },
        { key: "audio", label: qsTr("Audio") },
        { key: "files", label: qsTr("Files") }
    ]
    readonly property var items: media[tab] || []

    signal imageRequested(string url, int msgId)
    signal saveRequested(int msgId, string fileName)
    signal deleteRequested(int msgId)
    signal showInChatRequested(int chatId, int msgId)
    signal vcardRequested(int msgId, string name)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(760, parent.width - 32)
    height: Math.min(620, parent.height - 32)
    modal: true
    focus: true
    padding: 20
    onOpened: contentItem.forceActiveFocus()

    function show(id, name) {
        chatId = id
        chatName = name || ""
        reload()
        const first = tabs.find(t => (media[t.key] || []).length > 0)
        tab = first ? first.key : "apps"
        open()
    }

    function reload() {
        media = Backend.chatMedia(chatId)
    }

    function activate(item) {
        if (item.viewType === "Webxdc")
            Backend.webxdc.open(item.msgId)
        else if (item.viewType === "Image" || item.viewType === "Gif" || item.viewType === "Video")
            imageRequested(item.file, item.msgId)
        else if (item.viewType === "Vcard" && item.vcardName !== "")
            vcardRequested(item.msgId, item.vcardName)
        else
            Qt.openUrlExternally(item.file)
    }

    function openMenu(item) {
        itemMenu.item = item
        itemMenu.popup()
    }

    // "Alice", or "Alice in Group" / "Me to Bob" in the all-chats view.
    function postedText(item) {
        return (allChats ? item.postedWhere : item.postedBy) || ""
    }

    function iconFor(viewType) {
        switch (viewType) {
        case "Audio":
        case "Voice":
            return "audio"
        case "Video":
            return "video"
        case "Webxdc":
            return "apps"
        case "Vcard":
            return "person"
        default:
            return "file"
        }
    }

    Connections {
        target: Backend
        enabled: dialog.opened
        function onMediaChanged() {
            dialog.reload()
        }
        function onAccountChanged() {
            dialog.close()
        }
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

        Keys.onEscapePressed: dialog.close()

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: qsTr("Apps & media")
                color: Theme.text
                font.pointSize: Theme.fs(18)
                font.weight: Font.Bold
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: dialog.allChats ? qsTr("All chats") : dialog.chatName
                color: Theme.buttonText
                elide: Text.ElideRight
            }
        }

        // Tabs
        Row {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: dialog.tabs

                delegate: Item {
                    id: tabButton

                    required property var modelData

                    readonly property bool selected: dialog.tab === modelData.key
                    readonly property int count: (dialog.media[modelData.key] || []).length

                    width: tabLabel.implicitWidth + 24
                    height: 34

                    Text {
                        id: tabLabel
                        anchors.centerIn: parent
                        text: tabButton.count > 0 ? "%1  %2".arg(tabButton.modelData.label).arg(tabButton.count) : tabButton.modelData.label
                        color: tabButton.selected ? Theme.highlight : tabHover.hovered ? Theme.text : Theme.buttonText
                        font.weight: tabButton.selected ? Font.DemiBold : Font.Normal
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 2
                        color: tabButton.selected ? Theme.highlight : "transparent"
                    }

                    HoverHandler {
                        id: tabHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: dialog.tab = tabButton.modelData.key
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: -12
            height: 1
            color: Theme.separator
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Images & videos: thumbnail grid
            GridView {
                id: grid
                objectName: "mediaGrid"

                readonly property int columns: Math.max(3, Math.floor(width / 150))

                anchors.fill: parent
                visible: dialog.tab === "gallery"
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cellWidth: Math.floor(width / columns)
                cellHeight: cellWidth
                model: visible ? dialog.items : []
                ScrollBar.vertical: ScrollBar {}

                WheelScroll {
                    flickable: grid
                }

                delegate: Item {
                    id: tile

                    required property var modelData

                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 3
                        color: Theme.alternateBase
                        clip: true

                        // Videos: their thumbnail, once it has been made.
                        Image {
                            anchors.fill: parent
                            visible: tile.modelData.viewType !== "Video" || !!tile.modelData.thumbnail
                            source: !visible ? "" : tile.modelData.viewType === "Video" ? tile.modelData.thumbnail : tile.modelData.file
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                        }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            visible: tile.modelData.viewType === "Video"
                            spacing: 6

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 44
                                height: 44
                                radius: 22
                                color: tile.modelData.thumbnail ? Qt.rgba(0, 0, 0, 0.5) : Theme.highlight

                                Icon {
                                    anchors.centerIn: parent
                                    width: 26
                                    height: 26
                                    color: "white"
                                    iconName: "play"
                                }
                            }

                            Text {
                                width: parent.width
                                visible: !tile.modelData.thumbnail
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.modelData.fileName
                                color: Theme.text
                                font.pointSize: Theme.fs(12)
                                elide: Text.ElideMiddle
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: tileHover.hovered
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        HoverHandler {
                            id: tileHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: dialog.activate(tile.modelData)
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: dialog.openMenu(tile.modelData)
                        }

                        // Who posted it (and where), on hover
                        Rectangle {
                            visible: tileHover.hovered
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: tileCaption.implicitHeight + 10
                            color: Qt.rgba(0, 0, 0, 0.6)

                            Text {
                                id: tileCaption
                                x: 6
                                y: 5
                                width: parent.width - 12
                                text: dialog.postedText(tile.modelData)
                                color: "white"
                                font.pointSize: Theme.fs(12)
                                elide: Text.ElideRight
                            }
                        }

                        IconButton {
                            visible: tileHover.hovered
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 2
                            iconName: "download"
                            iconSize: 18
                            iconColor: "white"
                            tip: qsTr("Save as…")
                            onClicked: dialog.saveRequested(tile.modelData.msgId, tile.modelData.fileName)

                            background: Rectangle {
                                radius: width / 2
                                color: Qt.rgba(0, 0, 0, 0.6)
                            }
                        }

                        ToolTip.visible: tileHover.hovered
                        ToolTip.delay: 600
                        ToolTip.text: tile.modelData.fullTime
                    }
                }
            }

            // Apps, audio and files: list
            ListView {
                id: list
                anchors.fill: parent
                visible: dialog.tab !== "gallery"
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: visible ? dialog.items : []
                ScrollBar.vertical: ScrollBar {}

                WheelScroll {
                    flickable: list
                }

                delegate: Rectangle {
                    id: row

                    required property var modelData

                    width: ListView.view.width
                    height: 56
                    radius: 4
                    color: rowHover.hovered ? Theme.hover : "transparent"

                    HoverHandler {
                        id: rowHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: dialog.activate(row.modelData)
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: dialog.openMenu(row.modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 10

                        Image {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            visible: row.modelData.icon !== ""
                            source: row.modelData.icon
                            sourceSize: Qt.size(80, 80)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Rectangle {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            visible: row.modelData.icon === ""
                            radius: 20
                            color: Theme.highlight

                            Icon {
                                anchors.centerIn: parent
                                width: 22
                                height: 22
                                color: "white"
                                iconName: dialog.iconFor(row.modelData.viewType)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                color: Theme.text
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const detail = row.modelData.viewType === "Webxdc" ? row.modelData.summary : row.modelData.fileSize
                                    const posted = dialog.postedText(row.modelData)
                                    return [posted, detail].filter(t => !!t).join("  ·  ")
                                }
                                visible: text !== ""
                                color: Theme.buttonText
                                font.pointSize: Theme.fs(12)
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: row.modelData.time
                            color: Theme.buttonText
                            font.pointSize: Theme.fs(12)
                        }

                        IconButton {
                            iconName: "download"
                            iconSize: 18
                            tip: qsTr("Save as…")
                            onClicked: dialog.saveRequested(row.modelData.msgId, row.modelData.fileName)
                        }

                        IconButton {
                            iconName: "more"
                            iconSize: 18
                            tip: qsTr("Options")
                            onClicked: dialog.openMenu(row.modelData)
                        }
                    }

                    ToolTip.visible: rowHover.hovered
                    ToolTip.delay: 800
                    ToolTip.text: row.modelData.fullTime
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: dialog.items.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Theme.buttonText
                text: {
                    switch (dialog.tab) {
                    case "apps":
                        return dialog.allChats ? qsTr("No apps in your chats yet.") : qsTr("No apps in this chat yet. Send an app (.xdc file) with the attach button.")
                    case "gallery":
                        return dialog.allChats ? qsTr("No images or videos in your chats yet.") : qsTr("No images or videos in this chat yet.")
                    case "audio":
                        return dialog.allChats ? qsTr("No audio or voice messages in your chats yet.") : qsTr("No audio or voice messages in this chat yet.")
                    default:
                        return dialog.allChats ? qsTr("No files in your chats yet.") : qsTr("No files in this chat yet.")
                    }
                }
            }
        }

        NButton {
            Layout.alignment: Qt.AlignRight
            text: qsTr("Close")
            onClicked: dialog.close()
        }
    }

    NMenu {
        id: itemMenu

        property var item: null

        NMenuItem {
            text: !!itemMenu.item && itemMenu.item.viewType === "Webxdc" ? qsTr("Start app") : !!itemMenu.item && itemMenu.item.viewType === "Vcard" && itemMenu.item.vcardName !== "" ? qsTr("Start chat") : qsTr("Open")
            enabled: !!itemMenu.item && (itemMenu.item.viewType !== "Webxdc" || Backend.webxdc.available)
            onTriggered: dialog.activate(itemMenu.item)
        }
        NMenuItem {
            text: qsTr("Open with system app")
            visible: !!itemMenu.item && (itemMenu.item.viewType === "Image" || itemMenu.item.viewType === "Gif")
            onTriggered: Qt.openUrlExternally(itemMenu.item.file)
        }
        NMenuItem {
            text: qsTr("Show in chat")
            onTriggered: dialog.showInChatRequested(itemMenu.item.chatId, itemMenu.item.msgId)
        }
        NMenuItem {
            text: !!itemMenu.item && itemMenu.item.viewType === "Webxdc" ? qsTr("Share app…") : qsTr("Forward…")
            onTriggered: {
                const id = itemMenu.item.msgId
                dialog.close()
                Backend.requestForward(id)
            }
        }
        NMenuItem {
            text: qsTr("Save file as…")
            onTriggered: dialog.saveRequested(itemMenu.item.msgId, itemMenu.item.fileName)
        }
        MenuSeparator {}
        NMenuItem {
            text: qsTr("Delete for me")
            destructive: true
            onTriggered: dialog.deleteRequested(itemMenu.item.msgId)
        }
    }
}
