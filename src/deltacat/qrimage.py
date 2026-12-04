"""QR code images for display: crisp, pixel-aligned rendering of the core's QR SVGs."""

import base64
import re
from urllib.parse import unquote

from PySide6.QtCore import QByteArray, QRectF, Qt
from PySide6.QtGui import QImage, QPainter
from PySide6.QtQuick import QQuickImageProvider
from PySide6.QtSvg import QSvgRenderer

# create_qr_svg(): a white <rect>, then the modules as one path of unit squares in a
# translated group with transform="scale(…)", then the logo.
_QR_MODULES = re.compile(
    r'<g\s+transform="translate\([^)]*\)"\s*>\s*<path[^>]*?d="([^"]*)"[^>]*?transform="scale\(([\d.]+)\)"\s*/>\s*</g>'
)
_QR_BACKGROUND = re.compile(r"<rect\s[^>]*/>")


def qr_image_url(svg):
    """Image source for a create_qr_svg() result, rendered by QrProvider."""
    return "image://qr/" + base64.urlsafe_b64encode(svg.encode()).decode().rstrip("=")


class QrProvider(QQuickImageProvider):
    """image://qr/<urlsafe base64 SVG> - the code with its modules on whole pixels.

    Rasterizing the SVG directly puts module edges between pixels, so the code looks blurry
    or uneven. Here the modules are drawn as equal pixel-aligned squares and the rest of the
    SVG (the logo) is rendered on top. The image size is a multiple of the module count near
    the requested size, so show it at its implicit size instead of scaling it.
    """

    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)

    def requestImage(self, id_, size, requested):
        s = requested.width() if requested.width() > 0 else 512
        try:
            data = unquote(id_)
            svg = base64.urlsafe_b64decode(data + "=" * (-len(data) % 4)).decode()
        except Exception:
            svg = ""
        m = _QR_MODULES.search(svg)
        modules = [(int(x), int(y)) for x, y in re.findall(r"M(\d+),(\d+)h1v1h-1z", m.group(1))] if m else []
        target = QRectF(0, 0, s, s)
        if modules:
            n = max(max(x, y) for x, y in modules) + 1
            box = re.search(r'viewBox="[\d.]+ [\d.]+ ([\d.]+)', svg)
            view = float(box.group(1)) if box else 512.0
            # Whole-pixel modules closest to the requested size, with a 2-module margin (the
            # dialogs' white frame adds to the quiet zone). The image is resized to fit, so
            # it can come out somewhat smaller or larger than requested.
            k = max(1, round(s / (n + 4)))
            s = (n + 4) * k
            # The rest (the logo) keeps its size relative to the code.
            side = view * k / float(m.group(2))
            target = QRectF((s - side) / 2, (s - side) / 2, side, side)
        if size is not None:
            try:
                size.setWidth(s)
                size.setHeight(s)
            except AttributeError:
                pass
        img = QImage(s, s, QImage.Format.Format_RGB32)
        img.fill(Qt.GlobalColor.white)
        painter = QPainter(img)
        if modules:
            for x, y in modules:
                painter.fillRect((x + 2) * k, (y + 2) * k, k, k, Qt.GlobalColor.black)
            svg = _QR_BACKGROUND.sub("", _QR_MODULES.sub("", svg, count=1), count=1)
        if svg:
            painter.setRenderHint(QPainter.RenderHint.Antialiasing)
            QSvgRenderer(QByteArray(svg.encode())).render(painter, target)
        painter.end()
        return img
