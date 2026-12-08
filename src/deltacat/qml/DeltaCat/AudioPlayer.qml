import QtQuick
import QtMultimedia

// The timeline's audio player. Loaded on first use, so QtMultimedia is only initialized
// then; outside the delegates, so playback goes on while scrolled out of view.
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
        if (id === msgId && playing)
            return player.pause()
        if (id !== msgId)
            load(id, url)
        player.play()
    }

    function seek(id, url, ms) {
        if (id === msgId) {
            player.setPosition(ms)
        } else {
            // Applied once the file is loaded.
            load(id, url)
            pendingSeek = ms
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
                player.stop() // Back to the start.
            }
        }
    }
}
