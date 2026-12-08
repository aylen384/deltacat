"""Round avatars, drawn the same way for the chat list and desktop notifications."""

import base64
import binascii
import hashlib
import logging
import os
import re

from PySide6.QtCore import QRectF, Qt
from PySide6.QtGui import QColor, QFont, QImage, QPainterPath

from .util import CACHE_ROOT, antialiased_painter, transparent_image, write_file

CACHE_DIR = os.path.join(CACHE_ROOT, "avatars")


def circle_image(path, size):
    """The image at `path` cropped to a circle, or a null QImage if it can't be loaded."""
    src = QImage(path) if path else QImage()
    if src.isNull():
        return QImage()
    out = transparent_image(size, size)
    scaled = src.scaled(
        size, size, Qt.AspectRatioMode.KeepAspectRatioByExpanding, Qt.TransformationMode.SmoothTransformation
    )
    painter = antialiased_painter(out)
    clip = QPainterPath()
    clip.addEllipse(QRectF(0, 0, size, size))
    painter.setClipPath(clip)
    painter.drawImage((size - scaled.width()) // 2, (size - scaled.height()) // 2, scaled)
    painter.end()
    return out


def initial(name):
    """First letter as shown in Avatar.qml (leading ~ # @ and spaces skipped)."""
    name = re.sub(r"^[~#@\s]+", "", name or "")
    return name[0].upper() if name else "?"


def letter_image(name, color, size):
    """Colored circle with the name's initial, like Avatar.qml without a picture."""
    out = transparent_image(size, size)
    rect = QRectF(0, 0, size, size)
    painter = antialiased_painter(out)
    painter.setPen(Qt.PenStyle.NoPen)
    painter.setBrush(QColor(color or "#38a3d8"))
    painter.drawEllipse(rect)
    font = QFont()
    font.setPixelSize(int(size * 0.45))
    font.setWeight(QFont.Weight.DemiBold)
    painter.setFont(font)
    painter.setPen(QColor("white"))
    painter.drawText(rect, Qt.AlignmentFlag.AlignCenter, initial(name))
    painter.end()
    return out


def avatar_file(path, name, color, size=128):
    """Cached PNG with the round avatar (picture or initial), for notifications."""
    key = hashlib.sha1(f"{path}|{name and initial(name)}|{color}|{size}".encode()).hexdigest()
    target = os.path.join(CACHE_DIR, key + ".png")
    if not os.path.exists(target):
        img = circle_image(path, size)
        if img.isNull():
            img = letter_image(name, color, size)
        os.makedirs(CACHE_DIR, exist_ok=True)
        img.save(target)
    return target


def vcard_avatar_file(data):
    """File with a shared contact's (vCard) Base64 picture; "" for none."""
    if not data:
        return ""
    target = os.path.join(CACHE_DIR, "vcard-" + hashlib.sha1(data.encode()).hexdigest())
    if not os.path.exists(target):
        try:
            raw = base64.b64decode(data)
        except (binascii.Error, ValueError):
            logging.debug("invalid vCard picture")
            return ""
        write_file(target, raw)
    return target
