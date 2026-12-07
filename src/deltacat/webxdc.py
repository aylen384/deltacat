"""Webxdc apps (https://webxdc.org/docs/spec/).

Every open app instance gets its own origin, webxdc://acc<A>-msg<M>/, so its storage is
separate from other apps and instances. Files are served straight from the .xdc (a zip)
by a scheme handler; requests to anything but the app's own origin, data: and blob: are
blocked, so apps can't reach the network. window.webxdc (xdc/webxdc.js) talks to
Python through QWebChannel: one WebxdcBridge per open instance.
"""

import base64
import hashlib
import json
import logging
import mimetypes
import os
import shutil
import tempfile
import weakref
import zipfile

from PySide6.QtCore import Property, QBuffer, QByteArray, QFile, QIODevice, QObject, QUrl, Signal, Slot, qVersion
from PySide6.QtGui import QDesktopServices
from PySide6.QtQml import QQmlComponent

from . import notifications
from .models import SyncListModel
from .util import error_text, local_path

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEME = b"webxdc"
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "deltacat")
ICON_DIR = os.path.join(CACHE_DIR, "webxdc-icons")
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif"}
# Whether apps were told to use a dark color scheme (see set_color_scheme()).
DARK_PAGES = False

# Apps may only use their own files (plus inline data); no network. (Chromium has no CSP
# directive for WebRTC; xdc/guard.js removes it.)
CSP = (
    "default-src 'self'; "
    "style-src 'self' 'unsafe-inline' blob:; "
    "font-src 'self' data: blob:; "
    "script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; "
    "worker-src 'self' blob:; "
    "connect-src 'self' data: blob:; "
    "img-src 'self' data: blob:; "
    "media-src 'self' data: blob:; "
    "frame-src 'self' data: blob:; "
    "form-action 'none'"
)

try:
    from PySide6 import QtWebChannel  # noqa: F401
    from PySide6.QtWebEngineCore import (
        QWebEngineUrlRequestInterceptor,
        QWebEngineUrlRequestJob,
        QWebEngineUrlScheme,
        QWebEngineUrlSchemeHandler,
    )
    from PySide6.QtWebEngineQuick import QQuickWebEngineProfile

    WEBENGINE = True
except ImportError:
    WEBENGINE = False


def register_scheme():
    """Must run before QtWebEngine is initialized."""
    if not WEBENGINE:
        return
    scheme = QWebEngineUrlScheme(SCHEME)
    scheme.setSyntax(QWebEngineUrlScheme.Syntax.Host)
    flags = QWebEngineUrlScheme.Flag
    scheme.setFlags(flags.SecureScheme | flags.CorsEnabled | flags.FetchApiAllowed)
    QWebEngineUrlScheme.registerScheme(scheme)


def set_color_scheme():
    """Let apps follow DeltaCat's theme (`prefers-color-scheme`). Chromium only reads this
    at startup, so must run before QtWebEngine is initialized; after switching the theme,
    apps follow once DeltaCat is restarted."""
    from PySide6.QtCore import QSettings

    global DARK_PAGES
    DARK_PAGES = QSettings("deltacat", "deltacat").value("ui/darkTheme", True, type=bool)
    flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
    if "preferredColorScheme" not in flags:
        scheme = 0 if DARK_PAGES else 1
        os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = f"{flags} --blink-settings=preferredColorScheme={scheme}".strip()


def core_b64decode(data):
    """Base64 from core (blobs, HTTP responses) comes without "=" padding."""
    return base64.b64decode(data + "=" * (-len(data) % 4))


def _read(name):
    with open(os.path.join(HERE, "xdc", name), encoding="utf-8") as f:
        return f.read()


