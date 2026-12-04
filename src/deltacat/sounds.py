"""Message and call sounds from the freedesktop sound theme (usually /usr/share/sounds).

QtMultimedia is only loaded when the first sound plays. Missing sound files are skipped.
"""

import logging
import os
import time

from PySide6.QtCore import QTimer, QUrl

MESSAGE = "message-new-instant"
INCOMING_CALL = "phone-incoming-call"
OUTGOING_CALL = "phone-outgoing-calling"

RING_TIMEOUT_MS = 60_000
# Silence between repeats, like the usual telephone cadence (~1 s tone, ~4 s pause).
RING_PAUSE_MS = 4000
# The theme's call sounds are loud next to the message sound.
VOLUME = {INCOMING_CALL: 0.3, OUTGOING_CALL: 0.3}
# Several messages within this time make one sound.
MESSAGE_GAP_S = 1.0

_players = {}
_ringing = None
_ring_timer = None
_pause_timer = None
_last_message = 0.0


def _file(name):
    dirs = [os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))]
    dirs += os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    for d in dirs:
        for ext in (".oga", ".ogg", ".wav"):
            path = os.path.join(d, "sounds", "freedesktop", "stereo", name + ext)
            if os.path.exists(path):
                return path
    return ""


def _player(name):
    if name in _players:
        return _players[name]
    player = None
    path = _file(name)
    if path:
        try:
            from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer

            player = QMediaPlayer()
            output = QAudioOutput(player)
            output.setVolume(VOLUME.get(name, 1.0))
            player.setAudioOutput(output)
            player.setSource(QUrl.fromLocalFile(path))
        except Exception:
            logging.exception("could not load sound %s", path)
            player = None
    _players[name] = player
    return player


def play_message():
    """Plays the new-message sound (not during a call, at most once per MESSAGE_GAP_S)."""
    global _last_message
    now = time.monotonic()
    if _ringing or now - _last_message < MESSAGE_GAP_S:
        return
    player = _player(MESSAGE)
    if player is None:
        return
    _last_message = now
    player.stop()
    player.setLoops(1)
    player.play()


def _ended(name, status):
    from PySide6.QtMultimedia import QMediaPlayer

    if status == QMediaPlayer.MediaStatus.EndOfMedia and _ringing == name:
        _pause_timer.start(RING_PAUSE_MS)


def _replay():
    if _ringing and _players.get(_ringing):
        _players[_ringing].play()


def start_ring(name):
    """Repeats a call sound until stop_ring() is called or RING_TIMEOUT_MS has passed."""
    global _ringing, _ring_timer, _pause_timer
    if _ringing == name:
        return
    stop_ring()
    player = _player(name)
    if player is None:
        return
    if _ring_timer is None:
        _ring_timer = QTimer(singleShot=True, interval=RING_TIMEOUT_MS)
        _ring_timer.timeout.connect(stop_ring)
        _pause_timer = QTimer(singleShot=True)
        _pause_timer.timeout.connect(_replay)
    if not player.property("pauseConnected"):
        player.mediaStatusChanged.connect(lambda status: _ended(name, status))
        player.setProperty("pauseConnected", True)
    _ringing = name
    player.play()
    _ring_timer.start()


def stop_ring():
    global _ringing
    if _ring_timer is not None:
        _ring_timer.stop()
        _pause_timer.stop()
    if _ringing and _players.get(_ringing):
        _players[_ringing].stop()
    _ringing = None
