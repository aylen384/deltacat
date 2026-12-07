"""Video thumbnails for the chat and the media dialog (core doesn't make any).

One frame (about a second in) of each video, decoded with QtMultimedia one video at a
time in the background, saved as PNG in the cache. Thumbnails are found again by the
video file (core's blob files are named after their content, so they don't change).
"""

import hashlib
import logging
import os

from PySide6.QtCore import QObject, QTimer, QUrl, Qt, Signal
from PySide6.QtGui import QImageReader

CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "deltacat", "video-thumbs")
# Longest side of the saved thumbnail (messages show videos at up to 400x320).
MAX_SIZE = 640
# Where to take the frame: the first one is often black.
FRAME_AT_MS = 1000
TIMEOUT_MS = 5000


def _target(video):
    try:
        size = os.path.getsize(video)
    except OSError:
        return ""
    key = hashlib.sha1(f"{video}|{size}".encode()).hexdigest()
    return os.path.join(CACHE_DIR, key + ".png")


class VideoThumbnails(QObject):
    # Video file path, thumbnail file path.
    ready = Signal(str, str)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._queue = []
        self._failed = set()
        self._current = None
        self._player = None
        self._timeout = QTimer(self, singleShot=True, interval=TIMEOUT_MS)
        self._timeout.timeout.connect(lambda: self._finish(None))

    def get(self, video):
        """Thumbnail file of `video` with its size, as (path, width, height); ("", 0, 0)
        while it is still being made (then `ready` is emitted) or if that failed."""
        target = _target(video) if video else ""
        if not target:
            return "", 0, 0
        if os.path.exists(target):
            size = QImageReader(target).size()
            return target, size.width(), size.height()
        if video not in self._failed and video != self._current and video not in self._queue:
            self._queue.append(video)
            QTimer.singleShot(0, self._next)
        return "", 0, 0

    def _next(self):
        if self._current is not None or not self._queue:
            return
        self._current = self._queue.pop(0)
        if self._player is None:
            from PySide6.QtMultimedia import QMediaPlayer, QVideoSink

            # No audio output: the video plays silently while the frame is taken.
            self._player = QMediaPlayer(self)
            self._sink = QVideoSink(self)
            self._player.setVideoSink(self._sink)
            self._sink.videoFrameChanged.connect(self._on_frame)
            self._player.mediaStatusChanged.connect(self._on_status)
            self._player.errorOccurred.connect(lambda *_: self._finish(None))
            self._loaded = QMediaPlayer.MediaStatus.LoadedMedia
        self._seeked = False
        self._timeout.start()
        self._player.setSource(QUrl.fromLocalFile(self._current))

    def _on_status(self, status):
        if status == self._loaded and not self._seeked:
            if not self._player.hasVideo():
                self._finish(None)
                return
            self._seeked = True
            duration = self._player.duration()
            self._at_ms = min(FRAME_AT_MS, duration // 4) if duration > 0 else 0
            self._player.setPosition(self._at_ms)
            self._player.play()

    def _on_frame(self, frame):
        if self._current is None or not self._seeked or not frame.isValid():
            return
        # A frame from before the seek (start time in microseconds, -1 if unknown).
        if 0 <= frame.startTime() < (self._at_ms - 200) * 1000:
            return
        image = frame.toImage()
        if image.isNull():
            return
        if max(image.width(), image.height()) > MAX_SIZE:
            image = image.scaled(MAX_SIZE, MAX_SIZE, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.SmoothTransformation)
        self._finish(image)

    def _finish(self, image):
        video, self._current = self._current, None
        self._timeout.stop()
        if self._player is not None:
            self._player.stop()
            self._player.setSource(QUrl())
        if video is not None:
            target = _target(video)
            if image is not None and target:
                os.makedirs(CACHE_DIR, exist_ok=True)
                if image.save(target, "PNG"):
                    self.ready.emit(video, target)
                else:
                    logging.warning("could not save the video thumbnail %s", target)
                    self._failed.add(video)
            else:
                # No picture (audio only, unknown format): the file card stays.
                self._failed.add(video)
        QTimer.singleShot(0, self._next)
