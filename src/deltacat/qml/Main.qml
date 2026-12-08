import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DeltaCat

ApplicationWindow {
    id: win

    width: 1180
    height: 760
    minimumWidth: 720
    minimumHeight: 480
    visible: true
    title: Backend.chatInfo.name ? Backend.chatInfo.name + " – DeltaCat" : "DeltaCat"
    color: Theme.window
    font.pointSize: Theme.fontSize

    palette.window: Theme.window
    palette.windowText: Theme.text
    palette.base: Theme.base
    palette.alternateBase: Theme.alternateBase
    palette.text: Theme.text
    palette.button: Theme.alternateBase
    palette.buttonText: Theme.text
    palette.highlight: Theme.highlight
    palette.highlightedText: Theme.highlightedText
    palette.placeholderText: Theme.buttonText
    palette.toolTipBase: Theme.base
    palette.toolTipText: Theme.text
    palette.light: Theme.alternateBase
    palette.mid: Theme.separator
    palette.dark: Theme.buttonText
    palette.midlight: Theme.hover

    Settings {
        id: settings
        category: "ui"
        property bool darkTheme: true
        property real roomListWidth: 320
    }

    component AppShortcut: Shortcut {
        context: Qt.ApplicationShortcut
        enabled: !!Backend.selfInfo.configured
    }

    function applyTheme() {
        settings.darkTheme = Theme.dark
        Backend.settings.setColors(Theme.text, Theme.separator)
    }

    Component.onCompleted: {
        Theme.dark = settings.darkTheme
        applyTheme()
    }

    Connections {
        target: Theme
        function onDarkChanged() {
            win.applyTheme()
        }
    }

    AppShortcut {
        sequence: "Ctrl+K"
        onActivated: quickSwitcher.open()
    }

    AppShortcut {
        sequences: [StandardKey.Preferences, "Ctrl+,"]
        onActivated: settingsDialog.show(0)
    }

    AppShortcut {
        sequence: "Ctrl+PgUp"
        onActivated: Backend.selectAdjacentChat(-1)
    }

    AppShortcut {
        sequence: "Ctrl+PgDown"
        onActivated: Backend.selectAdjacentChat(1)
    }

    onActiveChanged: Backend.setWindowActive(active)
    onClosing: if (roomList.width > 0) settings.roomListWidth = roomList.width

    Connections {
        target: Backend
        function onNotice(text) {
            snackbar.show(text)
        }
        function onInviteRequested(info) {
            win.qrDialog().showInvite(info)
        }
        function onUrlRequested(url) {
            if (Backend.selfInfo.configured)
                win.qrDialog().openLink(url)
            else
                loginPage.openLink(url)
        }
        function onMessageRequested(chatId, msgId) {
            win.raiseWindow()
        }
        function onForwardRequested(msgId) {
            win.pickChat(qsTr("Forward to…"), chatId => Backend.forwardMessage(msgId, chatId))
        }
        function onShareContactRequested(contactId) {
            win.pickChat(qsTr("Share contact with…"), chatId => Backend.shareContact(contactId, chatId))
        }
    }

    Connections {
        target: Backend.webxdc
        // webxdc.sendToChat(): choose the chat whose draft gets the app's file/text.
        function onShareRequested(key) {
            win.pickChat(qsTr("Send to chat…"), chatId => Backend.webxdc.shareTo(key, chatId), () => Backend.webxdc.shareCancelled(key))
        }
    }

    // Startup error, e.g. the accounts directory is used by another Delta Chat app.
    Rectangle {
        anchors.fill: parent
        visible: Backend.startupError !== ""
        color: Theme.window

        Column {
            anchors.centerIn: parent
            width: Math.min(560, parent.width - 48)
            spacing: Theme.paddingLarge

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "error"
                width: 64
                height: 64
                color: Theme.red
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Could not start Delta Chat")
                color: Theme.text
                font.pointSize: Theme.fs(20)
                font.weight: Font.DemiBold
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("Accounts directory: %1\n\n%2\n\nIf another Delta Chat app uses this directory, close it first.").arg(Backend.accountsDir).arg(Backend.startupError)
                color: Theme.buttonText
            }

            NButton {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Quit")
                onClicked: Qt.quit()
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        visible: Backend.startupError === ""
        spacing: 0

        CommunitiesBar {
            Layout.fillHeight: true
            visible: Backend.accounts.count > 1 || !!Backend.selfInfo.configured
            onAddAccountRequested: Backend.addAccount()
            onSettingsRequested: settingsDialog.show(0)
            onProfileRequested: settingsDialog.show(0)
        }

        LoginPage {
            id: loginPage
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !Backend.selfInfo.configured
            onScanRequested: callback => win.showQrPicker(callback)
        }

        SplitView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !!Backend.selfInfo.configured
            orientation: Qt.Horizontal

            handle: Rectangle {
                implicitWidth: 1
                color: SplitHandle.hovered || SplitHandle.pressed ? Theme.highlight : Theme.separator

                Rectangle {
                    anchors.centerIn: parent
                    width: 7
                    height: parent.height
                    color: "transparent"
                }
            }

            RoomList {
                id: roomList
                SplitView.preferredWidth: settings.roomListWidth
                SplitView.minimumWidth: 220
                SplitView.maximumWidth: 480
                onStartChatRequested: inputDialog.ask(qsTr("Start new chat"), qsTr("Enter an email address or paste an invite link."), "alice@example.org", "", qsTr("Start chat"), text => Backend.startChat(text))
                onCreateGroupRequested: inputDialog.ask(qsTr("Create new group"), qsTr("After creating the group, share its invite link (chat menu → Copy invite link) with the people you want to add."), qsTr("Group name"), "", qsTr("Create"), text => Backend.createGroup(text))
                onCreateChannelRequested: inputDialog.ask(qsTr("Create new channel"), qsTr("Only you can post in a channel; recipients can read but not reply, and don't see each other. After creating it, share its invite link (chat menu → Invite with QR code) with the people you want to reach."), qsTr("Channel name"), "", qsTr("Create"), text => Backend.createChannel(text))
                onSearchRequested: quickSwitcher.open()
                onQrRequested: win.showQrDialog(0)
                onSettingsRequested: settingsDialog.show(0)
                onProfileRequested: settingsDialog.show(0)
                onAllMediaRequested: timelineView.openMedia(0, "")
                onRemoveAccountRequested: {
                    const acc = Backend.currentAccountId
                    confirmDialog.ask(qsTr("Remove profile"), qsTr("Remove the profile %1 and all its messages from this device? This can't be undone.").arg(Backend.selfInfo.name || ""), qsTr("Remove"), () => Backend.removeAccount(acc))
                }
                onDeleteChatRequested: (chatId, kind) => win.confirmDeleteChat(chatId, kind)
            }

            Timeline {
                id: timelineView
                SplitView.fillWidth: true
                SplitView.minimumWidth: 360
                onTextDialogRequested: (title, text) => textDialog.show(title, text)
                onConfirmRequested: (title, text, action, callback, destructive) => confirmDialog.ask(title, text, action, callback, destructive)
                onDeleteChatRequested: (chatId, kind) => win.confirmDeleteChat(chatId, kind)
            }
        }
    }

    InputDialog {
        id: inputDialog
    }

    TextDialog {
        id: textDialog
    }

    ConfirmDialog {
        id: confirmDialog
    }

    Snackbar {
        id: snackbar
    }

    QuickSwitcher {
        id: quickSwitcher
    }

    SettingsDialog {
        id: settingsDialog
        onUserRequested: contactId => timelineView.openUserInfo(contactId)
    }

    // Loaded by URL so QtWebEngine is only needed while calling.
    Loader {
        active: Backend.calls.active && Backend.calls.available
        source: "DeltaCat/CallWindow.qml"
    }

    Loader {
        active: Backend.webxdc.available
        source: "DeltaCat/WebxdcWindows.qml"
    }

    // Loaded on first use: QtMultimedia (camera) is only initialized when needed.
    Loader {
        id: qrDialogLoader
        active: false
        sourceComponent: QrDialog {}
    }

    function qrDialog() {
        qrDialogLoader.active = true
        return qrDialogLoader.item
    }

    // kind: Backend's deleteKind – "channel" (own channel), "leave" (left first) or "".
    function confirmDeleteChat(chatId, kind) {
        if (kind === "channel")
            confirmDialog.ask(qsTr("Delete channel"), qsTr("Delete this channel and all its messages from this device? You can't post to it any more; recipients keep the messages they already received."), qsTr("Delete channel"), () => Backend.deleteChat(chatId))
        else if (kind === "leave")
            confirmDialog.ask(qsTr("Delete and leave chat"), qsTr("Leave this chat and delete it and all its messages from this device? The others see that you're gone."), qsTr("Delete and leave"), () => Backend.deleteChat(chatId))
        else
            confirmDialog.ask(qsTr("Delete chat"), qsTr("Delete this chat and all its messages from this device?"), qsTr("Delete"), () => Backend.deleteChat(chatId))
    }

    function showQrDialog(tab) {
        const d = qrDialog()
        d.pickOnly = false
        d.show(tab)
    }

    // Scan or paste a code and pass its text to `callback` (login page).
    function showQrPicker(callback) {
        const d = qrDialog()
        d.pickOnly = true
        d.pickCallback = callback
        d.show(1)
    }

    function raiseWindow() {
        if (win.visibility === Window.Minimized || win.visibility === Window.Hidden)
            win.showNormal()
        win.raise()
        win.requestActivate()
    }

    function pickChat(title, callback, cancelled) {
        raiseWindow()
        quickSwitcher.pick(title, callback, cancelled)
    }
}
