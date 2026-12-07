"""QR code decoding for the QR dialog: camera frames (QVideoSink) and image files.

Decoding uses the optional `zxingcpp` module (pip package "zxing-cpp"). Without it,
`available` is False and the QR dialog only offers showing your code and entering links.
"""

import os
import threading
import time

from PySide6.QtCore import Property, QObject, Signal, Slot
from PySide6.QtGui import QImage
from PySide6.QtMultimedia import QVideoFrame

from .util import local_path

try:
    import numpy
    import zxingcpp
except ImportError:
    zxingcpp = None

SCAN_INTERVAL = 0.25  # seconds between decoded camera frames


def decode_qimage(image):
    """Text of the first QR code in a QImage, or ""."""
    if zxingcpp is None or image.isNull():
        return ""
    gray = image.convertToFormat(QImage.Format.Format_Grayscale8)
    w, h, stride = gray.width(), gray.height(), gray.bytesPerLine()
    buf = numpy.frombuffer(gray.constBits(), dtype=numpy.uint8, count=stride * h)
    pixels = buf.reshape(h, stride)[:, :w].copy()
    try:
        results = zxingcpp.read_barcodes(pixels, formats=zxingcpp.BarcodeFormat.QRCode)
    except TypeError:  # older zxing-cpp without the formats keyword
        results = zxingcpp.read_barcodes(pixels)
    for r in results:
        if r.text:
            return r.text
    return ""


class QrScanner(QObject):
    """Feeds camera frames from `videoSink` to the decoder; emits `found(text)` once."""

    found = Signal(str)
    videoSinkChanged = Signal()
    activeChanged = Signal()
    # Emitted by the decoding thread; delivered (queued) in the scanner's thread.
    _decoded = Signal(str)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._sink = None
        self._active = False
        self._busy = False
        self._last = 0.0
        self._decoded.connect(self._on_decoded)

    available = Property(bool, lambda s: zxingcpp is not None, constant=True)
    # Lets tests and people without a camera keep it off: DELTACAT_NO_CAMERA=1
    cameraAllowed = Property(bool, lambda s: not os.environ.get("DELTACAT_NO_CAMERA"), constant=True)

    def _get_sink(self):
        return self._sink

    def _set_sink(self, sink):
        if sink is self._sink:
            return
        if self._sink is not None:
            try:
                self._sink.videoFrameChanged.disconnect(self._on_frame)
            except (RuntimeError, TypeError):
                pass
        self._sink = sink
        if sink is not None:
            sink.videoFrameChanged.connect(self._on_frame)
        self.videoSinkChanged.emit()

    # Declared as QObject: PySide can't use QVideoSink* as a property type. QML passes
    # VideoOutput.videoSink, which is a QVideoSink.
    videoSink = Property(QObject, _get_sink, _set_sink, notify=videoSinkChanged)

    def _set_active(self, value):
        if value != self._active:
            self._active = value
            self.activeChanged.emit()

    active = Property(bool, lambda s: s._active, _set_active, notify=activeChanged)

    def _on_frame(self, frame: QVideoFrame):
        if not self._active or zxingcpp is None or self._busy:
            return
        now = time.monotonic()
        if now - self._last < SCAN_INTERVAL:
            return
        self._last = now
        image = frame.toImage()
        if image.isNull():
            return
        # Downscale large frames; QR codes stay readable and decoding gets much faster.
        if image.width() > 960:
            image = image.scaledToWidth(960)
        self._busy = True

        def work():
            try:
                text = decode_qimage(image)
            finally:
                self._busy = False
            if text:
                self._decoded.emit(text)

        threading.Thread(target=work, daemon=True).start()

    def _on_decoded(self, text):
        if self._active:
            self._set_active(False)
            self.found.emit(text)

    @Slot(str, result=str)
    def decodeFile(self, url):
        """Decode a QR code from an image file (file URL or path); "" if none found."""
        path = local_path(url)
        return decode_qimage(QImage(path))