def icon_file(rpc, acc, msg_id, xdc, icon):
    """Cached file with the app's icon (from the .xdc, or core's default icon)."""
    if not xdc or not icon:
        return ""
    key = hashlib.sha1(f"{xdc}|{icon}".encode()).hexdigest()
    target = os.path.join(ICON_DIR, key + (os.path.splitext(icon)[1] or ".png"))
    if os.path.exists(target):
        return target
    try:
        with zipfile.ZipFile(xdc) as z:
            data = z.read(icon)
    except (OSError, KeyError, zipfile.BadZipFile):
        try:
            data = core_b64decode(rpc.get_webxdc_blob(acc, msg_id, icon))
        except Exception:
            return ""
    os.makedirs(ICON_DIR, exist_ok=True)
    with open(target, "wb") as f:
        f.write(data)
    return target


def view_type_for(name):
    ext = os.path.splitext(name)[1].lower()
    if ext == ".xdc":
        return "Webxdc"
    if ext == ".gif":
        return "Gif"
    return "Image" if ext in IMAGE_EXTS else "File"


class WebxdcAppsModel(SyncListModel):
    """Open app windows."""

    ROLES = ["key", "url", "appName", "chatName", "icon", "sourceCodeUrl"]


class Instance:
    def __init__(self, acc, msg_id, chat_id, path, info, self_name, chat_name, icon):
        self.acc = acc
        self.msg_id = msg_id
        self.chat_id = chat_id
        self.key = f"acc{acc}-msg{msg_id}"
        self.path = path
        self.info = info
        self.self_name = self_name
        self.chat_name = chat_name
        self.icon = icon
        self.realtime = False
        self.bridge = None
        self._zip = None

    def read(self, name):
        try:
            if self._zip is None:
                self._zip = zipfile.ZipFile(self.path)
            return self._zip.read(name)
        except (OSError, KeyError, zipfile.BadZipFile):
            return None

    def close(self):
        if self._zip is not None:
            self._zip.close()
            self._zip = None


class WebxdcBridge(QObject):
    """window.webxdc's connection to Python (QWebChannel object "dc") for one instance."""

    updatesAvailable = Signal()
    realtimeData = Signal(str)
    filesImported = Signal(int, str)

    def __init__(self, manager, inst):
        super().__init__(manager)
        self._m = manager
        self._i = inst

    @property
    def _rpc(self):
        return self._m._rpc

    @Slot(str, str, result=str)
    def sendUpdate(self, update, descr):
        try:
            self._rpc.send_webxdc_status_update(self._i.acc, self._i.msg_id, update, descr or "")
        except Exception as e:
            return error_text(e)
        return ""

    @Slot(int, result=str)
    def getUpdates(self, serial):
        try:
            return self._rpc.get_webxdc_status_updates(self._i.acc, self._i.msg_id, max(0, serial))
        except Exception as e:
            logging.warning("webxdc updates: %s", error_text(e))
            return "[]"

    @Slot(str, result=str)
    def sendToChat(self, data):
        return self._m._request_share(self._i, data)

    @Slot(int, str)
    def importFiles(self, request_id, filters):
        try:
            filters = json.loads(filters) or {}
        except ValueError:
            filters = {}
        self._m.importRequested.emit(self._i.key, request_id, filters if isinstance(filters, dict) else {})

    @Slot()
    def joinRealtime(self):
        inst = self._i
        inst.realtime = True
        self._m._background(lambda: self._rpc.send_webxdc_realtime_advertisement(inst.acc, inst.msg_id))

    @Slot(str)
    def sendRealtime(self, data):
        inst = self._i
        if not inst.realtime:
            return
        try:
            payload = list(base64.b64decode(data))
        except ValueError:
            return
        self._m._background(lambda: self._rpc.send_webxdc_realtime_data(inst.acc, inst.msg_id, payload))

    @Slot()
    def leaveRealtime(self):
        self._m._leave_realtime(self._i)


