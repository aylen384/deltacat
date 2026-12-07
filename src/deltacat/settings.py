"""Settings for the current profile, exposed to QML as `Backend.settings`.

Covers: profile, chats & media options, relays (transports), connectivity, storage,
backups and adding a second device.
"""

import base64
import html
import logging
import os
import re
import threading

from PySide6.QtCore import Property, QBuffer, QIODevice, QObject, QRectF, QSettings, Qt, Signal, Slot
from PySide6.QtGui import QColor, QImage, QPainter

from .qrimage import qr_image_url
from .util import error_text, human_size, local_path

DOT_COLORS = {"red": "#f33b2d", "green": "#34c759", "yellow": "#fdc625", "grey": "#808080"}
# Webxdc app store, as in the Android app (Prefs.DEFAULT_WEBXDC_STORE_URL).
DEFAULT_WEBXDC_STORE_URL = "https://webxdc.org/apps/"


def bar_image(percent, fill, track, width=260, height=8, scale=2):
    """Rounded progress bar (quota) as an inline PNG for rich text. Inline, because Qt's
    rich text loads images from an image provider in a way that warns ("QQuickPixmap:
    connectFinished() called when not loading"). Drawn at `scale` for HiDPI screens."""
    w, h = width * scale, height * scale
    img = QImage(w, h, QImage.Format.Format_ARGB32_Premultiplied)
    img.fill(Qt.GlobalColor.transparent)
    p = QPainter(img)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    p.setPen(Qt.PenStyle.NoPen)
    p.setBrush(QColor(track))
    p.drawRoundedRect(QRectF(0, 0, w, h), h / 2, h / 2)
    part = w * max(0, min(100, percent)) / 100
    if part > 0:
        p.setBrush(QColor(fill))
        # At least a full circle, so small values stay visible and round.
        p.drawRoundedRect(QRectF(0, 0, max(part, h), h), h / 2, h / 2)
    p.end()
    buf = QBuffer()
    buf.open(QIODevice.OpenModeFlag.WriteOnly)
    img.save(buf, "PNG")
    return "data:image/png;base64," + base64.b64encode(bytes(buf.data())).decode()


def qt_connectivity_html(src, text_color, track_color):
    """Rewrite core's connectivity HTML into what Qt's rich text engine can render.

    Qt ignores most of the page's CSS (inline-block dots, div widths, border-radius),
    so dots become colored "●" and quota bars become images.
    """
    body = src
    m = re.search(r"<body>(.*)</body>", src, re.S)
    if m:
        body = m.group(1)

    def dot(m):
        classes = m.group(1).split()
        color = next((DOT_COLORS[c] for c in classes if c in DOT_COLORS), "#808080")
        return f'<span style="color:{color}">●</span>'

    body = re.sub(r'<span class="([^"]*\bdot\b[^"]*)"></span>', dot, body)

    def bar(m):
        color = DOT_COLORS.get(m.group(1), "#808080")
        percent = max(0, min(100, int(m.group(2))))
        return (
            f'<br/><img src="{bar_image(percent, color, track_color)}" width="260" height="8"/>'
            f'&nbsp;&nbsp;<span style="color:{text_color}">{html.escape(m.group(3))}</span>'
        )

    body = re.sub(
        r'<div class="bar"><div class="progress (\w+)" style="width: (\d+)%">([^<]*)</div></div>', bar, body
    )
    # A line break right before a nested list would show up as an empty line.
    body = re.sub(r"<br\s*/?>\s*(?=<ul)", "", body)
    # Quota entries: some space below each bar.
    body = re.sub(
        r'<ul class="quota-list">(.*?)</ul>',
        lambda m: '<div style="margin-left:14px; margin-top:4px">'
        + re.sub(r"<li[^>]*>", '<div style="margin-bottom:8px">', m.group(1)).replace("</li>", "</div>")
        + "</div>",
        body,
        flags=re.S,
    )
    # Lists without bullets: Qt always draws them for <li>.
    body = re.sub(r"<ul[^>]*>", '<div style="margin-left:14px">', body)
    body = body.replace("</ul>", "</div>")
    body = re.sub(r'<li class="transport">', '<div style="margin-bottom:12px">', body)
    body = re.sub(r"<li[^>]*>", "<div>", body)
    body = body.replace("</li>", "</div>")
    return f'<div style="color:{text_color}">{body}</div>'


