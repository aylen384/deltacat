import QtQuick
import QtMultimedia

// The timeline's one audio player for audio files and voice messages. Loaded by URL on
// first use, so QtMultimedia is only initialized then. Lives outside the delegates, so
// playback goes on while the message is scrolled out of view.
Item {
    id: root

    property int msgId: 0
    property real pendingSeek: -1
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property real position: player.position
    readonly property real duration: player.duration
    readonly property bool failed: player.error !== MediaPlayer.NoError
    readonly property string errorString: player.errorString

    function toggle(id, url) {
        if (id !== msgId) {
            load(id, url)
            player.play()
        } else if (playing) {
            player.pause()
        } else {
            player.play()
        }
    }

    function seek(id, url, ms) {
        if (id !== msgId) {
            // Positions only apply once the file is loaded.
            load(id, url)
            pendingSeek = ms
        } else {
            player.setPosition(ms)
        }
        if (!playing)
            player.play()
    }

    function stop() {
        player.stop()
        player.source = ""
        msgId = 0
    }

    function load(id, url) {
        player.stop()
        pendingSeek = -1
        msgId = id
        player.source = url
    }

    MediaPlayer {
        id: player
        audioOutput: AudioOutput {}
        onMediaStatusChanged: {
            if ((mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) && root.pendingSeek >= 0) {
                player.setPosition(root.pendingSeek)
                root.pendingSeek = -1
            } else if (mediaStatus === MediaPlayer.EndOfMedia) {
                // Back to the start, ready to play again.
                player.stop()
            }
        }
    }
}
