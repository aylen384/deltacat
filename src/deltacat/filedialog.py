"""File dialogs through QFileDialog, exposed to QML as `NativeFileDialog`.

QFileDialog shows the platform theme's dialog (e.g. KDE's on Plasma) or Qt's own widget dialog.
"""

import os

from PySide6.QtCore import Property, QMimeDatabase, QObject, Qt, QUrl, Signal, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtWidgets import QFileDialog

_last_dir = os.path.expanduser("~")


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
        self._dialog = None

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
        global _last_dir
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

        # QML windows aren't widgets: attach the dialog to the active window by hand.
        parent = QGuiApplication.focusWindow()
        if parent is not None:
            dlg.winId()
            dlg.windowHandle().setTransientParent(parent)
        dlg.setWindowModality(Qt.WindowModality.WindowModal)

        def done(result):
            global _last_dir
            self._dialog = None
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
