import QtQuick
import QtWebEngine
import DeltaCat

// Separate window for a voice/video call. The WebRTC part runs in call/call.html;
// Backend.calls relays signalling between that page and Delta Chat core.
// Loaded by Main.qml only while a call is active (and only if QtWebEngine exists).
Window {
    id: callWindow

    readonly property var calls: Backend.calls
    readonly property var info: calls.call

    width: 760
    height: 560
    minimumWidth: 360
    minimumHeight: 300
    visible: true
    color: "#202228"
    title: (info.video ? qsTr("Video call with %1") : qsTr("Call with %1")).arg(info.name || "") + " – DeltaCat"

    Component.onCompleted: {
        raise()
        requestActivate()
    }

    // Closing the window hangs up.
    onClosing: calls.close()

    WebEngineView {
        id: view
        anchors.fill: parent
        url: callWindow.calls.pageUrl
        backgroundColor: "#202228"

        settings.playbackRequiresUserGesture: false
        settings.screenCaptureEnabled: false

        onLoadingChanged: request => {
            if (request.status === WebEngineView.LoadSucceededStatus)
                callWindow.calls.pageLoaded()
        }

        onJavaScriptConsoleMessage: (level, message, lineNumber, sourceID) => callWindow.calls.pageMessage(message)

        // Microphone and camera for the call page only.
        onPermissionRequested: permission => {
            const media = permission.permissionType === WebEnginePermission.PermissionType.MediaAudioCapture
                || permission.permissionType === WebEnginePermission.PermissionType.MediaVideoCapture
                || permission.permissionType === WebEnginePermission.PermissionType.MediaAudioVideoCapture
            if (media && callWindow.calls.mediaAllowed)
                permission.grant()
            else
                permission.deny()
        }

        onRenderProcessTerminated: (terminationStatus, exitCode) => callWindow.calls.close()
    }

    Connections {
        target: callWindow.calls
        function onRunScript(script) {
            view.runJavaScript(script)
        }
    }
}
