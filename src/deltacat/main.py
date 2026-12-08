import argparse
import os
import signal
import sys
from urllib.parse import unquote

from PySide6.QtCore import QElapsedTimer, QEventLoop, QLoggingCategory, QRectF, QTimer, qInstallMessageHandler
from PySide6.QtGui import QColor, QIcon, QPainter
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtSvg import QSvgRenderer
from PySide6.QtWidgets import QApplication, QSystemTrayIcon

from .links import is_link
from .avatars import circle_image
from .backend import Backend
from .filedialog import NativeFileDialog
from .qr import QrScanner
from .qrimage import ImageProvider, QrProvider
from .tray import LOGO, Tray, raise_window
from .util import antialiased_painter, data_dirs, transparent_image
from .webxdc import register_scheme as register_webxdc_scheme
from .webxdc import set_color_scheme as set_webxdc_color_scheme
from .instance import InstanceServer, forward_to_running

HERE = os.path.dirname(os.path.abspath(__file__))
ICON_DIR = os.path.join(HERE, "icons")
DEFAULT_ACCOUNTS_DIR = os.path.join(data_dirs()[0], "deltacat", "accounts")


class AvatarProvider(ImageProvider):
    """image://avatar/<path> - the image cropped to a circle."""

    def requestImage(self, id_, size, requested):
        s = requested.width() if requested.width() > 0 else 128
        out = circle_image(unquote(id_), s)
        if not out.isNull():
            self.set_size(size, s, s)
        return out


class IconProvider(ImageProvider):
    """image://icon/<name>/<rrggbb> - a material icon in the given color."""

    def __init__(self):
        super().__init__()
        self._renderers = {}

    def _renderer(self, name):
        if name not in self._renderers:
            path = os.path.join(ICON_DIR, f"{name}.svg")
            self._renderers[name] = QSvgRenderer(path if os.path.isfile(path) else os.path.join(ICON_DIR, "help.svg"))
        return self._renderers[name]

    def requestImage(self, id_, size, requested):
        name, _, color = unquote(id_).partition("/")
        color = QColor("#" + color.lstrip("#")) if color else QColor("white")
        w = requested.width() if requested.width() > 0 else 48
        h = requested.height() if requested.height() > 0 else w
        img = transparent_image(w, h)
        painter = antialiased_painter(img)
        self._renderer(name).render(painter, QRectF(0, 0, w, h))
        painter.setCompositionMode(QPainter.CompositionMode.CompositionMode_SourceIn)
        painter.fillRect(img.rect(), color)
        painter.end()
        self.set_size(size, w, h)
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
        # Calls and webxdc use QtWebEngine: initialize it (after registering the apps'
        # URL scheme) before the app object.
        from PySide6.QtWebEngineQuick import QtWebEngineQuick

        register_webxdc_scheme()
        set_webxdc_color_scheme()
        # Hide Chromium's harmless "errors" (e.g. "DataChannel error" on every hang-up)
        # unless --log-level is set.
        flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
        if "--log-level" not in flags:
            os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = f"{flags} --log-level=3".strip()
        QtWebEngineQuick.initialize()
    except ImportError:
        pass

    QQuickStyle.setStyle("Basic")
    # Don't let FFmpeg probe hardware video devices (driver errors like "Failed to open
    # VDPAU backend"); an empty list means none.
    for var in ("QT_FFMPEG_DECODING_HW_DEVICE_TYPES", "QT_FFMPEG_ENCODING_HW_DEVICE_TYPES"):
        os.environ.setdefault(var, "")
    # FFmpeg's version banner and file info for every sound (QT_LOGGING_RULES still wins).
    QLoggingCategory.setFilterRules("qt.multimedia.ffmpeg*=false")
    # QApplication (not QGuiApplication) for the system tray icon.
    app = QApplication([sys.argv[0], *qt_args])
    # Lower-case names: settings go to ~/.config/deltacat/deltacat.conf.
    app.setApplicationName("deltacat")
    app.setOrganizationName("deltacat")
    app.setApplicationDisplayName("DeltaCat")
    # Only claim a desktop file name if one is installed; the XDG portal complains otherwise.
    if any(os.path.exists(os.path.join(d, "applications", "deltacat.desktop")) for d in data_dirs()):
        app.setDesktopFileName("deltacat")
    app.setWindowIcon(QIcon(LOGO))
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
    tray = Tray(backend, window) if QSystemTrayIcon.isSystemTrayAvailable() else None

    def activate(link):
        raise_window(window)
        if link:
            backend.openUrl(link)

    instance.activated.connect(activate)
    if url:
        QTimer.singleShot(0, lambda: backend.openUrl(url))

    app.aboutToQuit.connect(backend.shutdown)
    ret = app.exec()
    # Let images still loading finish before their items are gone, and drop the harmless
    # "QQuickPixmap: connectFinished() called when not loading" warning meanwhile.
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
    # Destroy the QML scene before the backend, or bindings spam TypeErrors on exit.
    del tray, engine, instance
    return ret
