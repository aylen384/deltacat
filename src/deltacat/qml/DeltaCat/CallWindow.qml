import QtQuick
import QtWebEngine
import DeltaCat

// Voice/video call window, loaded by Main.qml while a call is active. The WebRTC part
// runs in call/call.html; Backend.calls relays signalling between it and Delta Chat core.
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

    // Hangs up.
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
            const media = [WebEnginePermission.PermissionType.MediaAudioCapture, WebEnginePermission.PermissionType.MediaVideoCapture, WebEnginePermission.PermissionType.MediaAudioVideoCapture]
            if (media.includes(permission.permissionType) && callWindow.calls.mediaAllowed)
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
