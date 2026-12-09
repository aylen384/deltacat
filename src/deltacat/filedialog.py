"""File dialogs through QFileDialog (the platform theme's or Qt's own), for QML as `NativeFileDialog`."""

import os

from PySide6.QtCore import Property, QMimeDatabase, QObject, QSettings, QSize, Qt, QUrl, Signal, Slot
from PySide6.QtGui import QColor, QGuiApplication, QImageReader, QPalette, QPixmap
from PySide6.QtWidgets import QFileDialog, QGridLayout, QLabel

_last_dir = os.path.expanduser("~")
PREVIEW_SIZE = 240
SIZE_KEY = "ui/fileDialogSize"
DEFAULT_SIZE = QSize(820, 520)


def dialog_size(dlg, parent):
    """The size the user resized the dialog to, else a moderate one; within the screen."""
    size = QSettings().value(SIZE_KEY, None)
    if not isinstance(size, QSize) or size.isEmpty():
        size = DEFAULT_SIZE.expandedTo(dlg.sizeHint())
    screen = parent.screen() if parent is not None else QGuiApplication.primaryScreen()
    return size.boundedTo(screen.availableSize()) if screen else size


def palette(colors):
    """A widget palette from the theme's colors (see NFileDialog.qml)."""
    c = {k: QColor(v) for k, v in colors.items()}
    R, Disabled = QPalette.ColorRole, QPalette.ColorGroup.Disabled
    pal = QPalette()
    for role, name in (
        (R.Window, "window"),
        (R.WindowText, "text"),
        (R.Base, "base"),
        (R.AlternateBase, "alternateBase"),
        (R.Text, "text"),
        (R.Button, "button"),
        (R.ButtonText, "text"),
        (R.BrightText, "text"),
        (R.Highlight, "highlight"),
        (R.HighlightedText, "highlightedText"),
        (R.PlaceholderText, "disabled"),
        (R.ToolTipBase, "base"),
        (R.ToolTipText, "text"),
        (R.Link, "highlight"),
        (R.Light, "button"),
        (R.Midlight, "button"),
        (R.Mid, "separator"),
        (R.Dark, "base"),
        (R.Shadow, "base"),
    ):
        pal.setColor(role, c[name])
    for role in (R.WindowText, R.Text, R.ButtonText):
        pal.setColor(Disabled, role, c["disabled"])
    return pal


def add_preview(dlg, layout):
    """Show the selected image next to the file list of a (widget based) QFileDialog;
    hidden while no image is selected."""
    label = QLabel(dlg)
    label.setFixedSize(PREVIEW_SIZE, PREVIEW_SIZE)
    label.setAlignment(Qt.AlignmentFlag.AlignCenter)
    label.hide()

    def show(image=None):
        if image is None or image.isNull():
            label.hide()
            label.clear()
        else:
            label.setPixmap(QPixmap.fromImage(image))
            label.show()

    def update(path):
        reader = QImageReader(path)
        reader.setAutoTransform(True)
        size = reader.size() if os.path.isfile(path) and reader.canRead() else QSize()
        if size.isEmpty():
            return show()
        # Decode only at preview size: fast even for large photos.
        if size.width() > PREVIEW_SIZE or size.height() > PREVIEW_SIZE:
            reader.setScaledSize(size.scaled(PREVIEW_SIZE, PREVIEW_SIZE, Qt.AspectRatioMode.KeepAspectRatio))
        show(reader.read())

    dlg.currentChanged.connect(update)
    # Next to the file list (row 1, which spans the dialog's three columns).
    layout.addWidget(label, 1, 3)


class NativeFileDialog(QObject):
    accepted = Signal("QVariantList")
    rejected = Signal()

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
        self._colors = {}
        self._dialog = None

    def _set(self, attr, value):
        if getattr(self, attr) != value:
            setattr(self, attr, value)
            self.settingsChanged.emit()

    def _prop(type_, attr, convert=lambda v: v, notify=settingsChanged):
        return Property(type_, lambda s: getattr(s, attr), lambda s, v: s._set(attr, convert(v)), notify=notify)

    title = _prop(str, "_title")
    acceptLabel = _prop(str, "_accept_label")
    multiple = _prop(bool, "_multiple")
    saveMode = _prop(bool, "_save")
    currentName = _prop(str, "_current_name")
    directory = _prop(bool, "_directory")
    nameFilters = _prop("QStringList", "_name_filters", list)
    # Theme colors for the dialog (see palette()); empty for the desktop's own.
    colors = _prop("QVariantMap", "_colors", dict)
    del _prop

    @Slot("QStringList", result="QStringList")
    def patterns(self, types):
        """HTML accept / webxdc filter entries (".png", "image/png", "image/*") -> glob patterns."""
        db = QMimeDatabase()
        result = []
        for t in types:
            t = t.strip().lower()
            if not t:
                continue
            if t.startswith("."):
                globs = ["*" + t]
            elif t.endswith("/*"):
                globs = [g for m in db.allMimeTypes() if m.name().startswith(t[:-1]) for g in m.globPatterns()]
            else:
                mime = db.mimeTypeForName(t)
                globs = mime.globPatterns() if mime.isValid() else []
            result += [g for g in globs if g not in result]
        return result

    @Slot()
    def open(self):
        if self._dialog is not None:
            self._dialog.raise_()
            return
        dlg = QFileDialog(None, self._title, _last_dir)
        if self._save:
            dlg.setAcceptMode(QFileDialog.AcceptMode.AcceptSave)
            dlg.setFileMode(QFileDialog.FileMode.AnyFile)
            if self._current_name:
                dlg.selectFile(self._current_name)
        elif self._directory:
            dlg.setFileMode(QFileDialog.FileMode.Directory)
            dlg.setOption(QFileDialog.Option.ShowDirsOnly)
        else:
            dlg.setFileMode(QFileDialog.FileMode.ExistingFiles if self._multiple else QFileDialog.FileMode.ExistingFile)
        if self._name_filters and not self._directory:
            dlg.setNameFilters(self._name_filters)
        if self._accept_label:
            dlg.setLabelText(QFileDialog.DialogLabel.Accept, self._accept_label)
        # Qt's own dialog (the platform's has a layout only once shown, if at all): add a preview.
        layout = dlg.layout()
        if not self._save and not self._directory and isinstance(layout, QGridLayout):
            add_preview(dlg, layout)

        if self._colors:
            dlg.setPalette(palette(self._colors))
        # QML windows aren't widgets: attach the dialog to the active window by hand.
        parent = QGuiApplication.focusWindow()
        if parent is not None:
            dlg.winId()
            dlg.windowHandle().setTransientParent(parent)
        dlg.setWindowModality(Qt.WindowModality.WindowModal)
        size = dialog_size(dlg, parent)
        dlg.resize(size)

        def done(result):
            global _last_dir
            self._dialog = None
            # Remembered only once resized by the user.
            if dlg.size() != size:
                QSettings().setValue(SIZE_KEY, dlg.size())
            urls = [u.toString() for u in dlg.selectedUrls()] if result == QFileDialog.DialogCode.Accepted.value else []
            dlg.deleteLater()
            if urls:
                path = QUrl(urls[0]).toLocalFile()
                _last_dir = path if self._directory else os.path.dirname(path) or _last_dir
                self.accepted.emit(urls)
            else:
                self.rejected.emit()

        dlg.finished.connect(done)
        self._dialog = dlg
        dlg.show()