class Webxdc(QObject):
    """Open webxdc instances; QML shows one window per row of `apps`."""

    profileChanged = Signal()
    raiseRequested = Signal(str)
    navigateRequested = Signal(str, str)
    importRequested = Signal(str, int, "QVariantMap")
    # webxdc.sendToChat(): the main window lets the user pick a chat.
    shareRequested = Signal(str)
    storeChanged = Signal()

    def __init__(self, backend):
        super().__init__(backend)
        self._backend = backend
        self._apps = WebxdcAppsModel(self)
        self._instances = {}
        self._active = set()
        self._shares = {}
        self._profile = None
        self._store_profile = None
        self._profile_owners = []
        self._engine = None
        self._handler = None
        self._interceptor = None
        self._guard = _read("guard.js") if WEBENGINE else ""
        self._api = None
        # The app store window: {"acc", "chatId", "chatName", "url", "busy"} while open.
        self._store = {}

    @property
    def _rpc(self):
        return self._backend._rpc

    def _background(self, fn):
        self._backend._async(fn, None, lambda e: logging.warning("webxdc: %s", error_text(e)))

    available = Property(bool, lambda s: WEBENGINE, constant=True)
    apps = Property(QObject, lambda s: s._apps, constant=True)
    profile = Property(QObject, lambda s: s._profile, notify=profileChanged)
    guardScript = Property(str, lambda s: s._guard, constant=True)
    darkPages = Property(bool, lambda s: DARK_PAGES, constant=True)
    store = Property("QVariantMap", lambda s: s._store, notify=storeChanged)

    def _get_store_profile(self):
        # A normal profile with network access (the apps' profile blocks everything).
        if self._store_profile is None:
            self._store_profile = self._create_profile("webxdc-store")
            self._store_profile.setSpellCheckEnabled(False)
            self._store_profile.setPushServiceEnabled(False)
            self._store_profile.downloadRequested.connect(lambda download: download.cancel())
        return self._store_profile

    storeProfile = Property(QObject, _get_store_profile, constant=True)

    # ------------------------------------------------------------------ app store

    @Slot(int)
    def openStore(self, chat_id):
        """Browse the app store (Settings → Chats and media) to add an app to `chat_id`."""
        if not chat_id:
            return
        acc = self._backend._acc
        try:
            name = self._rpc.get_basic_chat_info(acc, chat_id).get("name", "")
        except Exception:
            name = ""
        url = self._backend._settings.webxdcStoreUrl
        if self._store:
            # Already open: just point it at the new chat.
            self._store = {**self._store, "acc": acc, "chatId": chat_id, "chatName": name}
        else:
            self._store = {"acc": acc, "chatId": chat_id, "chatName": name, "url": url, "busy": False}
        self.storeChanged.emit()
        self.raiseRequested.emit("store")

    @Slot()
    def closeStore(self):
        if self._store:
            self._store = {}
            self.storeChanged.emit()

    @Slot(str)
    def addFromStore(self, url):
        """An .xdc link in the store was clicked: download it (through core, which also uses
        the profile's proxy) and attach it to the chat's draft."""
        store = self._store
        if not store or store.get("busy"):
            return
        acc, chat_id = store["acc"], store["chatId"]
        name = os.path.basename(QUrl(url).path()) or "app.xdc"
        if not name.lower().endswith(".xdc"):
            name += ".xdc"
        self._store = {**store, "busy": True}
        self.storeChanged.emit()

        def download():
            return core_b64decode(self._rpc.get_http_response(acc, url)["blob"])

        def done(data):
            tmp = tempfile.mkdtemp(prefix="deltacat-xdc-")
            try:
                path = os.path.join(tmp, name)
                with open(path, "wb") as f:
                    f.write(data)
                zipfile.ZipFile(path).close()
                text, quote = self._draft_text(acc, chat_id)
                self._rpc.misc_set_draft(acc, chat_id, text, path, name, quote, "Webxdc")
            except (OSError, zipfile.BadZipFile):
                failed(ValueError(f"{name} is not a webxdc app"))
                return
            except Exception as e:
                failed(e)
                return
            finally:
                shutil.rmtree(tmp, ignore_errors=True)
            self.closeStore()
            if acc != self._backend._acc:
                self._backend.selectAccount(acc)
            self._backend.openChat(chat_id)
            self._backend.reloadDraft()
            self._backend.notice.emit(f"{name} added – press Send to share it")

        def failed(e):
            if self._store:
                self._store = {**self._store, "busy": False}
                self.storeChanged.emit()
            self._backend.notice.emit(f"Could not add the app: {error_text(e)}")

        self._backend._async(download, done, failed)

    @Slot(str, int, str, int, str)
    def consoleMessage(self, key, level, message, line, source):
        """Console output of apps goes to the debug log (apps are often chatty)."""
        logging.debug("webxdc %s: %s (%s:%d)", key, message, source, line)

    @Slot(str)
    def shareApp(self, key):
        """App window menu: send a copy of this app (without its state) to another chat."""
        inst = self._instances.get(key)
        if not inst:
            return
        if inst.acc != self._backend._acc:
            self._backend.selectAccount(inst.acc)
        self._backend.requestForward(inst.msg_id)

    def set_engine(self, engine):
        """The QML engine; needed to create the apps' profile the Qt >= 6.9 way. Only a
        weak reference: main.py destroys the engine (the QML scene) before the backend."""
        self._engine = weakref.ref(engine) if engine is not None else None

    def _create_profile(self, storage_name):
        """From Qt 6.9 on, profiles are made with WebEngineProfilePrototype (constructing
        one directly is deprecated and warns); older versions only have the constructor."""
        engine = self._engine() if self._engine is not None else None
        if engine is not None and tuple(int(p) for p in qVersion().split(".")[:2]) >= (6, 9):
            component = QQmlComponent(engine)
            component.setData(
                (
                    "import QtQml\nimport QtWebEngine\n"
                    "QtObject {\n"
                    "    readonly property WebEngineProfilePrototype prototype: WebEngineProfilePrototype {\n"
                    f"        storageName: {json.dumps(storage_name)}\n"
                    "        httpCacheType: WebEngineProfile.MemoryHttpCache\n"
                    "        persistentCookiesPolicy: WebEngineProfile.NoPersistentCookies\n"
                    "    }\n"
                    "    property WebEngineProfile profile: null\n"
                    "    Component.onCompleted: profile = prototype.instance()\n"
                    "}\n"
                ).encode(),
                QUrl(),
            )
            owner = component.create()
            profile = owner.property("profile") if owner is not None else None
            if profile is not None:
                # Goes away with the QML scene that uses it.
                owner.setParent(engine)
                self._profile_owners.append(owner)
                return profile
            logging.warning("webxdc: WebEngineProfilePrototype failed: %s", component.errorString())
        profile = QQuickWebEngineProfile(self)
        profile.setStorageName(storage_name)
        profile.setHttpCacheType(QQuickWebEngineProfile.HttpCacheType.MemoryHttpCache)
        profile.setPersistentCookiesPolicy(QQuickWebEngineProfile.PersistentCookiesPolicy.NoPersistentCookies)
        return profile

    def _ensure_profile(self):
        if self._profile is not None:
            return
        # One profile for all apps; storage is per origin, i.e. per instance. Separate
        # accounts folders get separate storage.
        digest = hashlib.sha1(os.path.abspath(self._backend._accounts_dir).encode()).hexdigest()[:12]
        profile = self._create_profile(f"webxdc-{digest}")
        profile.setSpellCheckEnabled(False)
        profile.setPushServiceEnabled(False)
        self._handler = _SchemeHandler(self)
        profile.installUrlSchemeHandler(SCHEME, self._handler)
        self._interceptor = _Interceptor(self)
        profile.setUrlRequestInterceptor(self._interceptor)
        profile.downloadRequested.connect(lambda download: download.cancel())
        self._profile = profile
        self.profileChanged.emit()

    def _api_js(self, inst):
        if self._api is None:
            f = QFile(":/qtwebchannel/qwebchannel.js")
            channel_js = bytes(f.readAll()).decode() if f.open(QIODevice.OpenModeFlag.ReadOnly) else ""
            self._api = channel_js + "\n" + _read("webxdc.js")
        config = {
            "selfAddr": inst.info.get("selfAddr") or "",
            "selfName": inst.self_name,
            "sendUpdateInterval": inst.info.get("sendUpdateInterval") or 1000,
            "sendUpdateMaxSize": inst.info.get("sendUpdateMaxSize") or 128000,
        }
        return self._api.replace("/*CONFIG*/null", json.dumps(config)).encode()

    # ------------------------------------------------------------------ opening

    @Slot(int)
    def open(self, msg_id):
        """Open the app in this message (current profile)."""
        self.openApp(self._backend._acc, msg_id, "")

    @Slot(int)
    def openInfo(self, info_msg_id):
        """Open the app an app info message belongs to, at the place the message links to."""
        acc = self._backend._acc
        try:
            parent = self._rpc.get_message(acc, info_msg_id).get("parentId")
            href = self._rpc.get_webxdc_href(acc, info_msg_id) or ""
        except Exception as e:
            self._backend.notice.emit(error_text(e))
            return
        if parent:
            self.openApp(acc, parent, href)

    def openApp(self, acc, msg_id, href):
        if not WEBENGINE:
            self._backend.notice.emit("Apps need QtWebEngine")
            return
        key = f"acc{acc}-msg{msg_id}"
        if key in self._instances:
            if href:
                self.navigateRequested.emit(key, self._url(key, href))
            self.raiseRequested.emit(key)
            return
        rpc = self._rpc
        try:
            m = rpc.get_message(acc, msg_id)
            if m.get("viewType") != "Webxdc" or not m.get("file"):
                return
            info = rpc.get_webxdc_info(acc, msg_id)
            chat = rpc.get_basic_chat_info(acc, m["chatId"])
            self_name = rpc.get_config(acc, "displayname") or info.get("selfAddr") or ""
        except Exception as e:
            self._backend.notice.emit(error_text(e))
            return
        icon = icon_file(rpc, acc, msg_id, m["file"], info.get("icon"))
        inst = Instance(acc, msg_id, m["chatId"], m["file"], info, self_name, chat.get("name", ""), icon)
        inst.bridge = WebxdcBridge(self, inst)
        self._ensure_profile()
        self._instances[key] = inst
        self._sync()

    def _url(self, key, href):
        href = (href or "").lstrip("/")
        if not href or href.startswith(("#", "?")):
            href = "index.html" + href
        return f"webxdc://{key}/{href}"

    def _sync(self):
        items = []
        for key, inst in self._instances.items():
            name = inst.info.get("name") or "App"
            if inst.info.get("document"):
                name = f"{inst.info['document']} – {name}"
            items.append(
                {
                    "key": key,
                    "url": self._url(key, ""),
                    "appName": name,
                    "chatName": inst.chat_name,
                    "icon": QUrl.fromLocalFile(inst.icon).toString() if inst.icon else "",
                    "sourceCodeUrl": inst.info.get("sourceCodeUrl") or "",
                }
            )
        self._apps.sync(items)

    @Slot(str, result=QObject)
    def bridge(self, key):
        inst = self._instances.get(key)
        return inst.bridge if inst else None

    @Slot(str)
    def close(self, key):
        inst = self._instances.pop(key, None)
        if not inst:
            return
        self._active.discard(key)
        self._shares.pop(key, None)
        self._leave_realtime(inst)
        inst.close()
        self._sync()
        if inst.bridge:
            inst.bridge.deleteLater()

    @Slot(str, bool)
    def setActive(self, key, active):
        if active:
            self._active.add(key)
        else:
            self._active.discard(key)

    @Slot(str)
    def showInChat(self, key):
        inst = self._instances.get(key)
        if not inst:
            return
        if inst.acc != self._backend._acc:
            self._backend.selectAccount(inst.acc)
        self._backend.showMessage(inst.chat_id, inst.msg_id)

    @Slot(str, result="QVariantMap")
    def openLink(self, url):
        """A link clicked in an app. Delta Chat invite/contact links are opened here. Web and
        mailto: links are only described ({"external", "mail", "target"}): apps can "click"
        links from scripts, so the app window asks before calling openExternal()."""
        lower = url.lower()
        if lower.startswith(("openpgp4fpr:", "https://i.delta.chat/")):
            self._backend.openUrl(url)
        elif lower.startswith(("http://", "https://", "mailto:")):
            q = QUrl(url)
            mail = lower.startswith("mailto:")
            return {"external": True, "mail": mail, "target": q.path() if mail else q.host()}
        return {"external": False}

    @Slot(str)
    def openExternal(self, url):
        """Open a web or mailto: link from an app in the browser / email client."""
        if url.lower().startswith(("http://", "https://", "mailto:")):
            QDesktopServices.openUrl(QUrl(url))

    def _leave_realtime(self, inst):
        if inst.realtime:
            inst.realtime = False
            self._background(lambda: self._rpc.leave_webxdc_realtime(inst.acc, inst.msg_id))

    # ------------------------------------------------------------------ importFiles / sendToChat

    @Slot(str, int, "QVariantList")
    def filesChosen(self, key, request_id, urls):
        inst = self._instances.get(key)
        if not inst:
            return
        files = []
        for url in urls:
            path = local_path(url)
            try:
                with open(path, "rb") as f:
                    data = base64.b64encode(f.read()).decode()
            except OSError as e:
                self._backend.notice.emit(error_text(e))
                continue
            files.append(
                {
                    "name": os.path.basename(path),
                    "type": mimetypes.guess_type(path)[0] or "application/octet-stream",
                    "data": data,
                }
            )
        inst.bridge.filesImported.emit(request_id, json.dumps(files))

    def _request_share(self, inst, data):
        # Comes from the app: it can call the bridge directly, bypassing webxdc.js.
        try:
            share = json.loads(data)
        except ValueError:
            return "invalid data"
        if not isinstance(share, dict):
            return "invalid data"
        text = share.get("text") or ""
        if not isinstance(text, str):
            return "text must be a string"
        file = share.get("file") or None
        if file is not None:
            if not isinstance(file, dict):
                return "invalid file"
            name, data64 = file.get("name"), file.get("data") or ""
            if not isinstance(name, str) or not name.strip():
                return "file name is missing"
            if not isinstance(data64, str):
                return "file data is not base64"
            try:
                file = {"name": name, "bytes": base64.b64decode(data64)}
            except ValueError:
                return "file data is not base64"
        if not file and not text.strip():
            return "nothing to send"
        self._shares[inst.key] = {"text": text, "file": file}
        if inst.acc != self._backend._acc:
            self._backend.selectAccount(inst.acc)
        self.shareRequested.emit(inst.key)
        return ""

    @Slot(str, int)
    def shareTo(self, key, chat_id):
        """The user picked a chat for webxdc.sendToChat(): put it into that chat's draft."""
        share = self._shares.pop(key, None)
        inst = self._instances.get(key)
        if not share or not inst or not chat_id:
            return
        file = share["file"]
        tmp = None
        try:
            path = name = view_type = None
            if file:
                tmp = tempfile.mkdtemp(prefix="deltacat-share-")
                name = os.path.basename(file["name"]) or "file"
                path = os.path.join(tmp, name)
                with open(path, "wb") as f:
                    f.write(file["bytes"])
                view_type = view_type_for(name)
            text, quote = self._draft_text(inst.acc, chat_id)
            self._rpc.misc_set_draft(inst.acc, chat_id, share["text"] or text, path, name, quote, view_type)
        except Exception as e:
            self._backend.notice.emit(error_text(e))
            return
        finally:
            if tmp:
                shutil.rmtree(tmp, ignore_errors=True)
        self._backend.openChat(chat_id)
        self._backend.reloadDraft()

    def _draft_text(self, acc, chat_id):
        """Text and quoted message of a chat's draft (incl. what is typed in the composer
        right now), kept when an app puts something into the draft."""
        backend = self._backend
        if acc == backend._acc and chat_id == backend._chat:
            backend.save_draft()
        try:
            draft = self._rpc.get_draft(acc, chat_id) or {}
        except Exception:
            logging.exception("loading the draft failed")
            return None, None
        return draft.get("text") or None, (draft.get("quote") or {}).get("messageId") or None

    @Slot(str)
    def shareCancelled(self, key):
        self._shares.pop(key, None)

    # ------------------------------------------------------------------ core events

    def on_event(self, acc, kind, ev):
        msg_id = ev.get("msgId")
        key = f"acc{acc}-msg{msg_id}"
        inst = self._instances.get(key)
        if kind == "IncomingWebxdcNotify":
            self._notify(acc, ev)
        elif inst is None:
            return
        elif kind == "WebxdcStatusUpdate":
            inst.bridge.updatesAvailable.emit()
        elif kind == "WebxdcRealtimeData":
            if inst.realtime:
                inst.bridge.realtimeData.emit(base64.b64encode(bytes(ev.get("data") or [])).decode())
        elif kind == "WebxdcInstanceDeleted":
            self.close(key)

    def _notify(self, acc, ev):
        backend = self._backend
        msg_id = ev.get("msgId")
        if not backend._settings.notificationsEnabled or f"acc{acc}-msg{msg_id}" in self._active:
            return
        rpc = self._rpc
        try:
            chat = rpc.get_basic_chat_info(acc, ev.get("chatId"))
            # Addressed to you: a mention, which also notifies in muted groups.
            if backend.stays_silent(chat, True):
                return
            m = rpc.get_message(acc, msg_id)
            info = rpc.get_webxdc_info(acc, msg_id)
        except Exception:
            return
        name = info.get("name") or "App"
        title = f"{name} – {chat.get('name', '')}" if chat.get("name") else name
        icon = icon_file(rpc, acc, msg_id, m.get("file"), info.get("icon"))
        notifications.notify(title, ev.get("text") or "", icon)


