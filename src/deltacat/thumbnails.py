"""Video thumbnails for the chat and the media dialog (core doesn't make any).

One frame (about a second in) of each video, decoded with QtMultimedia in the background
and saved as PNG in the cache, keyed by the video file (core's blob files are named
after their content, so they don't change).
"""

import hashlib
import logging
import os

from PySide6.QtCore import QUrl, Qt, Signal
from PySide6.QtGui import QImageReader

from .durations import MediaQueue
from .util import CACHE_ROOT

CACHE_DIR = os.path.join(CACHE_ROOT, "video-thumbs")
# Longest side of the saved thumbnail (messages show videos at up to 400x320).
MAX_SIZE = 640
# Where to take the frame: the first one is often black.
FRAME_AT_MS = 1000


def _target(video):
    try:
        size = os.path.getsize(video)
    except OSError:
        return ""
    return os.path.join(CACHE_DIR, hashlib.sha1(f"{video}|{size}".encode()).hexdigest() + ".png")


class VideoThumbnails(MediaQueue):
    # Video file path, thumbnail file path.
    ready = Signal(str, str)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._failed = set()
        self._seeked = False

    def get(self, video):
        """(path, width, height) of the thumbnail of `video`; ("", 0, 0) while it is being
        made (then `ready` is emitted) or if that failed."""
        target = _target(video) if video else ""
        if not target:
            return "", 0, 0
        if os.path.exists(target):
            size = QImageReader(target).size()
            return target, size.width(), size.height()
        if video not in self._failed:
            self._enqueue(video)
        return "", 0, 0

    def _setup(self, player):
        from PySide6.QtMultimedia import QVideoSink

        # The video plays silently while the frame is taken.
        self._sink = QVideoSink(self)
        player.setVideoSink(self._sink)
        self._sink.videoFrameChanged.connect(self._on_frame)

    def _on_status(self, status):
        if self._current is None or status != self._loaded or self._seeked:
            return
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
        video = self._take()
        self._seeked = False
        if self._player is not None:
            self._player.stop()
            self._player.setSource(QUrl())
        if video is None:
            return
        target = _target(video)
        if image is not None and target:
            os.makedirs(CACHE_DIR, exist_ok=True)
            if image.save(target, "PNG"):
                self.ready.emit(video, target)
                return
            logging.warning("could not save the video thumbnail %s", target)
        # No picture (audio only, unknown format): the file card stays.
        self._failed.add(video)
