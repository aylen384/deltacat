import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// "Apps & media" of a chat (or of all chats: chatId 0), newest first.
ModalDialog {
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
    // Audio plays in the timeline's player (so it goes on after closing, like there).
    property Item timeline
    readonly property var player: timeline ? timeline.audio : null
    // The audio last started here, to stop it on closing if it isn't in the open chat.
    property int playedMsgId: 0
    property int playedChatId: 0

    signal imageRequested(string url, int msgId)
    signal saveRequested(int msgId, string fileName)
    signal deleteRequested(int msgId)
    signal showInChatRequested(int chatId, int msgId)
    signal vcardRequested(int msgId, string name)

    preferredWidth: 760
    height: fitHeight(620)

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

    function isAudio(item) {
        return item.viewType === "Audio" || item.viewType === "Voice"
    }

    function toggleAudio(item) {
        playedMsgId = item.msgId
        playedChatId = item.chatId
        timeline.toggleAudio(item.msgId, item.file)
    }

    function time(ms, round) {
        const s = (round ? Math.round : Math.floor)(Math.max(0, ms) / 1000)
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + s % 60
    }

    onClosed: {
        if (player && playedMsgId && player.msgId === playedMsgId && playedChatId !== Backend.currentChatId)
            player.stop()
        playedMsgId = 0
        playedChatId = 0
    }

    function activate(item) {
        if (isAudio(item) && timeline)
            toggleAudio(item)
        else if (item.viewType === "Webxdc")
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
        return ({ Audio: "audio", Voice: "audio", Video: "video", Webxdc: "apps", Vcard: "person" })[viewType] || "file"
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

    contentItem: ColumnLayout {
        spacing: 12

        Keys.onEscapePressed: dialog.close()

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            DialogTitle {
                text: qsTr("Apps & media")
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

                    // Taps here and below grab the press: by default a TapHandler only grabs it
                    // passively, so it also reaches the chat behind the dialog (and a video
                    // message there would open in the viewer).
                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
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

                            CircleIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                size: 44
                                iconSize: 26
                                iconName: "play"
                                color: tile.modelData.thumbnail ? Qt.rgba(0, 0, 0, 0.5) : Theme.highlight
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
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: dialog.activate(tile.modelData)
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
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

                    readonly property bool audio: dialog.isAudio(modelData)
                    // The timeline's player, while it has this message.
                    readonly property var player: audio && dialog.player && dialog.player.msgId === modelData.msgId ? dialog.player : null
                    readonly property bool playing: !!player && player.playing
                    readonly property bool failed: !!player && player.failed
                    readonly property real length: player && player.duration > 0 ? player.duration : modelData.duration || 0

                    width: ListView.view.width
                    height: 56
                    radius: 4
                    color: rowHover.hovered ? Theme.hover : "transparent"

                    HoverHandler {
                        id: rowHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: dialog.activate(row.modelData)
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        acceptedButtons: Qt.RightButton
                        onTapped: dialog.openMenu(row.modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 10

                        MediaIcon {
                            source: row.modelData.icon
                            iconName: row.audio && dialog.timeline ? (row.playing ? "pause" : "play") : dialog.iconFor(row.modelData.viewType)
                        }

                        CardLabel {
                            title: row.modelData.viewType === "Voice" ? qsTr("Voice message") : row.modelData.name
                            titleElide: Text.ElideMiddle
                            subtitle: {
                                const m = row.modelData
                                if (m.viewType === "Webxdc")
                                    return [dialog.postedText(m), m.summary].filter(t => !!t).join("  ·  ")
                                // Where it is while playing (or paused part way), else the length.
                                const at = row.player && (row.playing || row.player.position > 0) ? dialog.time(row.player.position) + " / " + dialog.time(row.length, true)
                                    : row.length > 0 ? dialog.time(row.length, true) : ""
                                const error = row.failed ? qsTr("Can't be played here (%1)").arg(row.player.errorString || qsTr("unknown format")) : ""
                                return [dialog.postedText(m), error || at, m.fileSize].filter(t => !!t).join("  ·  ")
                            }

                            SeekBar {
                                Layout.fillWidth: true
                                visible: !!row.player && !row.failed
                                to: Math.max(1, row.length)
                                value: row.player ? row.player.position : 0
                                enabled: row.length > 0
                                onMoved: {
                                    dialog.playedMsgId = row.modelData.msgId
                                    dialog.playedChatId = row.modelData.chatId
                                    dialog.timeline.seekAudio(row.modelData.msgId, row.modelData.file, value)
                                }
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
                    const texts = {
                        apps: [qsTr("No apps in your chats yet."), qsTr("No apps in this chat yet. Send an app (.xdc file) with the attach button.")],
                        gallery: [qsTr("No images or videos in your chats yet."), qsTr("No images or videos in this chat yet.")],
                        audio: [qsTr("No audio or voice messages in your chats yet."), qsTr("No audio or voice messages in this chat yet.")],
                        files: [qsTr("No files in your chats yet."), qsTr("No files in this chat yet.")]
                    }
                    return texts[dialog.tab][dialog.allChats ? 0 : 1]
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
        // Never null, for the bindings below.
        readonly property var it: item || ({})

        NMenuItem {
            text: itemMenu.it.viewType === "Webxdc" ? qsTr("Start app")
                : itemMenu.it.viewType === "Vcard" && itemMenu.it.vcardName !== "" ? qsTr("Start chat")
                : dialog.isAudio(itemMenu.it) && dialog.timeline ? (dialog.player && dialog.player.playing && dialog.player.msgId === itemMenu.it.msgId ? qsTr("Pause") : qsTr("Play"))
                : qsTr("Open")
            enabled: itemMenu.it.viewType !== "Webxdc" || Backend.webxdc.available
            onTriggered: dialog.activate(itemMenu.item)
        }
        NMenuItem {
            text: qsTr("Open with system app")
            visible: itemMenu.it.viewType === "Image" || itemMenu.it.viewType === "Gif" || dialog.isAudio(itemMenu.it)
            onTriggered: Qt.openUrlExternally(itemMenu.it.file)
        }
        NMenuItem {
            text: qsTr("Show in chat")
            onTriggered: dialog.showInChatRequested(itemMenu.it.chatId, itemMenu.it.msgId)
        }
        NMenuItem {
            text: itemMenu.it.viewType === "Webxdc" ? qsTr("Share app…") : qsTr("Forward…")
            onTriggered: {
                const id = itemMenu.it.msgId
                dialog.close()
                Backend.requestForward(id)
            }
        }
        NMenuItem {
            text: qsTr("Save file as…")
            onTriggered: dialog.saveRequested(itemMenu.it.msgId, itemMenu.it.fileName)
        }
        MenuSeparator {}
        NMenuItem {
            text: qsTr("Delete for me")
            destructive: true
            onTriggered: dialog.deleteRequested(itemMenu.it.msgId)
        }
    }
}
