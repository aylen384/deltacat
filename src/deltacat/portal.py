"""Native file dialogs through xdg-desktop-portal (org.freedesktop.portal.FileChooser).

Exposed to QML as `PortalFileDialog`. If the portal isn't available, `failed` is emitted
and the QML wrapper (NFileDialog.qml) falls back to Qt's own FileDialog.
"""

import itertools
import logging
import re

from PySide6.QtCore import Property, QObject, Signal, Slot
from PySide6.QtGui import QGuiApplication

try:
    import gi

    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    Gio = GLib = None

PORTAL = "org.freedesktop.portal.Desktop"
PORTAL_PATH = "/org/freedesktop/portal/desktop"
_tokens = itertools.count(1)


def _portal_filters(name_filters):
    """Qt-style ["Images (*.png *.jpg)"] -> portal a(sa(us)) [("Images", [(0, "*.png"), ...])]."""
    filters = []
    for f in name_filters:
        m = re.match(r"\s*(.*?)\s*\(([^)]*)\)\s*$", f)
        label, patterns = (m.group(1), m.group(2).split()) if m else (f, [f])
        filters.append((label or " ".join(patterns), [(0, p) for p in patterns]))
    return filters


_bus = None


def _session_bus():
    # Keep a reference: Gio drops the shared connection once nothing holds it, and the
    # portal cancels the dialog as soon as our connection goes away.
    global _bus
    if _bus is None:
        _bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    return _bus


def _parent_window():
    win = QGuiApplication.focusWindow()
    if win is not None and QGuiApplication.platformName() == "xcb":
        return f"x11:{int(win.winId()):x}"
    return ""


class PortalFileDialog(QObject):
    accepted = Signal("QVariantList")
    rejected = Signal()
    failed = Signal()

    titleChanged = Signal()
    settingsChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._title = ""
        self._accept_label = ""
        self._multiple = False
        self._save = False
        self._current_name = ""
        self._name_filters = []
        self._directory = False
        self._subscription = None

    def _set(self, attr, value):
        if getattr(self, attr) != value:
            setattr(self, attr, value)
            self.settingsChanged.emit()

    title = Property(str, lambda s: s._title, lambda s, v: s._set("_title", v), notify=settingsChanged)
    acceptLabel = Property(str, lambda s: s._accept_label, lambda s, v: s._set("_accept_label", v), notify=settingsChanged)
    multiple = Property(bool, lambda s: s._multiple, lambda s, v: s._set("_multiple", v), notify=settingsChanged)
    saveMode = Property(bool, lambda s: s._save, lambda s, v: s._set("_save", v), notify=settingsChanged)
    currentName = Property(str, lambda s: s._current_name, lambda s, v: s._set("_current_name", v), notify=settingsChanged)
    directory = Property(bool, lambda s: s._directory, lambda s, v: s._set("_directory", v), notify=settingsChanged)
    nameFilters = Property(
        "QStringList", lambda s: s._name_filters, lambda s, v: s._set("_name_filters", list(v)), notify=settingsChanged
    )

    @Slot()
    def open(self):
        if Gio is None:
            self.failed.emit()
            return
        try:
            bus = _session_bus()
        except GLib.Error:
            self.failed.emit()
            return

        token = f"deltacat{next(_tokens)}"
        sender = bus.get_unique_name().lstrip(":").replace(".", "_")
        request_path = f"{PORTAL_PATH}/request/{sender}/{token}"

        options = {"handle_token": GLib.Variant("s", token)}
        if self._accept_label:
            options["accept_label"] = GLib.Variant("s", self._accept_label)
        if self._save:
            method = "SaveFile"
            if self._current_name:
                options["current_name"] = GLib.Variant("s", self._current_name)
        else:
            method = "OpenFile"
            options["multiple"] = GLib.Variant("b", self._multiple)
            if self._directory:
                options["directory"] = GLib.Variant("b", True)
        filters = [] if self._directory else _portal_filters(self._name_filters)
        if filters:
            options["filters"] = GLib.Variant("a(sa(us))", filters)
            options["current_filter"] = GLib.Variant("(sa(us))", filters[0])

        # Subscribe before calling so the response can't be missed.
        self._unsubscribe(bus)
        self._subscription = bus.signal_subscribe(
            PORTAL,
            "org.freedesktop.portal.Request",
            "Response",
            request_path,
            None,
            Gio.DBusSignalFlags.NONE,
            self._on_response,
        )

        def call_done(conn, result):
            try:
                conn.call_finish(result)
            except GLib.Error as e:
                logging.warning("File chooser portal unavailable: %s", e.message)
                self._unsubscribe(conn)
                self.failed.emit()

        bus.call(
            PORTAL,
            PORTAL_PATH,
            "org.freedesktop.portal.FileChooser",
            method,
            GLib.Variant("(ssa{sv})", (_parent_window(), self._title, options)),
            GLib.VariantType("(o)"),
            Gio.DBusCallFlags.NONE,
            -1,
            None,
            call_done,
        )

    def _unsubscribe(self, bus):
        if self._subscription is not None:
            bus.signal_unsubscribe(self._subscription)
            self._subscription = None

    def _on_response(self, conn, _sender, _path, _iface, _signal, params):
        self._unsubscribe(conn)
        response, results = params.unpack()
        uris = list(results.get("uris", [])) if response == 0 else []
        if uris:
            self.accepted.emit(uris)
        else:
            self.rejected.emit()
