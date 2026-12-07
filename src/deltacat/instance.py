"""Single running instance per accounts folder.

A second `deltacat <link>` (e.g. from clicking an invite link in the browser) doesn't
start another app – the accounts folder is locked anyway – but hands the link to the
running one and exits.
"""

import hashlib
import json
import os

from PySide6.QtCore import QObject, Signal
from PySide6.QtNetwork import QLocalServer, QLocalSocket


def server_name(accounts_dir):
    digest = hashlib.sha1(os.path.abspath(accounts_dir).encode()).hexdigest()[:12]
    return f"deltacat-{os.getuid()}-{digest}"


def forward_to_running(accounts_dir, url):
    """Send `url` (or just "show yourself") to a running instance. True if one received it."""
    sock = QLocalSocket()
    sock.connectToServer(server_name(accounts_dir))
    if not sock.waitForConnected(500):
        return False
    sock.write((json.dumps({"url": url or ""}) + "\n").encode())
    sock.flush()
    sock.waitForBytesWritten(1000)
    sock.disconnectFromServer()
    return True


class InstanceServer(QObject):
    """Receives links from later `deltacat <link>` calls."""

    activated = Signal(str)  # url, or "" to just bring the window to the front

    def __init__(self, accounts_dir, parent=None):
        super().__init__(parent)
        self._server = QLocalServer(self)
        # Only this user may hand links to the running app.
        self._server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        name = server_name(accounts_dir)
        if not self._server.listen(name):
            # Left over from a crashed instance.
            QLocalServer.removeServer(name)
            self._server.listen(name)
        self._server.newConnection.connect(self._on_connection)

    def _on_connection(self):
        while self._server.hasPendingConnections():
            sock = self._server.nextPendingConnection()
            sock.readyRead.connect(lambda s=sock: self._read(s))
            sock.disconnected.connect(sock.deleteLater)

    def _read(self, sock):
        while sock.canReadLine():
            try:
                msg = json.loads(bytes(sock.readLine()).decode())
            except ValueError:
                continue
            if isinstance(msg, dict) and isinstance(msg.get("url", ""), str):
                self.activated.emit(msg.get("url", ""))
