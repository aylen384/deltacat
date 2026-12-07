import QtQuick
import QtQuick.Controls
import QtMultimedia

// Video playback inside ImageViewer. Loaded by URL only for videos, so QtMultimedia is
// only initialized when one is shown. Click the video to play/pause; controls below.
Item {
    id: root

    property url source

    // A click next to the video (like next to an image: close the viewer).
    signal backgroundClicked

    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property bool failed: player.error !== MediaPlayer.NoError

    function togglePlay() {
        if (playing)
            player.pause()
        else
            player.play()
    }

    function seekBy(ms) {
        player.setPosition(Math.max(0, Math.min(player.duration, player.position + ms)))
    }

    function toggleMute() {
        audio.muted = !audio.muted
    }

    function time(ms) {
        const s = Math.floor(Math.max(0, ms) / 1000)
        const m = Math.floor(s / 60)
        const two = n => (n < 10 ? "0" : "") + n
        return m >= 60 ? Math.floor(m / 60) + ":" + two(m % 60) + ":" + two(s % 60) : m + ":" + two(s % 60)
    }

    MediaPlayer {
        id: player
        source: root.source
        videoOutput: video
        audioOutput: AudioOutput {
            id: audio
        }
        onSourceChanged: play()
        Component.onCompleted: play()
    }

    VideoOutput {
        id: video
        anchors.fill: parent
        anchors.margins: 48
        anchors.bottomMargin: controls.height + 32
        fillMode: VideoOutput.PreserveAspectFit
        endOfStreamPolicy: VideoOutput.KeepLastFrame
    }

    MouseArea {
        anchors.fill: parent
        onClicked: m => {
            const r = video.contentRect
            const p = mapToItem(video, m.x, m.y)
            // Audio-only files have no picture; then the whole area toggles.
            const inside = r.width <= 0 || (p.x >= r.x && p.y >= r.y && p.x <= r.x + r.width && p.y <= r.y + r.height)
            if (inside && !root.failed)
                root.togglePlay()
            else
                root.backgroundClicked()
        }
    }

    // Big play symbol while paused (and at the end).
    Rectangle {
        anchors.centerIn: video
        width: 72
        height: 72
        radius: 36
        visible: !root.playing && !root.failed && player.duration > 0
        color: Qt.rgba(0, 0, 0, 0.5)

        Icon {
            anchors.centerIn: parent
            width: 44
            height: 44
            color: "white"
            iconName: "play"
        }
    }

    Text {
        anchors.centerIn: video
        width: Math.min(parent.width - 32, 420)
        visible: root.failed
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: "white"
        text: qsTr("This video can't be played here (%1). Try the external player.").arg(player.errorString || qsTr("unknown format"))
    }

    Rectangle {
        id: controls

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 16
        width: Math.min(parent.width - 32, 720)
        height: 44
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.6)
        visible: !root.failed

        Row {
            id: left
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: root.playing ? "pause" : "play"
                iconSize: 24
                iconColor: "white"
                tip: root.playing ? qsTr("Pause (Space)") : qsTr("Play (Space)")
                onClicked: root.togglePlay()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.time(player.position) + " / " + root.time(player.duration)
                color: "white"
                font.pointSize: Theme.fs(12)
                font.features: { "tnum": 1 }
            }
        }

        SeekBar {
            id: seekBar
            anchors.left: left.right
            anchors.right: mute.left
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            trackColor: Qt.rgba(1, 1, 1, 0.35)
            from: 0
            to: Math.max(1, player.duration)
            value: player.position
            enabled: player.seekable
            onMoved: player.setPosition(value)
        }

        IconButton {
            id: mute
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            visible: player.hasAudio
            iconName: audio.muted ? "muted" : "volume"
            iconSize: 22
            iconColor: "white"
            tip: audio.muted ? qsTr("Unmute (M)") : qsTr("Mute (M)")
            onClicked: root.toggleMute()
        }
    }
}
