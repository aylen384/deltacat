import argparse
import os
import signal
import sys
from urllib.parse import unquote

from PySide6.QtCore import QByteArray, QElapsedTimer, QEventLoop, QLoggingCategory, QRectF, Qt, QTimer, qInstallMessageHandler
from PySide6.QtGui import QColor, QIcon, QImage, QPainter
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType
from PySide6.QtQuick import QQuickImageProvider
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtSvg import QSvgRenderer
from PySide6.QtWidgets import QApplication, QSystemTrayIcon

from .links import is_link
from .avatars import circle_image
from .backend import Backend
from .filedialog import NativeFileDialog
from .qr import QrScanner
from .qrimage import QrProvider
from .tray import Tray
from .webxdc import register_scheme as register_webxdc_scheme
from .webxdc import set_color_scheme as set_webxdc_color_scheme
from .instance import InstanceServer, forward_to_running

HERE = os.path.dirname(os.path.abspath(__file__))
ICON_DIR = os.path.join(HERE, "icons")
DEFAULT_ACCOUNTS_DIR = os.path.join(
    os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share")), "deltacat", "accounts"
)


def _set_size(size, w, h):
    if size is not None:
        try:
            size.setWidth(w)
            size.setHeight(h)
        except AttributeError:
            pass


class AvatarProvider(QQuickImageProvider):
    """image://avatar/<path> - the image cropped to a circle."""

    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)

    def requestImage(self, id_, size, requested):
        s = requested.width() if requested.width() > 0 else 128
        out = circle_image(unquote(id_), s)
        if not out.isNull():
            _set_size(size, s, s)
        return out


class IconProvider(QQuickImageProvider):
    """image://icon/<name>/<rrggbb> - a material icon in the given color."""

    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)
        self._renderers = {}

    def _renderer(self, name):
        r = self._renderers.get(name)
        if r is None:
            path = os.path.join(ICON_DIR, f"{name}.svg")
            if not os.path.isfile(path):
                path = os.path.join(ICON_DIR, "help.svg")
            r = QSvgRenderer(path)
            self._renderers[name] = r
        return r

    def requestImage(self, id_, size, requested):
        name, _, color = unquote(id_).partition("/")
        color = QColor("#" + color.lstrip("#")) if color else QColor("white")
        w = requested.width() if requested.width() > 0 else 48
        h = requested.height() if requested.height() > 0 else w
        img = QImage(w, h, QImage.Format.Format_ARGB32_Premultiplied)
        img.fill(Qt.GlobalColor.transparent)
        painter = QPainter(img)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing)
        self._renderer(name).render(painter, QRectF(0, 0, w, h))
        painter.setCompositionMode(QPainter.CompositionMode.CompositionMode_SourceIn)
        painter.fillRect(img.rect(), color)
        painter.end()
        _set_size(size, w, h)
        return img


