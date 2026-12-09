"""Lengths of audio files for the chat, when core doesn't know them.

Core only has a length if the sender's app sent one. Otherwise the file is opened with
QtMultimedia in the background and its length remembered by file (core's blob files are
named after their content, so they don't change).
"""

import logging

from PySide6.QtCore import QObject, QTimer, QUrl, Signal

TIMEOUT_MS = 5000


class MediaQueue(QObject):
    """Opens queued files with a QMediaPlayer one at a time. Subclasses implement
    `_on_status()` and `_finish(result)` (None: failed), which calls `_take()`."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self._queue = []
        self._current = None
        self._player = None
        self._timeout = QTimer(self, singleShot=True, interval=TIMEOUT_MS)
        self._timeout.timeout.connect(lambda: self._finish(None))

    def _enqueue(self, path):
        if path != self._current and path not in self._queue:
            self._queue.append(path)
            QTimer.singleShot(0, self._next)

    def _setup(self, player):
        pass

    def _idle(self):
        pass

    def _next(self):
        if self._current is not None:
            return
        if not self._queue:
            self._idle()
            return
        self._current = self._queue.pop(0)
        if self._player is None:
            from PySide6.QtMultimedia import QMediaPlayer

            # No audio output: nothing is heard.
            self._player = QMediaPlayer(self)
            self._player.mediaStatusChanged.connect(self._on_status)
            self._player.errorOccurred.connect(lambda *_: self._finish(None))
            self._loaded = QMediaPlayer.MediaStatus.LoadedMedia
            self._setup(self._player)
        self._timeout.start()
        self._player.setSource(QUrl.fromLocalFile(self._current))

    def _take(self):
        """The finished file (or None); schedules the next one."""
        path, self._current = self._current, None
        self._timeout.stop()
        QTimer.singleShot(0, self._next)
        return path


class AudioDurations(MediaQueue):
    # Audio file path, length in milliseconds.
    ready = Signal(str, int)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._known = {}

    def get(self, path):
        """Length of `path` in ms; 0 while unknown (then `ready` is emitted) or on failure."""
        if not path:
            return 0
        if path in self._known:
            return self._known[path]
        self._enqueue(path)
        return 0

    def known(self, path):
        """Length of `path` in ms if already known, else 0 (without looking it up)."""
        return self._known.get(path, 0)

    def _setup(self, player):
        player.durationChanged.connect(self._on_duration)

    def _idle(self):
        # Not done in _finish(): changing the source from within the player's own signal
        # handlers crashes QtMultimedia's FFmpeg backend.
        if self._player is not None:
            self._player.setSource(QUrl())

    def _on_duration(self, duration):
        if self._current is not None and duration > 0:
            self._finish(duration)

    def _on_status(self, status):
        if self._current is not None and status == self._loaded:
            self._finish(self._player.duration())

    def _finish(self, duration):
        path = self._take()
        if path is None:
            return
        self._known[path] = duration = max(0, duration or 0)
        if duration:
            self.ready.emit(path, duration)
        else:
            logging.debug("no length for the audio file %s", path)
