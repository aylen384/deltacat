import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Optional parts are loaded on demand, so plain text messages stay cheap while scrolling.
Item {
    id: root

    required property int index
    required property int msgId
    required property bool isInfo
    required property string text
    required property string plainText
    required property bool emojiOnly
    required property int senderId
    required property string senderName
    required property string senderColor
    required property string senderAvatar
    required property bool outgoing
    required property string time
    required property string fullTime
    required property string daySeparator
    required property bool showHeader
    required property string viewType
    required property string file
    required property string fileName
    required property string fileSize
    required property int duration
    required property int imgWidth
    required property int imgHeight
    required property string thumbnail
    required property string quoteText
    required property string quoteSender
    required property string quoteColor
    required property int quoteMsgId
    required property string deliveryState
    required property string error
    required property var reactions
    required property bool edited
    required property bool forwarded
    required property bool downloadAvailable
    required property bool canEdit
    required property bool callVideo
    required property string callState
    required property int callDuration
    required property string webxdcName
    required property string webxdcIcon
    required property string webxdcSummary
    required property bool webxdcInfo
    required property string vcardName
    required property string vcardAddr
    required property string vcardColor
    required property string vcardAvatar
    required property bool pinned
    required property bool canPin
    required property int pinTargetId

    property Item timeline

    readonly property bool isCall: viewType === "Call"
    readonly property bool isImage: (viewType === "Image" || viewType === "Gif" || viewType === "Sticker") && file !== ""
    readonly property bool isWebxdc: viewType === "Webxdc" && file !== ""
    // Without a thumbnail, a video is shown as a file.
    readonly property bool isVideoThumb: viewType === "Video" && file !== "" && thumbnail !== ""
    readonly property bool isAudio: (viewType === "Audio" || viewType === "Voice") && file !== ""
    // vCards core couldn't read are shown as files.
    readonly property bool isVcard: viewType === "Vcard" && file !== "" && vcardAddr !== ""
    readonly property bool isFile: !isImage && !isVideoThumb && !isCall && !isWebxdc && !isAudio && !isVcard && file !== ""
    readonly property int contentX: 16 + Theme.avatarSize + 12
    // Room for time, delivery state and pin on the right.
    readonly property int metaWidth: pinned ? 96 : 76
    // Real contacts (and yourself) have info; core's special contacts don't.
    readonly property bool senderHasInfo: senderId === 1 || senderId > 9

    function openSender() {
        if (senderHasInfo && timeline)
            timeline.openUserInfo(senderId)
    }

    width: ListView.view ? ListView.view.width : 400
    height: column.implicitHeight

    Component.onCompleted: {
        if (ListView.view && index === ListView.view.count - 1 && Backend.messages.hasMore)
            Qt.callLater(Backend.loadOlder)
    }

    // Loader that takes no space while inactive.
    component Part: Loader {
        visible: active
    }

    // Rounded box of files, audio, apps, contacts and calls.
    component Card: Rectangle {
        id: card

        property bool clickable: true
        property bool hoverable: clickable
        readonly property alias hovered: cardHover.hovered
        default property alias content: cardRow.data

        signal clicked

        implicitHeight: 56
        radius: 4
        color: hovered && hoverable ? Qt.lighter(Theme.alternateBase, 1.1) : Theme.alternateBase

        RowLayout {
            id: cardRow
            anchors.fill: parent
            anchors.margins: 8
            spacing: 10
        }

        HoverHandler {
            id: cardHover
            enabled: card.hoverable
            cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        }

        TapHandler {
            enabled: card.hoverable
            onTapped: if (card.clickable) card.clicked()
        }
    }

    Column {
        id: column
        width: parent.width

        Part {
            width: parent.width
            active: root.daySeparator !== ""
            sourceComponent: daySeparatorComponent
        }

        Part {
            width: parent.width
            active: root.isInfo
            sourceComponent: infoComponent
        }

        Part {
            width: parent.width
            active: !root.isInfo
            sourceComponent: messageComponent
        }
    }

    Component {
        id: daySeparatorComponent

        Item {
            height: 44

            Rectangle {
                anchors.centerIn: parent
                width: dayLabel.implicitWidth + 24
                height: dayLabel.implicitHeight + 8
                radius: height / 2
                // Lighter than the timeline in dark mode, darker in light mode.
                color: Theme.dark ? Theme.window : Theme.alternateBase

                Text {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: root.daySeparator
                    color: Theme.text
                    font.pointSize: Theme.fs(12)
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    Component {
        id: infoComponent

        Item {
            id: infoItem

            // Posted by an app: opens it there; about pinning: shows the (un)pinned message.
            readonly property bool clickable: (root.webxdcInfo && Backend.webxdc.available) || root.pinTargetId > 0

            height: infoText.implicitHeight + 14

            Text {
                id: infoText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 80)
                text: root.plainText
                color: infoItem.clickable && infoHover.hovered ? Theme.highlight : Theme.buttonText
                font.pointSize: Theme.fs(12)
                font.italic: true
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText

                HoverHandler {
                    id: infoHover
                    enabled: infoItem.clickable
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    enabled: infoItem.clickable
                    onTapped: root.pinTargetId > 0 ? root.timeline.scrollToMessage(root.pinTargetId) : Backend.webxdc.openInfo(root.msgId)
                }
            }
        }
    }

    Component {
        id: messageComponent

        Item {
            id: row

            readonly property int topPad: root.showHeader ? 10 : 2
            readonly property bool highlighted: root.timeline && (root.timeline.highlightedMsgId === root.msgId || root.timeline.searchMsgId === root.msgId)
            readonly property bool menuOpen: root.timeline && root.timeline.menuMsgId === root.msgId

            height: content.implicitHeight + topPad + 4

            Rectangle {
                anchors.fill: parent
                visible: row.highlighted || hover.hovered || row.menuOpen
                color: row.highlighted ? Qt.alpha(Theme.highlight, 0.18) : Theme.messageHover
            }

            HoverHandler {
                id: hover
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: root.timeline.openMessageMenu(root, null)
            }

            Loader {
                x: 16
                y: row.topPad
                width: Theme.avatarSize
                height: Theme.avatarSize
                active: root.showHeader
                sourceComponent: Avatar {
                    url: root.senderAvatar
                    name: root.senderName
                    avatarColor: root.senderColor

                    HoverHandler {
                        enabled: root.senderHasInfo
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        enabled: root.senderHasInfo
                        onTapped: root.openSender()
                    }
                }
            }

            ColumnLayout {
                id: content
                x: root.contentX
                y: row.topPad
                width: row.width - root.contentX - root.metaWidth
                spacing: 4

                Part {
                    Layout.fillWidth: true
                    active: root.showHeader
                    sourceComponent: Item {
                        implicitHeight: senderText.implicitHeight

                        Text {
                            id: senderText
                            // Only the name itself is clickable.
                            width: Math.min(implicitWidth, parent.width)
                            text: root.senderName
                            color: root.senderColor
                            font.pointSize: Theme.fs(14)
                            font.weight: Font.DemiBold
                            font.underline: senderHover.hovered
                            elide: Text.ElideRight

                            HoverHandler {
                                id: senderHover
                                enabled: root.senderHasInfo
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                enabled: root.senderHasInfo
                                onTapped: root.openSender()
                            }
                        }
                    }
                }

                Part {
                    active: root.forwarded
                    sourceComponent: Text {
                        text: qsTr("Forwarded")
                        color: Theme.buttonText
                        font.pointSize: Theme.fs(12)
                        font.italic: true
                    }
                }

                Part {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 520
                    active: root.quoteText !== "" || root.quoteSender !== ""
                    sourceComponent: quoteComponent
                }

                Part {
                    readonly property bool sticker: root.viewType === "Sticker"
                    readonly property real maxW: Math.min(content.width, sticker ? 160 : 400)
                    readonly property real maxH: sticker ? 160 : 320
                    readonly property real w0: root.imgWidth > 0 ? root.imgWidth : 240
                    readonly property real h0: root.imgHeight > 0 ? root.imgHeight : 180
                    readonly property real fit: Math.min(1, maxW / w0, maxH / h0)

                    Layout.preferredWidth: Math.round(w0 * fit)
                    Layout.preferredHeight: Math.round(h0 * fit)
                    active: root.isImage || root.isVideoThumb
                    sourceComponent: root.viewType === "Gif" ? gifComponent : imageComponent
                }

                Part {
                    readonly property Component card: root.isFile ? fileComponent : root.isAudio ? audioComponent : root.isWebxdc ? webxdcComponent : root.isVcard ? vcardComponent : root.isCall ? callComponent : null

                    Layout.preferredWidth: Math.min(content.width, root.isCall ? 260 : 340)
                    active: card !== null
                    sourceComponent: card
                }

                Part {
                    active: root.downloadAvailable
                    sourceComponent: NButton {
                        primary: false
                        text: qsTr("Download message")
                        onClicked: Backend.downloadMessage(root.msgId)
                    }
                }

                TextEdit {
                    id: body
                    visible: root.text !== ""
                    Layout.fillWidth: true
                    text: root.text + (root.edited ? ' <span style="color:' + Theme.buttonText + ';font-size:small;">(edited)</span>' : "")
                    textFormat: TextEdit.RichText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: Theme.text
                    selectionColor: Theme.highlight
                    selectedTextColor: Theme.highlightedText
                    font.pointSize: Theme.fs(root.emojiOnly ? 40 : 14)
                    // Delta Chat links open here, others (incl. mailto:) outside.
                    onLinkActivated: link => Backend.isDeltaChatLink(link) ? Backend.openUrl(link) : Qt.openUrlExternally(link)

                    HoverHandler {
                        cursorShape: body.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
                    }
                }

                Part {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    active: root.reactions.length > 0
                    sourceComponent: reactionsComponent
                }
            }

            // Time and delivery state, centered in the first text line.
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: row.topPad
                height: lineMetrics.height
                spacing: 4

                FontMetrics {
                    id: lineMetrics
                    font.pointSize: Theme.fs(14)
                }

                Icon {
                    visible: root.pinned
                    width: Math.round(timeLabel.implicitHeight)
                    height: width
                    anchors.verticalCenter: timeLabel.verticalCenter
                    iconName: "pin"
                }

                Text {
                    id: timeLabel
                    text: root.time
                    color: Theme.buttonText
                    font.pointSize: Theme.fs(12)
                    anchors.verticalCenter: parent.verticalCenter
                }

                FontMetrics {
                    id: timeMetrics
                    font: timeLabel.font
                }

                Icon {
                    // Centered on the digits, which don't use the line's descender space.
                    readonly property real digitHeight: timeMetrics.tightBoundingRect("0").height
                    width: Math.round(timeLabel.implicitHeight)
                    height: width
                    anchors.verticalCenter: timeLabel.verticalCenter
                    anchors.verticalCenterOffset: Math.round(timeMetrics.ascent - digitHeight / 2 - timeLabel.implicitHeight / 2)
                    opacity: root.deliveryState !== "" ? 1 : 0
                    iconName: ({ read: "checkAll", delivered: "check", failed: "error", pending: "clock" })[root.deliveryState] || ""
                    color: root.deliveryState === "failed" ? Theme.red : root.deliveryState === "read" ? Theme.highlight : Theme.buttonText
                }

                HoverHandler {
                    id: metaHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: root.timeline.openMessageInfo(root.msgId)
                }

                ToolTip.visible: metaHover.hovered
                ToolTip.delay: 400
                ToolTip.text: {
                    const state = {
                        failed: qsTr("Failed to send: %1").arg(root.error),
                        read: qsTr("Read"),
                        delivered: qsTr("Delivered"),
                        pending: qsTr("Sending…")
                    }[root.deliveryState]
                    return [root.fullTime, state, root.pinned ? qsTr("Pinned") : ""].filter(t => !!t).join("\n")
                }
            }

            Loader {
                anchors.right: parent.right
                anchors.rightMargin: root.metaWidth
                y: Math.max(2, row.topPad - 6)
                active: hover.hovered || row.menuOpen
                sourceComponent: actionsComponent
            }
        }
    }

    Component {
        id: quoteComponent

        Rectangle {
            implicitHeight: quoteColumn.implicitHeight + 10
            color: Qt.tint(Theme.timeline, Qt.hsla(Qt.color(root.quoteColor).hslHue, 0.5, Qt.color(root.quoteColor).hslLightness, 0.1))
            radius: 3

            Rectangle {
                width: 3
                height: parent.height
                color: root.quoteColor
            }

            Column {
                id: quoteColumn
                x: 12
                y: 5
                width: parent.width - 20
                spacing: 2

                Text {
                    width: parent.width
                    visible: root.quoteSender !== ""
                    text: root.quoteSender
                    color: root.quoteColor
                    font.pointSize: Theme.fs(12)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root.quoteText
                    color: Theme.buttonText
                    font.pointSize: Theme.fs(13)
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            HoverHandler {
                cursorShape: root.quoteMsgId ? Qt.PointingHandCursor : Qt.ArrowCursor
            }

            TapHandler {
                onTapped: if (root.quoteMsgId) root.timeline.scrollToMessage(root.quoteMsgId)
            }
        }
    }

    // Images, and video thumbnails with a play button.
    Component {
        id: imageComponent

        Image {
            source: root.isVideoThumb ? root.thumbnail : root.file
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            sourceSize.width: Math.ceil(width * Screen.devicePixelRatio)
            sourceSize.height: Math.ceil(height * Screen.devicePixelRatio)

            CircleIcon {
                anchors.centerIn: parent
                visible: root.isVideoThumb
                size: 52
                iconSize: 32
                iconName: "play"
                color: Qt.rgba(0, 0, 0, imageHover.hovered ? 0.7 : 0.5)
            }

            HoverHandler {
                id: imageHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: root.timeline.openImage(root.file, undefined, root.msgId)
            }
        }
    }

    Component {
        id: gifComponent

        AnimatedImage {
            source: root.file
            asynchronous: true
            fillMode: Image.PreserveAspectFit

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: root.timeline.openImage(root.file, undefined, root.msgId)
            }
        }
    }

    Component {
        id: fileComponent

        Card {
            // Videos play in the viewer (with the chat's other images and videos).
            onClicked: root.viewType === "Video" ? root.timeline.openImage(root.file, undefined, root.msgId) : Qt.openUrlExternally(root.file)

            CircleIcon {
                iconName: ({ Audio: "audio", Voice: "audio", Video: "play", Webxdc: "apps", Vcard: "person" })[root.viewType] || "file"
            }

            CardLabel {
                title: root.fileName
                titleElide: Text.ElideMiddle
                subtitle: root.fileSize
            }
        }
    }

    Component {
        id: audioComponent

        Card {
            id: audioCard

            // The timeline's player, while it has this message.
            readonly property var player: root.timeline && root.timeline.audio && root.timeline.audio.msgId === root.msgId ? root.timeline.audio : null
            readonly property bool playing: !!player && player.playing
            readonly property real position: player ? player.position : 0
            readonly property real length: player && player.duration > 0 ? player.duration : root.duration
            readonly property bool failed: !!player && player.failed

            function time(ms, round) {
                const s = (round ? Math.round : Math.floor)(Math.max(0, ms) / 1000)
                return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + s % 60
            }

            clickable: false

            CircleIcon {
                iconName: audioCard.playing ? "pause" : "play"
                color: playHover.hovered ? Qt.lighter(Theme.highlight, 1.15) : Theme.highlight

                HoverHandler {
                    id: playHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: root.timeline.toggleAudio(root.msgId, root.file)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.viewType === "Voice" ? qsTr("Voice message") : root.fileName
                        color: Theme.text
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }

                    Text {
                        // Where it is while playing (or paused part way), else the length.
                        text: audioCard.player && (audioCard.playing || audioCard.position > 0) ? audioCard.time(audioCard.position)
                            : audioCard.length > 0 ? audioCard.time(audioCard.length, true) : ""
                        color: Theme.buttonText
                        font.pointSize: Theme.fs(12)
                        font.features: { "tnum": 1 }
                    }
                }

                SeekBar {
                    Layout.fillWidth: true
                    visible: !audioCard.failed
                    to: Math.max(1, audioCard.length)
                    value: audioCard.position
                    enabled: audioCard.length > 0
                    onMoved: root.timeline.seekAudio(root.msgId, root.file, value)
                }

                Text {
                    Layout.fillWidth: true
                    visible: audioCard.failed
                    text: audioCard.failed ? qsTr("Can't be played here (%1)").arg(audioCard.player.errorString || qsTr("unknown format")) : ""
                    color: Theme.red
                    font.pointSize: Theme.fs(12)
                    elide: Text.ElideRight
                }
            }
        }
    }

    Component {
        id: webxdcComponent

        Card {
            implicitHeight: 64
            clickable: Backend.webxdc.available
            hoverable: true
            onClicked: Backend.webxdc.open(root.msgId)

            MediaIcon {
                size: 48
                radius: 8
                iconSize: 26
                iconName: "apps"
                source: root.webxdcIcon
            }

            CardLabel {
                title: root.webxdcName
                subtitle: root.webxdcSummary
            }

            NButton {
                visible: Backend.webxdc.available
                text: qsTr("Start")
                onClicked: Backend.webxdc.open(root.msgId)
            }
        }
    }

    Component {
        id: vcardComponent

        Card {
            implicitHeight: 64
            onClicked: root.timeline.startVcardChat(root.msgId, root.vcardName)

            Avatar {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                url: root.vcardAvatar
                name: root.vcardName
                avatarColor: root.vcardColor
            }

            CardLabel {
                title: root.vcardName
            }
        }
    }

    Component {
        id: callComponent

        Card {
            id: callCard

            readonly property bool failed: root.callState === "missed" || root.callState === "declined" || root.callState === "canceled"
            readonly property bool ringingIncoming: !root.outgoing && root.callState === "alerting"
            readonly property bool canCallBack: Backend.calls.available && !Backend.calls.active
                                               && !!Backend.chatInfo.contactId && !!Backend.chatInfo.canSend

            clickable: ringingIncoming ? Backend.calls.available && !Backend.calls.active : canCallBack
            onClicked: ringingIncoming ? Backend.calls.answerMessage(root.msgId) : Backend.calls.startCall(root.callVideo)

            ToolTip.visible: hovered && clickable
            ToolTip.delay: 400
            ToolTip.text: ringingIncoming ? qsTr("Answer") : qsTr("Call back")

            CircleIcon {
                color: callCard.failed ? Theme.red : Theme.highlight
                iconName: root.callState === "missed" ? "callMissed" : root.callVideo ? "video" : "call"
            }

            CardLabel {
                title: ({ missed: qsTr("Missed call"), declined: qsTr("Declined call"), canceled: qsTr("Canceled call") })[root.callState]
                       || (root.callVideo ? qsTr("Video call") : qsTr("Audio call"))
                subtitle: {
                    switch (root.callState) {
                    case "completed": {
                        const mins = Math.floor(root.callDuration / 60)
                        return mins < 1 ? qsTr("Less than 1 minute") : mins === 1 ? qsTr("1 minute") : qsTr("%1 minutes").arg(mins)
                    }
                    case "alerting":
                        return root.outgoing ? qsTr("Ringing…") : qsTr("Incoming call")
                    case "active":
                        return qsTr("Ongoing call")
                    default:
                        return ""
                    }
                }
            }
        }
    }

    Component {
        id: reactionsComponent

        Flow {
            spacing: 4

            Repeater {
                model: root.reactions

                delegate: Rectangle {
                    id: reaction

                    required property var modelData

                    width: reactionRow.implicitWidth + 14
                    height: 26
                    radius: 13
                    color: modelData.mine ? Qt.alpha(Theme.highlight, 0.25) : Theme.reactionBackground
                    border.width: 1
                    border.color: modelData.mine ? Theme.highlight : reactionHover.hovered ? Theme.buttonText : "transparent"

                    Row {
                        id: reactionRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: reaction.modelData.emoji
                            font.pointSize: Theme.fs(14)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: reaction.modelData.count
                            color: Theme.text
                            font.pointSize: Theme.fs(12)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    HoverHandler {
                        id: reactionHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: Backend.react(root.msgId, reaction.modelData.emoji)
                    }
                }
            }
        }
    }

    Component {
        id: actionsComponent

        Rectangle {
            width: actions.implicitWidth + 8
            height: 32
            radius: 4
            color: Theme.window
            border.color: Theme.separator

            Row {
                id: actions
                anchors.centerIn: parent

                IconButton {
                    id: reactButton
                    iconName: "emoji"
                    iconSize: 18
                    tip: qsTr("React")
                    onClicked: root.timeline.openReactionPicker(root.msgId, reactButton)
                }

                IconButton {
                    iconName: "reply"
                    iconSize: 18
                    tip: qsTr("Reply")
                    onClicked: root.timeline.replyTo(root.msgId)
                }

                IconButton {
                    id: moreButton
                    iconName: "more"
                    iconSize: 18
                    tip: qsTr("Options")
                    onClicked: root.timeline.openMessageMenu(root, moreButton)
                }
            }
        }
    }
}