if WEBENGINE:

    class _SchemeHandler(QWebEngineUrlSchemeHandler):
        """Serves webxdc://<instance>/<path> from the instance's .xdc file."""

        def __init__(self, manager):
            super().__init__(manager)
            self._m = manager

        def requestStarted(self, job):
            url = job.requestUrl()
            inst = self._m._instances.get(url.host())
            if inst is None:
                job.fail(QWebEngineUrlRequestJob.Error.UrlNotFound)
                return
            if bytes(job.requestMethod()) not in (b"GET", b"HEAD"):
                job.fail(QWebEngineUrlRequestJob.Error.RequestDenied)
                return
            path = url.path(QUrl.ComponentFormattingOption.FullyDecoded).lstrip("/")
            if not path or path.endswith("/"):
                path += "index.html"
            if path == "webxdc.js":
                data, mime = self._m._api_js(inst), "text/javascript"
            else:
                data = inst.read(path)
                if data is None:
                    job.fail(QWebEngineUrlRequestJob.Error.UrlNotFound)
                    return
                mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
            if mime.startswith("text/") or mime in ("application/javascript", "application/json"):
                mime += ";charset=utf-8"
            # A QMultiMap: each key maps to a list of values.
            job.setAdditionalResponseHeaders(
                {QByteArray(b"Content-Security-Policy"): [QByteArray(CSP.encode())]}
            )
            buf = QBuffer(job)
            buf.setData(QByteArray(data))
            buf.open(QIODevice.OpenModeFlag.ReadOnly)
            job.reply(QByteArray(mime.encode()), buf)

    class _Interceptor(QWebEngineUrlRequestInterceptor):
        """Blocks everything but the app's own files, data: and blob:."""

        def interceptRequest(self, info):
            url = info.requestUrl()
            scheme = url.scheme()
            if scheme in ("data", "blob"):
                return
            if scheme == "webxdc":
                first = info.firstPartyUrl()
                if first.isEmpty() or (first.scheme() == "webxdc" and first.host() == url.host()):
                    return
            info.block(True)
