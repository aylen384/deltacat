import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine
import QtWebChannel
import DeltaCat

// One window per open webxdc app (Backend.webxdc.apps). Loaded by Main.qml only if
// QtWebEngine is available. The page runs with its own origin and profile, see webxdc.py.
Item {
    id: root

    // The webxdc app store (Backend.webxdc.openStore()): a normal web page, so it uses
    // its own profile with network access, not the apps' sandboxed one. Clicking an .xdc
    // link adds that app to the chat (as a draft, like the Android app does).
    Loader {
        active: !!Backend.webxdc.store.chatId
        sourceComponent: storeWindow
    }

    Component {
        id: storeWindow

        Window {
            id: store

            readonly property var info: Backend.webxdc.store

            function isApp(u) {
                return /\.xdc([?#].*)?$/i.test(String(u))
            }

            function sameSite(u) {
                const a = String(u).match(/^[a-z]+:\/\/[^/]+/i)
                const b = String(info.url || "").match(/^[a-z]+:\/\/[^/]+/i)
                return !!a && !!b && a[0].toLowerCase() === b[0].toLowerCase()
            }

            width: 560
            height: 800
            minimumWidth: 320
            minimumHeight: 360
            flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
            visible: true
            color: Theme.window
            title: qsTr("Add an app to %1").arg(info.chatName || "") + " – DeltaCat"

            Component.onCompleted: {
                storeView.url = info.url
                raise()
                requestActivate()
            }
            onClosing: Backend.webxdc.closeStore()

            Connections {
                target: Backend.webxdc
                function onRaiseRequested(k) {
                    if (k !== "store")
                        return
                    if (store.visibility === Window.Minimized)
                        store.showNormal()
                    store.raise()
                    store.requestActivate()
                }
            }

            Shortcut {
                sequences: [StandardKey.Close]
                onActivated: store.close()
            }

            Shortcut {
                sequences: [StandardKey.Refresh]
                onActivated: storeView.reload()
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    color: Theme.window

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.paddingMedium
                        anchors.rightMargin: Theme.paddingSmall
                        spacing: Theme.paddingMedium

                        IconButton {
                            iconName: "back"
                            iconSize: 18
                            enabled: storeView.canGoBack
                            opacity: enabled ? 1 : 0.4
                            tip: qsTr("Back")
                            onClicked: storeView.goBack()
                        }

                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Add an app to %1").arg(store.info.chatName || "")
                            color: Theme.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        BusyIndicator {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            visible: running
                            running: !!store.info.busy || storeView.loading
                        }

                        IconButton {
                            iconName: "reload"
                            iconSize: 18
                            tip: qsTr("Reload")
                            onClicked: storeView.reload()
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Theme.separator
                    }
                }

                WebEngineView {
                    id: storeView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    profile: Backend.webxdc.storeProfile
                    backgroundColor: Backend.webxdc.darkPages ? "#202228" : "white"

                    settings.javascriptCanOpenWindows: false
                    settings.javascriptCanAccessClipboard: false
                    settings.pluginsEnabled: false
                    settings.screenCaptureEnabled: false
                    settings.navigateOnDropEnabled: false

                    onNavigationRequested: request => {
                        if (store.isApp(request.url)) {
                            request.reject()
                            Backend.webxdc.addFromStore(String(request.url))
                        } else if (!request.isMainFrame || store.sameSite(request.url)) {
                            request.accept()
                        } else {
                            // Other sites (e.g. an app's source code) open in the browser.
                            request.reject()
                            if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation)
                                Qt.openUrlExternally(request.url)
                        }
                    }

                    // "Add to Chat" links use target="_blank".
                    onNewWindowRequested: request => {
                        if (store.isApp(request.requestedUrl))
                            Backend.webxdc.addFromStore(String(request.requestedUrl))
                        else if (request.userInitiated)
                            Qt.openUrlExternally(request.requestedUrl)
                    }

                    onPermissionRequested: permission => permission.deny()
                    onContextMenuRequested: request => request.accepted = true
                    onJavaScriptConsoleMessage: (level, message, lineNumber, sourceID) => Backend.webxdc.consoleMessage("store", level, message, lineNumber, sourceID)
                }
            }
        }
    }

    Instantiator {
        model: Backend.webxdc.apps

        delegate: Window {
            id: appWindow

            required property string key
            required property string url
            required property string appName
            required property string chatName
            required property string icon
            required property string sourceCodeUrl

            readonly property var bridge: Backend.webxdc.bridge(key)
            readonly property string host: key
            property int importRequestId: 0

            width: 480
            height: 760
            minimumWidth: 280
            minimumHeight: 320
            // A dialog-type window, so tiling window managers (i3, sway, …) float it like
            // other app popups; the hints keep the usual title bar buttons elsewhere.
            flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
            visible: true
            color: Theme.window
            title: (chatName ? qsTr("%1 – %2").arg(appName).arg(chatName) : appName) + " – DeltaCat"

            Component.onCompleted: {
                const guard = WebEngine.script()
                guard.name = "deltacat-guard"
                guard.sourceCode = Backend.webxdc.guardScript
                guard.injectionPoint = WebEngineScript.DocumentCreation
                guard.worldId = WebEngineScript.MainWorld
                guard.runsOnSubFrames = true
                view.userScripts.insert(guard)
                channel.registerObject("dc", bridge)
                view.url = url
                raise()
                requestActivate()
            }

            onActiveChanged: Backend.webxdc.setActive(key, active)
            onClosing: Backend.webxdc.close(key)

            // A link clicked in the app. Web and mailto: links are only opened after asking:
            // scripts can "click" links too, and opening one sends data out of the sandbox.
            function openLink(u) {
                const info = Backend.webxdc.openLink(u)
                if (!info.external || linkDialog.opened)
                    return
                const shown = u.length > 300 ? u.slice(0, 300) + "…" : u
                if (info.mail)
                    linkDialog.ask(qsTr("Write an email?"), qsTr("%1 wants to open your email client to write to %2.").arg(appWindow.appName).arg(info.target || qsTr("someone")) + "\n\n" + shown, qsTr("Open email client"), () => Backend.webxdc.openExternal(u), false)
                else
                    linkDialog.ask(qsTr("Open link?"), qsTr("%1 wants to open a page on %2 in your browser. The website will see your IP address.").arg(appWindow.appName).arg(info.target) + "\n\n" + shown, qsTr("Open in browser"), () => Backend.webxdc.openExternal(u), false)
            }

            function sameApp(u) {
                const s = String(u)
                return s.startsWith("webxdc://" + host + "/") || s === "webxdc://" + host
            }

            Shortcut {
                sequences: [StandardKey.Close]
                onActivated: appWindow.close()
            }

            Shortcut {
                sequences: [StandardKey.Refresh]
                onActivated: view.reload()
            }

            Connections {
                target: Backend.webxdc
                function onRaiseRequested(k) {
                    if (k !== appWindow.key)
                        return
                    if (appWindow.visibility === Window.Minimized)
                        appWindow.showNormal()
                    appWindow.raise()
                    appWindow.requestActivate()
                }
                function onNavigateRequested(k, u) {
                    if (k === appWindow.key)
                        view.url = u
                }
                function onImportRequested(k, requestId, filters) {
                    if (k !== appWindow.key)
                        return
                    appWindow.importRequestId = requestId
                    const types = (filters.extensions || []).map(e => e.startsWith(".") ? e : "." + e).concat(filters.mimeTypes || [])
                    importDialog.nameFilters = appWindow.fileFilters(types)
                    importDialog.multiple = !!filters.multiple
                    importDialog.open()
                }
            }

            // ["Files (*.png …)", "All files (*)"] for HTML accept / webxdc filter entries.
            function fileFilters(types) {
                const globs = importDialog.patterns(types)
                return globs.length ? [qsTr("Files (%1)").arg(globs.join(" ")), qsTr("All files (*)")] : []
            }

            WebChannel {
                id: channel
            }

            NFileDialog {
                id: importDialog
                title: qsTr("Import files into %1").arg(appWindow.appName)
                onAccepted: urls => Backend.webxdc.filesChosen(appWindow.key, appWindow.importRequestId, urls)
                onRejected: Backend.webxdc.filesChosen(appWindow.key, appWindow.importRequestId, [])
            }

            // <input type="file"> in the app (instead of QtWebEngine's built-in Quick dialog).
            property var fileRequest: null

            NFileDialog {
                id: inputDialog
                title: appWindow.appName
                onAccepted: urls => {
                    const r = appWindow.fileRequest
                    appWindow.fileRequest = null
                    if (r)
                        r.dialogAccept(urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))))
                }
                onRejected: {
                    const r = appWindow.fileRequest
                    appWindow.fileRequest = null
                    if (r)
                        r.dialogReject()
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Slim title bar with the app menu
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    color: Theme.window

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.paddingMedium
                        anchors.rightMargin: Theme.paddingSmall
                        spacing: Theme.paddingMedium

                        Image {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            visible: appWindow.icon !== ""
                            source: appWindow.icon
                            sourceSize: Qt.size(44, 44)
                            fillMode: Image.PreserveAspectCrop
                        }

                        Text {
                            Layout.fillWidth: true
                            text: appWindow.appName
                            color: Theme.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        IconButton {
                            id: menuButton
                            iconName: "more"
                            iconSize: 18
                            tip: qsTr("App menu")
                            onClicked: appMenu.popup(menuButton, menuButton.width - appMenu.width, menuButton.height)
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Theme.separator
                    }
                }

                WebEngineView {
                    id: view
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    profile: Backend.webxdc.profile
                    webChannel: channel
                    // Shown until the page paints; matches the color scheme the apps were given.
                    backgroundColor: Backend.webxdc.darkPages ? "#202228" : "white"

                    settings.javascriptCanOpenWindows: false
                    settings.javascriptCanAccessClipboard: false
                    settings.allowWindowActivationFromJavaScript: false
                    settings.localContentCanAccessRemoteUrls: false
                    settings.localContentCanAccessFileUrls: false
                    settings.pluginsEnabled: false
                    settings.dnsPrefetchEnabled: false
                    settings.webRTCPublicInterfacesOnly: true
                    settings.screenCaptureEnabled: false
                    settings.navigateOnDropEnabled: false
                    settings.fullScreenSupportEnabled: true
                    settings.focusOnNavigationEnabled: true

                    // Only the app's own pages; clicked links go to appWindow.openLink().
                    onNavigationRequested: request => {
                        const u = String(request.url)
                        if (appWindow.sameApp(u) || (!request.isMainFrame && (u.startsWith("data:") || u.startsWith("blob:") || u === "about:blank" || u === "about:srcdoc"))) {
                            request.accept()
                            return
                        }
                        request.reject()
                        if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation)
                            appWindow.openLink(u)
                    }

                    onNewWindowRequested: request => {
                        if (request.userInitiated)
                            appWindow.openLink(String(request.requestedUrl))
                    }

                    onPermissionRequested: permission => permission.deny()

                    onFileDialogRequested: request => {
                        request.accepted = true
                        if (appWindow.fileRequest)
                            appWindow.fileRequest.dialogReject()
                        appWindow.fileRequest = request
                        inputDialog.multiple = request.mode === FileDialogRequest.FileModeOpenMultiple
                        inputDialog.selectFolder = request.mode === FileDialogRequest.FileModeUploadFolder
                        inputDialog.saveMode = request.mode === FileDialogRequest.FileModeSave
                        inputDialog.currentName = request.defaultFileName
                        inputDialog.nameFilters = appWindow.fileFilters(request.acceptedMimeTypes)
                        inputDialog.open()
                    }

                    onFullScreenRequested: request => {
                        request.accept()
                        appWindow.visibility = request.toggleOn ? Window.FullScreen : Window.Windowed
                    }

                    // No browser context menu ("Open in new tab", "View source", …).
                    onContextMenuRequested: request => request.accepted = true

                    // App console output goes to the debug log instead of the terminal.
                    onJavaScriptConsoleMessage: (level, message, lineNumber, sourceID) => Backend.webxdc.consoleMessage(appWindow.key, level, message, lineNumber, sourceID)

                    onRenderProcessTerminated: (terminationStatus, exitCode) => {
                        if (terminationStatus !== WebEngineView.NormalTerminationStatus)
                            Backend.showNotice(qsTr("%1 crashed").arg(appWindow.appName))
                    }
                }
            }

            ConfirmDialog {
                id: linkDialog
                objectName: "linkDialog"
            }

            NMenu {
                id: appMenu

                NMenuItem {
                    text: qsTr("Reload")
                    onTriggered: view.reload()
                }
                NMenuItem {
                    text: qsTr("Show in chat")
                    onTriggered: Backend.webxdc.showInChat(appWindow.key)
                }
                NMenuItem {
                    text: qsTr("Share app…")
                    onTriggered: Backend.webxdc.shareApp(appWindow.key)
                }
                NMenuItem {
                    text: qsTr("Source code")
                    visible: appWindow.sourceCodeUrl !== ""
                    onTriggered: Qt.openUrlExternally(appWindow.sourceCodeUrl)
                }
                MenuSeparator {}
                NMenuItem {
                    text: qsTr("Close")
                    onTriggered: appWindow.close()
                }
            }
        }
    }
}
