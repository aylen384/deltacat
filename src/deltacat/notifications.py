"""Desktop notifications via org.freedesktop.Notifications (D-Bus).

Unlike `notify-send`, this returns the notification id, so a notification can be
closed again (e.g. the incoming-call notification once the call is answered or missed).
"""

import logging
import shutil
import subprocess

try:
    import gi

    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    Gio = GLib = None

_bus = None

URGENCY_NORMAL = 1
URGENCY_CRITICAL = 2


def _proxy():
    global _bus
    if Gio is None:
        return None
    if _bus is None:
        try:
            _bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        except GLib.Error:
            return None
    return _bus


def _call(bus, method, params, reply_type=None):
    name = "org.freedesktop.Notifications"
    return bus.call_sync(
        name, "/org/freedesktop/Notifications", name, method, params, reply_type, Gio.DBusCallFlags.NONE, 2000, None
    )


def notify(title, body, icon="", urgency=URGENCY_NORMAL, timeout_ms=-1, silent=False):
    """Show a notification; returns its id (0 if it can't be closed later)."""
    bus = _proxy()
    if bus is not None:
        try:
            hints = {"urgency": GLib.Variant("y", urgency), "desktop-entry": GLib.Variant("s", "deltacat")}
            if silent:
                hints["suppress-sound"] = GLib.Variant("b", True)
            params = GLib.Variant("(susssasa{sv}i)", ("DeltaCat", 0, icon or "", title, body, [], hints, timeout_ms))
            return _call(bus, "Notify", params, GLib.VariantType("(u)")).unpack()[0]
        except GLib.Error as e:
            logging.warning("notification failed: %s", e.message)
    if shutil.which("notify-send"):
        cmd = ["notify-send", *(["-i", icon] if icon else []), *(["-h", "boolean:suppress-sound:true"] if silent else [])]
        cmd += ["-a", "DeltaCat", "-u", "critical" if urgency == URGENCY_CRITICAL else "normal", title, body]
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


def close(notification_id):
    """Remove a notification shown by notify()."""
    bus = _proxy()
    if not notification_id or bus is None:
        return
    try:
        _call(bus, "CloseNotification", GLib.Variant("(u)", (notification_id,)))
    except GLib.Error as e:
        logging.warning("closing notification failed: %s", e.message)
