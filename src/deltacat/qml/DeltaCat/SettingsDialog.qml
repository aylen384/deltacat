import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Profile settings, structured like Delta Chat Desktop / Android:
// a section list on the left, the selected section's settings on the right.
Popup {
    id: dialog

    readonly property var s: Backend.settings
    readonly property var v: s.values
    readonly property var sd: s.secondDevice
    property int section: 0

    signal userRequested(int contactId)

    readonly property var sections: [
        { title: qsTr("Profile"), icon: "person" },
        { title: qsTr("Chats and media"), icon: "chat" },
        { title: qsTr("Notifications"), icon: "notifications" },
        { title: qsTr("Appearance"), icon: "palette" },
        { title: qsTr("Relays"), icon: "dns" },
        { title: qsTr("Connectivity"), icon: "signal" },
        { title: qsTr("Storage"), icon: "storage" },
        { title: qsTr("Add second device"), icon: "devices" },
        { title: qsTr("Backup"), icon: "backup" }
    ]

    function show(index) {
        section = index || 0
        open()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(860, parent.width - 32)
    height: Math.min(640, parent.height - 32)
    modal: true
    focus: true
    padding: 0

    onOpened: {
        contentItem.forceActiveFocus()
        s.reload()
        loadProfileFields()
        if (section === 6)
            s.reloadStorage()
    }
    onSectionChanged: if (opened && section === 6) s.reloadStorage()

    function loadProfileFields() {
        nameField.text = v.displayName || ""
        statusField.text = v.status || ""
        tagField.text = v.privateTag || ""
    }

    Connections {
        target: Backend
        enabled: dialog.opened
        function onAccountChanged() {
            dialog.s.reload()
            dialog.loadProfileFields()
            dialog.s.clearJob()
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

    // ------------------------------------------------------------------ building blocks

    component SectionHeader: Text {
        Layout.fillWidth: true
        Layout.topMargin: 12
        color: Theme.highlight
        font.pointSize: Theme.fs(12)
        font.weight: Font.Bold
        font.capitalization: Font.AllUppercase
    }

    component Hint: Text {
        Layout.fillWidth: true
        color: Theme.buttonText
        font.pointSize: Theme.fs(12)
        wrapMode: Text.Wrap
    }

    component NSwitch: Switch {
        id: sw

        indicator: Rectangle {
            implicitWidth: 38
            implicitHeight: 20
            x: sw.leftPadding
            y: (sw.height - height) / 2
            radius: 10
            color: sw.checked ? Theme.highlight : Theme.alternateBase
            border.color: sw.checked ? Theme.highlight : Theme.separator

            Rectangle {
                x: sw.checked ? parent.width - width - 2 : 2
                y: 2
                width: 16
                height: 16
                radius: 8
                color: "white"

                Behavior on x {
                    NumberAnimation {
                        duration: 120
                    }
                }
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component SwitchRow: RowLayout {
        id: switchRow

        property string title
        property string description
        property bool checked
        signal toggled(bool on)

        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: switchRow.title
                color: Theme.text
                font.pointSize: Theme.fontSize
                wrapMode: Text.Wrap
            }

            Hint {
                visible: text !== ""
                text: switchRow.description
            }
        }

        NSwitch {
            checked: switchRow.checked
            onToggled: switchRow.toggled(checked)
        }
    }

    component ComboRow: RowLayout {
        id: comboRow

        property string title
        property string description
        property var options: []
        property int value
        signal activated(int value)

        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: comboRow.title
                color: Theme.text
                font.pointSize: Theme.fontSize
                wrapMode: Text.Wrap
            }

            Hint {
                visible: text !== ""
                text: comboRow.description
            }
        }

        NCombo {
            model: comboRow.options
            currentIndex: Math.max(0, comboRow.options.findIndex(o => o.value === comboRow.value))
            onActivated: index => comboRow.activated(comboRow.options[index].value)
        }
    }

    component JobStatus: ColumnLayout {
        id: jobStatus

        property string kind
        readonly property var job: dialog.s.job
        readonly property bool mine: job.kind === kind

        visible: mine && (job.busy || !!job.status || !!job.error)
        Layout.fillWidth: true
        spacing: 6

        ProgressBar {
            id: jobProgress
            visible: !!jobStatus.job.busy
            Layout.fillWidth: true
            from: 0
            to: 1000
            value: jobStatus.job.progress || 0
            indeterminate: !jobStatus.job.progress

            background: Rectangle {
                implicitHeight: 4
                radius: 2
                color: Theme.separator
            }
        }

        Hint {
            visible: text !== ""
            text: jobStatus.mine ? (jobStatus.job.status || "") : ""
            color: Theme.text
        }

        Hint {
            visible: text !== ""
            text: jobStatus.mine ? (jobStatus.job.error || "") : ""
            color: Theme.red
        }

        NButton {
            visible: !!jobStatus.job.busy
            text: qsTr("Cancel")
            primary: false
            onClicked: dialog.s.cancelJob()
        }
    }

    component Page: Flickable {
        id: page

        default property alias content: pageColumn.data

        clip: true
        contentWidth: width
        contentHeight: pageColumn.implicitHeight + 40
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        WheelScroll {
            flickable: page
        }

        ColumnLayout {
            id: pageColumn
            x: 24
            y: 16
            width: page.width - 48
            spacing: 14
        }
    }

    // ------------------------------------------------------------------ layout

    contentItem: RowLayout {
        spacing: 0

        // Section list
        Rectangle {
            Layout.preferredWidth: 210
            Layout.fillHeight: true
            color: Theme.sidebar === Theme.window ? Theme.base : Theme.sidebar
            radius: 6

            // Square off the right side of the rounded rectangle.
            Rectangle {
                anchors.right: parent.right
                width: 6
                height: parent.height
                color: parent.color
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 2

                Text {
                    Layout.margins: 8
                    text: qsTr("Settings")
                    color: Theme.sidebar === Theme.window ? Theme.text : Theme.sidebarText
                    font.pointSize: Theme.fs(18)
                    font.weight: Font.Bold
                }

                Repeater {
                    model: dialog.sections

                    delegate: ItemDelegate {
                        id: navItem

                        required property var modelData
                        required property int index

                        readonly property bool current: dialog.section === index
                        readonly property color fg: current ? Theme.highlightedText : (Theme.sidebar === Theme.window ? Theme.text : Theme.sidebarText)

                        Layout.fillWidth: true
                        implicitHeight: 36
                        hoverEnabled: true
                        leftPadding: 10
                        topPadding: 0
                        bottomPadding: 0
                        onClicked: dialog.section = index

                        background: Rectangle {
                            radius: 4
                            color: navItem.current ? Theme.highlight : navItem.hovered ? Qt.alpha(navItem.fg, 0.08) : "transparent"
                        }

                        contentItem: RowLayout {
                            spacing: 10

                            Icon {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                iconName: navItem.modelData.icon
                                color: navItem.fg
                            }

                            Text {
                                Layout.fillWidth: true
                                text: navItem.modelData.title
                                color: navItem.fg
                                font.pointSize: Theme.fontSize
                                elide: Text.ElideRight
                            }
                        }

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }

        // Section content
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                Layout.leftMargin: 24
                Layout.rightMargin: 8

                Text {
                    Layout.fillWidth: true
                    text: dialog.sections[dialog.section].title
                    color: Theme.text
                    font.pointSize: Theme.fs(16)
                    font.weight: Font.Bold
                }

                IconButton {
                    iconName: "close"
                    onClicked: dialog.close()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.separator
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: dialog.section

                // 0 Profile
                Page {
                    RowLayout {
                        spacing: 16

                        Item {
                            Layout.preferredWidth: 72
                            Layout.preferredHeight: 72

                            Avatar {
                                anchors.fill: parent
                                url: dialog.v.avatar || ""
                                name: nameField.text || Backend.selfInfo.name || ""
                                avatarColor: Backend.selfInfo.color || Theme.highlight
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                visible: avatarHover.hovered
                                color: Qt.rgba(0, 0, 0, 0.5)

                                Icon {
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    iconName: "edit"
                                    color: "white"
                                }
                            }

                            HoverHandler {
                                id: avatarHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                onTapped: avatarMenu.popup()
                            }

                            NMenu {
                                id: avatarMenu

                                NMenuItem {
                                    text: qsTr("Choose picture…")
                                    onTriggered: avatarDialog.open()
                                }
                                NMenuItem {
                                    text: qsTr("Remove picture")
                                    enabled: !!dialog.v.avatar
                                    onTriggered: {
                                        Backend.setAvatar("")
                                        dialog.s.reload()
                                    }
                                }
                            }

                            NFileDialog {
                                id: avatarDialog
                                title: qsTr("Choose a profile picture")
                                nameFilters: [qsTr("Images (*.png *.jpg *.jpeg *.webp *.gif)")]
                                onAccepted: urls => {
                                    Backend.setAvatar(urls[0])
                                    dialog.s.reload()
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                text: Backend.selfInfo.name || ""
                                color: Theme.text
                                font.pointSize: Theme.fs(16)
                                font.weight: Font.Bold
                            }

                            Hint {
                                text: qsTr("Your name, picture and bio are synced to your other devices.")
                            }
                        }
                    }

                    NTextField {
                        id: nameField
                        Layout.fillWidth: true
                        label: qsTr("Your name")
                    }

                    // Bio (selfstatus), as in the Android app; may have several lines.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(Math.max(72, statusField.implicitHeight + 24), 160)
                        color: Theme.base
                        radius: 2

                        Text {
                            x: 8
                            y: 5
                            text: qsTr("Bio")
                            font.pointSize: Theme.fs(11)
                            color: statusField.activeFocus ? Theme.highlight : Theme.buttonText
                        }

                        ScrollView {
                            anchors.fill: parent
                            anchors.topMargin: 20
                            anchors.bottomMargin: 2

                            TextArea {
                                id: statusField
                                placeholderText: qsTr("Tell others a bit about yourself")
                                placeholderTextColor: Theme.buttonText
                                color: Theme.text
                                selectionColor: Theme.highlight
                                selectedTextColor: Theme.highlightedText
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                leftPadding: 8
                                rightPadding: 8
                                topPadding: 2
                                background: null
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: statusField.activeFocus ? 2 : 1
                            color: statusField.activeFocus ? Theme.highlight : Theme.separator
                        }
                    }

                    // Same explanation as the Android app (pref_who_can_see_profile_explain).
                    Hint {
                        text: qsTr("Your profile image, name and bio will be sent together with your messages when communicating with other users.")
                    }

                    NTextField {
                        id: tagField
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        label: qsTr("Profile label")
                        placeholderText: qsTr("e.g. Work, Family")
                    }

                    // Android: profile_tag_explain
                    Hint {
                        text: qsTr("Set a label that is visible only for you; helping you to differ between your profiles.")
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        spacing: 8
                        visible: nameField.text !== (dialog.v.displayName || "") || statusField.text !== (dialog.v.status || "") || tagField.text !== (dialog.v.privateTag || "")

                        NButton {
                            text: qsTr("Revert")
                            primary: false
                            onClicked: dialog.loadProfileFields()
                        }

                        NButton {
                            text: qsTr("Save")
                            onClicked: dialog.s.saveProfile(nameField.text, statusField.text, tagField.text)
                        }
                    }

                    SectionHeader {
                        text: qsTr("Invite")
                    }

                    Hint {
                        text: qsTr("Share your invite link so others can start an end-to-end encrypted chat with you.")
                    }

                    NButton {
                        text: qsTr("Show my invite code")
                        primary: false
                        onClicked: Backend.showMyInvite()
                    }
                }

                // 1 Chats and media
                Page {
                    SectionHeader {
                        text: qsTr("Privacy")
                    }

                    SwitchRow {
                        title: qsTr("Read receipts")
                        description: qsTr("Tell others when you have read their messages. If you turn this off, you won't see their read receipts either.")
                        checked: !!dialog.v.readReceipts
                        onToggled: on => dialog.s.setReadReceipts(on)
                    }

                    SectionHeader {
                        text: qsTr("Blocked contacts")
                    }

                    Hint {
                        text: dialog.s.blocked.length > 0 ? qsTr("You don't receive messages from blocked contacts. Click a contact for details.") : qsTr("You haven't blocked anybody.")
                    }

                    Repeater {
                        model: dialog.s.blocked

                        delegate: ContactRow {
                            id: blockedRow

                            required property var modelData

                            Layout.fillWidth: true
                            avatar: modelData.avatar
                            name: modelData.name
                            avatarColor: modelData.color
                            suffix: modelData.address !== modelData.name ? modelData.address : ""
                            onClicked: dialog.userRequested(modelData.contactId)

                            NButton {
                                text: qsTr("Unblock")
                                primary: false
                                onClicked: dialog.s.unblock(blockedRow.modelData.contactId)
                            }
                        }
                    }

                    SectionHeader {
                        text: qsTr("Media")
                    }

                    ComboRow {
                        title: qsTr("Outgoing media quality")
                        description: qsTr("“Worse quality” makes images and videos smaller, which saves data and storage.")
                        options: [
                            { text: qsTr("Balanced"), value: 0 },
                            { text: qsTr("Worse quality, small size"), value: 1 }
                        ]
                        value: dialog.v.mediaQuality || 0
                        onActivated: value => dialog.s.setMediaQuality(value)
                    }

                    ComboRow {
                        title: qsTr("Download messages automatically")
                        description: qsTr("Larger messages can be downloaded manually.")
                        options: [
                            { text: qsTr("Always"), value: 0 },
                            { text: qsTr("Up to 160 KiB"), value: 163840 },
                            { text: qsTr("Up to 640 KiB"), value: 655360 },
                            { text: qsTr("Up to 5 MiB"), value: 5242880 },
                            { text: qsTr("Up to 25 MiB"), value: 26214400 }
                        ]
                        value: dialog.v.downloadLimit || 0
                        onActivated: value => dialog.s.setDownloadLimit(value)
                    }

                    SectionHeader {
                        text: qsTr("Delete old messages")
                    }

                    ComboRow {
                        id: deleteRow
                        title: qsTr("Delete messages from this device")
                        description: qsTr("Messages older than this are deleted from this device only, including media and files. This can't be undone.")
                        options: [
                            { text: qsTr("Never"), value: 0 },
                            { text: qsTr("After 1 hour"), value: 3600 },
                            { text: qsTr("After 1 day"), value: 86400 },
                            { text: qsTr("After 1 week"), value: 604800 },
                            { text: qsTr("After 4 weeks"), value: 2419200 },
                            { text: qsTr("After 1 year"), value: 31536000 }
                        ]
                        value: dialog.v.deleteDeviceAfter || 0
                        onActivated: value => {
                            if (value === 0) {
                                dialog.s.setDeleteDeviceAfter(0)
                                return
                            }
                            const label = options.find(o => o.value === value).text.toLowerCase()
                            confirm.ask(qsTr("Delete old messages"), qsTr("Delete all messages on this device %1? This includes messages you already have and can't be undone.").arg(label), qsTr("Delete"), () => dialog.s.setDeleteDeviceAfter(value))
                            // Show the stored value until confirmed.
                            dialog.s.reload()
                        }
                    }

                    SectionHeader {
                        text: qsTr("Apps")
                    }

                    Hint {
                        text: qsTr("Where the app button next to the message field finds webxdc apps to add to a chat. Leave empty for the default (%1).").arg(dialog.s.defaultWebxdcStoreUrl)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        NTextField {
                            id: storeUrl
                            Layout.fillWidth: true
                            label: qsTr("App store")
                            placeholderText: dialog.s.defaultWebxdcStoreUrl
                            text: dialog.s.webxdcStoreUrl === dialog.s.defaultWebxdcStoreUrl ? "" : dialog.s.webxdcStoreUrl
                            onAccepted: dialog.s.setWebxdcStoreUrl(text)
                            onEditingFinished: dialog.s.setWebxdcStoreUrl(text)
                        }

                        NButton {
                            text: qsTr("Reset")
                            primary: false
                            enabled: dialog.s.webxdcStoreUrl !== dialog.s.defaultWebxdcStoreUrl
                            onClicked: {
                                storeUrl.text = ""
                                dialog.s.setWebxdcStoreUrl("")
                            }
                        }
                    }
                }

                // 2 Notifications
                Page {
                    SwitchRow {
                        title: qsTr("Desktop notifications")
                        description: qsTr("Show a notification for new messages while the chat isn't open. Muted chats only notify about mentions (see below).")
                        checked: !!dialog.v.notifications
                        onToggled: on => dialog.s.setNotificationsEnabled(on)
                    }

                    SwitchRow {
                        title: qsTr("Mentions in muted groups")
                        description: qsTr("Notify about replies and reactions to your messages and about app notifications for you, even in muted groups.")
                        checked: !!dialog.v.mentions
                        onToggled: on => dialog.s.setMentionNotifications(on)
                    }

                    SectionHeader {
                        text: qsTr("Sounds")
                    }

                    SwitchRow {
                        title: qsTr("Message sound")
                        description: qsTr("Play a sound for new messages while the chat isn't open. Muted chats only play it for mentions.")
                        checked: !!dialog.v.messageSound
                        onToggled: on => dialog.s.setSound("message", on)
                    }

                    SwitchRow {
                        title: qsTr("Incoming call sound")
                        description: qsTr("Ring while a call is coming in.")
                        checked: !!dialog.v.incomingCallSound
                        onToggled: on => dialog.s.setSound("incomingCall", on)
                    }

                    SwitchRow {
                        title: qsTr("Outgoing call tone")
                        description: qsTr("Play a ringing tone while waiting for the other person to answer.")
                        checked: !!dialog.v.outgoingCallSound
                        onToggled: on => dialog.s.setSound("outgoingCall", on)
                    }
                }

                // 3 Appearance
                Page {
                    ComboRow {
                        title: qsTr("Theme")
                        options: [
                            { text: qsTr("Dark"), value: 1 },
                            { text: qsTr("Light"), value: 0 }
                        ]
                        value: Theme.dark ? 1 : 0
                        onActivated: value => Theme.dark = value === 1
                    }
                }

                // 4 Relays
                Page {
                    Hint {
                        text: qsTr("Relays are the servers your messages are sent and received through. With several relays, messages still arrive if one of them is down.")
                    }

                    Repeater {
                        model: dialog.s.transports

                        delegate: Rectangle {
                            id: relay

                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 52
                            radius: 4
                            color: Theme.base

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 6
                                spacing: 10

                                Icon {
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    iconName: "dns"
                                    color: Theme.buttonText
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: relay.modelData.addr.split("@").pop()
                                        color: Theme.text
                                        font.pointSize: Theme.fontSize
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Hint {
                                        visible: !!relay.modelData.sending
                                        text: qsTr("Used for sending")
                                    }
                                }

                                IconButton {
                                    iconName: "edit"
                                    tip: qsTr("Server settings")
                                    onClicked: relayEditor.edit(relay.modelData)
                                }

                                IconButton {
                                    iconName: "delete"
                                    enabled: dialog.s.transports.length > 1
                                    opacity: enabled ? 1 : 0.4
                                    tip: enabled ? qsTr("Remove relay") : qsTr("The last relay can't be removed")
                                    onClicked: confirm.ask(qsTr("Remove relay"), qsTr("Stop using %1? Messages that are only on this relay won't be received any more.").arg(relay.modelData.addr.split("@").pop()), qsTr("Remove"), () => dialog.s.deleteRelay(relay.modelData.addr))
                                }
                            }
                        }
                    }

                    SectionHeader {
                        text: qsTr("Add relay")
                    }

                    Hint {
                        text: qsTr("Paste a relay link (DCACCOUNT:… or DCLOGIN:…), e.g. from a chatmail relay's website.")
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        NTextField {
                            id: relayLink
                            Layout.fillWidth: true
                            placeholderText: "DCACCOUNT:https://… / DCLOGIN:…"
                            enabled: !dialog.s.job.busy
                            onAccepted: addRelayButton.clicked()
                        }

                        NButton {
                            id: addRelayButton
                            text: qsTr("Add")
                            enabled: relayLink.text.trim() !== "" && !dialog.s.job.busy
                            onClicked: {
                                dialog.s.addRelay(relayLink.text)
                                relayLink.text = ""
                            }
                        }
                    }

                    Text {
                        text: emailRelay.visible ? qsTr("Hide email login") : qsTr("Use an existing email account instead…")
                        color: Theme.highlight
                        font.pointSize: Theme.fs(12)

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: emailRelay.visible = !emailRelay.visible
                        }
                    }

                    EmailLoginForm {
                        id: emailRelay
                        objectName: "relayEmailForm"
                        visible: false
                        Layout.fillWidth: true
                        busy: !!dialog.s.job.busy
                        submitText: qsTr("Add email relay")
                        onSubmitted: params => {
                            dialog.s.addRelayWithParams(params)
                            clearPassword()
                        }
                    }

                    JobStatus {
                        kind: "relay"
                    }
                }

                // 5 Connectivity
                Page {
                    TextEdit {
                        Layout.fillWidth: true
                        text: dialog.s.connectivityHtml
                        textFormat: TextEdit.RichText
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        selectionColor: Theme.highlight
                        font.pointSize: Theme.fontSize
                    }

                    Hint {
                        text: qsTr("This page updates automatically.")
                    }
                }

                // 6 Storage
                Page {
                    RowLayout {
                        spacing: 8

                        Text {
                            text: qsTr("This profile uses")
                            color: Theme.text
                            font.pointSize: Theme.fontSize
                        }

                        Text {
                            text: dialog.s.storage.size || "…"
                            color: Theme.text
                            font.pointSize: Theme.fontSize
                            font.weight: Font.Bold
                        }

                        Text {
                            text: qsTr("on this device.")
                            color: Theme.text
                            font.pointSize: Theme.fontSize
                        }
                    }

                    Hint {
                        text: qsTr("Storage used on your relays is shown under Connectivity.")
                    }

                    TextArea {
                        Layout.fillWidth: true
                        text: dialog.s.storage.report || ""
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
                    }

                    NButton {
                        text: qsTr("Refresh")
                        primary: false
                        onClicked: dialog.s.reloadStorage()
                    }
                }

                // 7 Add second device
                Page {
                    Hint {
                        text: qsTr("Use this profile on another device too. The other device copies everything from here, so both are in sync afterwards. Both devices must be on the same network.")
                        color: Theme.text
                    }

                    NButton {
                        visible: !dialog.sd.busy
                        text: qsTr("Add second device")
                        onClicked: dialog.s.startSecondDevice()
                    }

                    BusyIndicator {
                        visible: !!dialog.sd.busy && !dialog.sd.qrImage
                        running: visible
                    }

                    // QR code on white, so scanners can read it in the dark theme too.
                    Rectangle {
                        visible: !!dialog.sd.qrImage
                        // The image picks a size near the requested one so its modules are whole pixels.
                        Layout.preferredWidth: qrImage.implicitWidth + 24
                        Layout.preferredHeight: qrImage.implicitHeight + 24
                        color: "white"
                        radius: 4

                        Image {
                            id: qrImage
                            anchors.centerIn: parent
                            source: dialog.sd.qrImage || ""
                            sourceSize: Qt.size(224, 224)
                            smooth: false
                        }
                    }

                    Hint {
                        visible: text !== ""
                        text: dialog.sd.status || ""
                        color: Theme.text
                    }

                    Hint {
                        visible: text !== ""
                        text: dialog.sd.error || ""
                        color: Theme.red
                    }

                    RowLayout {
                        visible: !!dialog.sd.busy
                        spacing: 8

                        NButton {
                            visible: !!dialog.sd.qr
                            text: qsTr("Copy link")
                            primary: false
                            onClicked: Backend.copyText(dialog.sd.qr)
                        }

                        NButton {
                            text: qsTr("Cancel")
                            primary: false
                            onClicked: dialog.s.cancelSecondDevice()
                        }
                    }

                    SectionHeader {
                        text: qsTr("Advanced")
                    }

                    SwitchRow {
                        title: qsTr("Send copy to self")
                        description: qsTr("Needed so your other devices get the messages you send from here. Delta Chat turns this on by itself when you add a second device.")
                        checked: !!dialog.v.bccSelf
                        onToggled: on => dialog.s.setBccSelf(on)
                    }
                }

                // 8 Backup
                Page {
                    Hint {
                        text: qsTr("Export everything in this profile – chats, media, contacts and your encryption keys – into one file. You can import it in Delta Chat on any device.")
                        color: Theme.text
                    }

                    Hint {
                        text: qsTr("Keep the file safe: anybody who gets it can read your messages.")
                    }

                    NButton {
                        text: qsTr("Export backup…")
                        enabled: !(dialog.s.job.kind === "backup" && dialog.s.job.busy)
                        onClicked: backupFolder.open()
                    }

                    NFileDialog {
                        id: backupFolder
                        title: qsTr("Choose a folder for the backup")
                        selectFolder: true
                        onAccepted: urls => dialog.s.exportBackup(urls[0], "")
                    }

                    JobStatus {
                        kind: "backup"
                    }
                }
            }
        }
    }

    ConfirmDialog {
        id: confirm
    }

    // Edit the server settings of an existing relay.
    Popup {
        id: relayEditor

        property string addr

        function edit(transport) {
            addr = transport.addr
            dialog.s.clearJob()
            editForm.load(transport.params || { addr: transport.addr })
            open()
        }

        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(520, parent.width - 32)
        height: Math.min(editColumn.implicitHeight + 40, parent.height - 32)
        modal: true
        focus: true
        padding: 20

        onOpened: contentItem.forceActiveFocus()

        background: Rectangle {
            color: Theme.window
            radius: 6
            border.color: Theme.separator
        }

        Overlay.modal: Rectangle {
            color: Qt.rgba(0, 0, 0, 0.5)
        }

        contentItem: Flickable {
            id: editFlick
            clip: true
            contentHeight: editColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: editFlick
            }

            ColumnLayout {
                id: editColumn
                width: editFlick.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Relay settings")
                    color: Theme.text
                    font.pointSize: Theme.fs(18)
                    font.weight: Font.Bold
                }

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Changes are tested by logging in again. Leave server fields empty to detect them automatically.")
                    color: Theme.buttonText
                    font.pointSize: Theme.fs(12)
                    wrapMode: Text.Wrap
                }

                EmailLoginForm {
                    id: editForm
                    Layout.fillWidth: true
                    addrEditable: false
                    showSubmit: false
                    busy: !!dialog.s.job.busy
                    onSubmitted: params => dialog.s.updateRelay(params)
                }

                JobStatus {
                    kind: "relay"
                }

                // Same button order as the other dialogs: secondary left, primary right.
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    NButton {
                        text: qsTr("Close")
                        primary: false
                        onClicked: relayEditor.close()
                    }

                    NButton {
                        text: qsTr("Save")
                        enabled: editForm.canSubmit
                        onClicked: editForm.submit()
                    }
                }
            }
        }
    }
}
