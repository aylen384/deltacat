"""System tray icon showing whether there are unread messages."""

import os

from PySide6.QtCore import QObject, QRectF, Qt
from PySide6.QtGui import QColor, QFont, QIcon, QPixmap
from PySide6.QtSvg import QSvgRenderer
from PySide6.QtWidgets import QMenu, QSystemTrayIcon

from .util import antialiased_painter

LOGO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "qml", "DeltaCat", "deltacat.svg")


def raise_window(w):
    """Show, raise and focus a (possibly minimized or hidden) window."""
    if w.visibility() in (w.Visibility.Minimized, w.Visibility.Hidden):
        w.showNormal()
    w.show()
    w.raise_()
    w.requestActivate()


def _icon(unread):
    """The logo, with a red badge (and count) when there are unread messages."""
    icon = QIcon()
    renderer = QSvgRenderer(LOGO)
    for size in (16, 22, 24, 32, 48, 64):
        pm = QPixmap(size, size)
        pm.fill(Qt.GlobalColor.transparent)
        p = antialiased_painter(pm)
        renderer.render(p, QRectF(0, 0, size, size))
        if unread:
            d = size * 0.58
            badge = QRectF(size - d, 0, d, d)
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(QColor("#e0245e"))
            p.drawEllipse(badge)
            if size >= 22:
                f = QFont()
                f.setBold(True)
                f.setPixelSize(int(d * 0.62))
                p.setFont(f)
                p.setPen(QColor("white"))
                p.drawText(badge, Qt.AlignmentFlag.AlignCenter, "9+" if unread > 9 else str(unread))
        p.end()
        icon.addPixmap(pm)
    return icon


class Tray(QObject):
    def __init__(self, backend, window, parent=None):
        super().__init__(parent)
        self._window = window
        self._unread = -1
        self._icons = {}

        self._tray = QSystemTrayIcon(self)
        self._tray.activated.connect(self._on_activated)
        self._menu = QMenu()
        self._menu.addAction("Show DeltaCat", self.show_window)
        self._menu.addSeparator()
        self._menu.addAction("Quit", lambda: window.close())
        self._tray.setContextMenu(self._menu)

        self._model = model = backend.accounts
        for sig in (model.dataChanged, model.rowsInserted, model.rowsRemoved, model.modelReset):
            sig.connect(self._update)
        self._update()
        self._tray.show()

    def _update(self, *_):
        unread = sum(it.get("unread", 0) for it in self._model.items())
        if unread == self._unread:
            return
        self._unread = unread
        key = min(unread, 10)
        if key not in self._icons:
            self._icons[key] = _icon(key)
        self._tray.setIcon(self._icons[key])
        self._tray.setToolTip(f"DeltaCat – {unread} unread message{'s' if unread != 1 else ''}" if unread else "DeltaCat")

    def show_window(self):
        raise_window(self._window)

    def _on_activated(self, reason):
        if reason in (QSystemTrayIcon.ActivationReason.Trigger, QSystemTrayIcon.ActivationReason.DoubleClick):
            if self._window.isActive():
                self._window.showMinimized()
            else:
                self.show_window()