class Settings(QObject):
    changed = Signal()
    connectivityChanged = Signal()
    transportsChanged = Signal()
    blockedChanged = Signal()
    storageChanged = Signal()
    jobChanged = Signal()
    secondDeviceChanged = Signal()
    asyncDone = Signal(object, object)

    def __init__(self, backend):
        super().__init__(backend)
        self._backend = backend
        self._values = {}
        self._connectivity_html = ""
        self._transports = []
        self._blocked = []
        self._storage = {}
        # Relay/backup jobs: {"kind": "relay"|"backup", "busy", "progress", "status", "error"}
        self._job = {}
        # Second device: {"busy", "qr", "qrImage", "status", "error"}
        self._second = {}
        self._qsettings = QSettings()
        self._colors = ("#caccd1", "#3a3f48")
        self.asyncDone.connect(lambda cb, res: cb and cb(res))

    @property
    def _rpc(self):
        return self._backend._rpc

    @property
    def _acc(self):
        return self._backend._acc

    def _async(self, fn, on_done=None, on_error=None):
        def run():
            try:
                res = fn()
            except Exception as e:
                self.asyncDone.emit(on_error, e)
            else:
                self.asyncDone.emit(on_done, res)

        threading.Thread(target=run, daemon=True).start()

    # ------------------------------------------------------------------ loading

    @Slot()
    def reload(self):
        if not self._rpc:
            return
        acc = self._acc
        get = lambda key: self._rpc.get_config(acc, key)  # noqa: E731
        try:
            self._values = {
                "displayName": get("displayname") or "",
                "status": get("selfstatus") or "",
                "privateTag": get("private_tag") or "",
                "avatar": get("selfavatar") or "",
                "readReceipts": get("mdns_enabled") != "0",
                "mediaQuality": int(get("media_quality") or 0),
                "downloadLimit": int(get("download_limit") or 0),
                "deleteDeviceAfter": int(get("delete_device_after") or 0),
                "bccSelf": get("bcc_self") == "1",
                "notifications": self.notificationsEnabled,
                "mentions": self.mentionNotifications,
                "messageSound": self.messageSound,
                "incomingCallSound": self.incomingCallSound,
                "outgoingCallSound": self.outgoingCallSound,
            }
        except Exception:
            logging.exception("loading settings failed")
        self.changed.emit()
        self.reloadTransports()
        self.reloadConnectivity()
        self.reloadBlocked()

    @Slot()
    def reloadBlocked(self):
        try:
            self._blocked = [self._backend._contact_item(c) for c in self._rpc.get_blocked_contacts(self._acc)]
        except Exception:
            self._blocked = []
        self._blocked.sort(key=lambda it: it["name"].lower())
        self.blockedChanged.emit()

    @Slot(int)
    def unblock(self, contact_id):
        self._backend.setContactBlocked(contact_id, False)

    @Slot()
    def reloadTransports(self):
        acc = self._acc
        try:
            sending = self._rpc.get_config(acc, "addr") or ""
            self._transports = [
                {
                    "addr": t["addr"],
                    "sending": t["addr"] == sending,
                    # Full login parameters, for editing the server settings.
                    "params": {k: v for k, v in t.items() if v is not None},
                }
                for t in self._rpc.list_transports(acc)
            ]
        except Exception:
            self._transports = []
        self.transportsChanged.emit()

    @Slot(str, str)
    def setColors(self, text_color, track_color):
        """Theme colors used when converting the connectivity page (set from QML)."""
        self._colors = (text_color, track_color)
        self.reloadConnectivity()

    @Slot()
    def reloadConnectivity(self):
        try:
            raw = self._rpc.get_connectivity_html(self._acc)
        except Exception as e:
            raw = f"<p>{html.escape(error_text(e))}</p>"
        self._connectivity_html = qt_connectivity_html(raw, *self._colors)
        self.connectivityChanged.emit()

    @Slot()
    def reloadStorage(self):
        acc = self._acc

        def load():
            return {
                "size": human_size(self._rpc.get_account_file_size(acc)),
                "report": self._rpc.get_storage_usage_report_string(acc),
            }

        def done(res):
            self._storage = res
            self.storageChanged.emit()

        def failed(e):
            self._storage = {"size": "", "report": error_text(e)}
            self.storageChanged.emit()

        self._storage = {"size": "", "report": "Calculating…"}
        self.storageChanged.emit()
        self._async(load, done, failed)

    def on_event(self, kind, ev):
        """Core events for the current profile, forwarded by Backend."""
        if kind == "ConnectivityChanged":
            self.reloadConnectivity()
        elif kind == "ContactsChanged":
            self.reloadBlocked()
        elif kind in ("TransportsModified", "ConfigSynced"):
            self.reloadTransports()
            if kind == "ConfigSynced":
                self.reload()
        elif kind == "ConfigureProgress" and self._job.get("kind") == "relay":
            self._set_job(progress=ev.get("progress", 0), status=ev.get("comment") or self._job.get("status", ""))
        elif kind == "ImexProgress":
            progress = ev.get("progress", 0)
            if self._job.get("kind") == "backup" and self._job.get("busy"):
                self._set_job(progress=progress)
            if self._second.get("busy"):
                if progress == 1000:
                    self._set_second(status="Second device set up successfully.")
                elif progress > 0 and self._second.get("qr"):
                    self._set_second(status=f"Transferring… {progress // 10}%")
        elif kind == "ImexFileWritten" and self._job.get("kind") == "backup":
            self._set_job(status=f"Backup written to {ev.get('path', '')}")

    # ------------------------------------------------------------------ properties

    values = Property("QVariantMap", lambda s: s._values, notify=changed)
    connectivityHtml = Property(str, lambda s: s._connectivity_html, notify=connectivityChanged)
    transports = Property("QVariantList", lambda s: s._transports, notify=transportsChanged)
    blocked = Property("QVariantList", lambda s: s._blocked, notify=blockedChanged)
    storage = Property("QVariantMap", lambda s: s._storage, notify=storageChanged)
    job = Property("QVariantMap", lambda s: s._job, notify=jobChanged)
    secondDevice = Property("QVariantMap", lambda s: s._second, notify=secondDeviceChanged)

    def _set_job(self, **kw):
        self._job = {**self._job, **kw}
        self.jobChanged.emit()

    def _set_second(self, **kw):
        self._second = {**self._second, **kw}
        self.secondDeviceChanged.emit()

    # ------------------------------------------------------------------ simple options

    def _set_config(self, key, value):
        try:
            self._rpc.set_config(self._acc, key, value)
        except Exception as e:
            self._backend.notice.emit(error_text(e))
        self.reload()

    @Slot(bool)
    def setReadReceipts(self, on):
        self._set_config("mdns_enabled", "1" if on else "0")

    @Slot(int)
    def setMediaQuality(self, value):
        self._set_config("media_quality", str(value))

    @Slot(int)
    def setDownloadLimit(self, value):
        self._set_config("download_limit", str(value))

    @Slot(int)
    def setDeleteDeviceAfter(self, seconds):
        self._set_config("delete_device_after", str(seconds))

    @Slot(bool)
    def setBccSelf(self, on):
        self._set_config("bcc_self", "1" if on else "0")

    @Slot(str, str, str)
    def saveProfile(self, name, status, tag):
        try:
            self._rpc.set_config(self._acc, "displayname", name.strip() or None)
            # The bio may have several lines; only trailing whitespace is dropped.
            self._rpc.set_config(self._acc, "selfstatus", status.rstrip() or None)
            self._rpc.set_config(self._acc, "private_tag", tag.strip() or None)
        except Exception as e:
            self._backend.notice.emit(error_text(e))
        self.reload()
        self._backend._load_self()
        self._backend._load_accounts()

    def _get_notifications(self):
        return self._qsettings.value("notifications/enabled", True, type=bool)

    notificationsEnabled = Property(bool, _get_notifications, notify=changed)

    def _get_mentions(self):
        return self._qsettings.value("notifications/mentions", True, type=bool)

    # Replies and reactions to your messages (and app notifications) in muted groups.
    mentionNotifications = Property(bool, _get_mentions, notify=changed)

    def _sound(self, key):
        return self._qsettings.value(f"sounds/{key}", True, type=bool)

    messageSound = Property(bool, lambda s: s._sound("message"), notify=changed)
    incomingCallSound = Property(bool, lambda s: s._sound("incomingCall"), notify=changed)
    outgoingCallSound = Property(bool, lambda s: s._sound("outgoingCall"), notify=changed)

    @Slot(str, bool)
    def setSound(self, key, on):
        """key: "message", "incomingCall" or "outgoingCall"."""
        self._qsettings.setValue(f"sounds/{key}", on)
        if not on and key != "message":
            from . import sounds

            sounds.stop_ring()
        self.reload()

    def _get_store_url(self):
        return self._qsettings.value("webxdc/storeUrl", "", type=str) or DEFAULT_WEBXDC_STORE_URL

    # Where "Add an app" finds apps; the same default as the Android app.
    webxdcStoreUrl = Property(str, _get_store_url, notify=changed)
    defaultWebxdcStoreUrl = Property(str, lambda s: DEFAULT_WEBXDC_STORE_URL, constant=True)

    @Slot(str)
    def setWebxdcStoreUrl(self, url):
        url = url.strip()
        if url and "://" not in url:
            url = "https://" + url
        if not url or url == DEFAULT_WEBXDC_STORE_URL:
            self._qsettings.remove("webxdc/storeUrl")
        else:
            self._qsettings.setValue("webxdc/storeUrl", url)
        self.changed.emit()

    @Slot(bool)
    def setNotificationsEnabled(self, on):
        self._qsettings.setValue("notifications/enabled", on)
        self.reload()

    @Slot(bool)
    def setMentionNotifications(self, on):
        self._qsettings.setValue("notifications/mentions", on)
        self.reload()

    # ------------------------------------------------------------------ relays

    @Slot(str)
    def addRelay(self, link):
        link = link.strip()
        if not link:
            return
        acc = self._acc
        self._set_job(kind="relay", busy=True, progress=0, status="Adding relay…", error="")

        def done(_):
            self._set_job(busy=False, status="Relay added.")
            self.reloadTransports()

        def failed(e):
            self._set_job(busy=False, status="", error=error_text(e))

        self._async(lambda: self._rpc.add_transport_from_qr(acc, link), done, failed)

    @Slot("QVariantMap")
    def addRelayWithParams(self, params):
        """Add an email account as relay; `params` is an EnteredLoginParam incl. server settings."""
        self._save_relay(params, "Adding relay…", "Relay added.")

    @Slot("QVariantMap")
    def updateRelay(self, params):
        """Change the server settings of an existing relay (same address)."""
        self._save_relay(params, "Saving relay settings…", "Relay settings saved.")

    def _save_relay(self, params, busy_text, done_text):
        from .backend import clean_login_params

        acc = self._acc
        params = clean_login_params(params)
        self._set_job(kind="relay", busy=True, progress=0, status=busy_text, error="")

        def done(_):
            self._set_job(busy=False, status=done_text)
            self.reloadTransports()

        def failed(e):
            self._set_job(busy=False, status="", error=error_text(e))

        self._async(lambda: self._rpc.add_or_update_transport(acc, params), done, failed)

    @Slot(str)
    def deleteRelay(self, addr):
        try:
            self._rpc.delete_transport(self._acc, addr)
        except Exception as e:
            self._backend.notice.emit(error_text(e))
        self.reloadTransports()

    @Slot()
    def cancelJob(self):
        if self._job.get("busy"):
            try:
                self._rpc.stop_ongoing_process(self._acc)
            except Exception:
                logging.exception("stop_ongoing_process failed")

    @Slot()
    def clearJob(self):
        if not self._job.get("busy"):
            self._job = {}
            self.jobChanged.emit()

    # ------------------------------------------------------------------ backups

    @Slot(str, str)
    def exportBackup(self, folder_url, passphrase):
        folder = local_path(folder_url)
        if not folder or not os.path.isdir(folder):
            self._set_job(kind="backup", busy=False, error="Please choose a folder.", status="")
            return
        acc = self._acc
        self._set_job(kind="backup", busy=True, progress=0, status=f"Exporting backup to {folder}…", error="")

        def run():
            self._rpc.export_backup(acc, folder, passphrase or None)
            # export_backup stops I/O while it runs; make sure it is running again.
            self._rpc.start_io(acc)

        def done(_):
            self._set_job(busy=False, progress=1000)
            if not self._job.get("status", "").startswith("Backup written"):
                self._set_job(status="Backup exported.")

        def failed(e):
            self._restart_io(acc)
            self._set_job(busy=False, status="", error=error_text(e))

        self._async(run, done, failed)

    def _restart_io(self, acc):
        """Restart I/O after a backup or transfer (which stop it); errors only go to the log."""
        if not self._rpc:
            return
        try:
            self._rpc.start_io(acc)
        except Exception:
            logging.exception("start_io failed")

    # ------------------------------------------------------------------ second device

    @Slot()
    def startSecondDevice(self):
        if self._second.get("busy"):
            return
        acc = self._acc
        self._set_second(busy=True, qr="", qrImage="", status="Preparing…", error="")

        def provide():
            # Blocks until the other device fetched the backup (or we cancel).
            self._rpc.provide_backup(acc)

        def provided(_):
            ok = self._second.get("status", "").startswith("Second device set up")
            self._set_second(busy=False, qr="", qrImage="", status=self._second["status"] if ok else "")
            self._restart_io(acc)

        def provide_failed(e):
            msg = error_text(e)
            cancelled = "cancel" in msg.lower() or "stopped" in msg.lower()
            self._set_second(busy=False, qr="", qrImage="", status="", error="" if cancelled else msg)
            self._restart_io(acc)

        def fetch_qr():
            qr = self._rpc.get_backup_qr(acc)
            svg = self._rpc.create_qr_svg(qr)
            return qr, qr_image_url(svg)

        def got_qr(res):
            qr, image = res
            if self._second.get("busy"):
                self._set_second(
                    qr=qr,
                    qrImage=image,
                    status="Scan this code with the other device: in Delta Chat choose "
                    "“I already have a profile” → “Add as second device”.",
                )

        def qr_failed(e):
            if self._second.get("busy"):
                self._set_second(error=error_text(e))

        self._async(provide, provided, provide_failed)
        self._async(fetch_qr, got_qr, qr_failed)

    @Slot()
    def cancelSecondDevice(self):
        if self._second.get("busy"):
            try:
                self._rpc.stop_ongoing_process(self._acc)
            except Exception:
                logging.exception("stop_ongoing_process failed")