def main():
    parser = argparse.ArgumentParser(prog="deltacat", description="A Delta Chat client in the style of nheko")
    parser.add_argument(
        "link",
        nargs="?",
        help="a Delta Chat link to open: https://i.delta.chat/…, OPENPGP4FPR:, DCACCOUNT: or DCLOGIN:",
    )
    parser.add_argument(
        "--accounts-dir",
        default=os.environ.get("DC_ACCOUNTS_PATH", DEFAULT_ACCOUNTS_DIR),
        help=f"Delta Chat accounts folder (default: {DEFAULT_ACCOUNTS_DIR})",
    )
    args, qt_args = parser.parse_known_args()

    url = (args.link or "").strip()
    if url and not is_link(url):
        parser.error(f"not a Delta Chat link: {url} (use --accounts-dir for the accounts folder)")
    accounts_dir = args.accounts_dir

    try:
        # Calls and webxdc apps use QtWebEngine; it must be initialized before the app
        # object, and the apps' URL scheme registered before that.
        from PySide6.QtWebEngineQuick import QtWebEngineQuick

        register_webxdc_scheme()
        set_webxdc_color_scheme()
        # Chromium logs harmless "errors", e.g. for every call the other side hangs up
        # ("DataChannel error: User-Initiated Abort"). Set --log-level yourself to see them.
        flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
        if "--log-level" not in flags:
            os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = f"{flags} --log-level=3".strip()
        QtWebEngineQuick.initialize()
    except ImportError:
        pass

    QQuickStyle.setStyle("Basic")
    # QtMultimedia (sounds, QR camera) doesn't need FFmpeg's hardware video devices;
    # probing them prints driver errors such as "Failed to open VDPAU backend". An empty
    # list means none (unknown names would print a warning of their own).
    for var in ("QT_FFMPEG_DECODING_HW_DEVICE_TYPES", "QT_FFMPEG_ENCODING_HW_DEVICE_TYPES"):
        os.environ.setdefault(var, "")
    # FFmpeg's version banner and file info for every sound (QT_LOGGING_RULES still wins).
    QLoggingCategory.setFilterRules("qt.multimedia.ffmpeg*=false")
    # QApplication (not QGuiApplication) is needed for the system tray icon.
    app = QApplication([sys.argv[0], *qt_args])
    # Lower-case names: settings go to ~/.config/deltacat/deltacat.conf, like the
    # accounts (~/.local/share/deltacat) and cache (~/.cache/deltacat) folders.
    app.setApplicationName("deltacat")
    app.setOrganizationName("deltacat")
    app.setApplicationDisplayName("DeltaCat")
    # Only claim a desktop file name if one is installed; the XDG portal complains otherwise.
    data_dirs = [os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))]
    data_dirs += os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    if any(os.path.exists(os.path.join(d, "applications", "deltacat.desktop")) for d in data_dirs):
        app.setDesktopFileName("deltacat")
    app.setWindowIcon(QIcon(os.path.join(HERE, "qml", "DeltaCat", "deltacat.svg")))
    signal.signal(signal.SIGINT, lambda *_: app.quit())
    # Let the Python interpreter run regularly so Ctrl+C is handled.
    sigint_timer = QTimer(interval=250)
    sigint_timer.timeout.connect(lambda: None)
    sigint_timer.start()

    # Already running for this accounts folder? Hand over the link and quit.
    if forward_to_running(accounts_dir, url):
        return 0
    instance = InstanceServer(accounts_dir)

    os.makedirs(accounts_dir, exist_ok=True)
    backend = Backend(accounts_dir)

    qmlRegisterType(NativeFileDialog, "DeltaCat.Native", 1, 0, "NativeFileDialog")
    qmlRegisterType(QrScanner, "DeltaCat.Native", 1, 0, "QrScanner")
    engine = QQmlApplicationEngine()
    engine.addImageProvider("avatar", AvatarProvider())
    engine.addImageProvider("icon", IconProvider())
    engine.addImageProvider("qr", QrProvider())
    engine.addImportPath(os.path.join(HERE, "qml"))
    engine.rootContext().setContextProperty("Backend", backend)
    backend.webxdc.set_engine(engine)
    backend.start()
    engine.load(os.path.join(HERE, "qml", "Main.qml"))
    if not engine.rootObjects():
        backend.shutdown()
        return 1

    window = engine.rootObjects()[0]
    tray = None
    if QSystemTrayIcon.isSystemTrayAvailable():
        tray = Tray(backend, window)

    def activate(link):
        if window.visibility() in (window.Visibility.Minimized, window.Visibility.Hidden):
            window.showNormal()
        window.show()
        window.raise_()
        window.requestActivate()
        if link:
            backend.openUrl(link)

    instance.activated.connect(activate)
    if url:
        QTimer.singleShot(0, lambda: backend.openUrl(url))

    app.aboutToQuit.connect(backend.shutdown)
    ret = app.exec()
    # Images still loading in the background when the window closes would finish after
    # their items are gone ("QQuickPixmap: connectFinished() called when not loading").
    # Let them complete first, and drop that harmless warning during shutdown.
    previous_handler = qInstallMessageHandler(None)

    def shutdown_messages(mode, context, message):
        if "connectFinished() called when not loading" in message:
            return
        if previous_handler:
            previous_handler(mode, context, message)
        else:
            sys.stderr.write(message + "\n")

    qInstallMessageHandler(shutdown_messages)
    deadline = QElapsedTimer()
    deadline.start()
    while deadline.elapsed() < 150:
        app.processEvents(QEventLoop.ProcessEventsFlag.AllEvents, 20)
    # Destroy the QML scene before the backend it binds to; otherwise bindings
    # re-evaluate against a deleted Backend and spam TypeErrors on exit.
    del tray, engine, instance
    return ret

