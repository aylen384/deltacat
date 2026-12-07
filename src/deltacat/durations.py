"""Lengths of audio files for the chat, when core doesn't know them.

Core only has a length if the sender's app sent one. Otherwise the file is opened with
QtMultimedia, one at a time in the background, and its length remembered (by file:
core's blob files are named after their content, so they don't change).
"""

import logging

from PySide6.QtCore import QObject, QTimer, QUrl, Signal

TIMEOUT_MS = 5000


class AudioDurations(QObject):
    # Audio file path, length in milliseconds.
    ready = Signal(str, int)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._known = {}
        self._queue = []
        self._current = None
        self._player = None
        self._timeout = QTimer(self, singleShot=True, interval=TIMEOUT_MS)
        self._timeout.timeout.connect(lambda: self._finish(0))

    def get(self, path):
        """Length of `path` in milliseconds; 0 while it is being found out (then `ready`
        is emitted) or if that failed."""
        if not path:
            return 0
        if path in self._known:
            return self._known[path]
        if path != self._current and path not in self._queue:
            self._queue.append(path)
            QTimer.singleShot(0, self._next)
        return 0

    def _next(self):
        if self._current is not None:
            return
        if not self._queue:
            if self._player is not None:
                self._player.setSource(QUrl())
            return
        self._current = self._queue.pop(0)
        if self._player is None:
            from PySide6.QtMultimedia import QMediaPlayer

            # No audio output: the file is only opened, never played.
            self._player = QMediaPlayer(self)
            self._player.mediaStatusChanged.connect(self._on_status)
            self._player.durationChanged.connect(self._on_duration)
            self._player.errorOccurred.connect(lambda *_: self._finish(0))
            self._loaded = QMediaPlayer.MediaStatus.LoadedMedia
        self._timeout.start()
        self._player.setSource(QUrl.fromLocalFile(self._current))

    def _on_duration(self, duration):
        if self._current is not None and duration > 0:
            self._finish(duration)

    def _on_status(self, status):
        if self._current is not None and status == self._loaded:
            self._finish(self._player.duration())

    def _finish(self, duration):
        path, self._current = self._current, None
        self._timeout.stop()
        # The player is only touched again later: changing its source from within its
        # own signal handlers crashes QtMultimedia's FFmpeg backend.
        if path is not None:
            self._known[path] = max(0, duration)
            if duration > 0:
                self.ready.emit(path, duration)
            else:
                logging.debug("no length for the audio file %s", path)
        QTimer.singleShot(0, self._next)
