"""Voice and video calls (1:1), signalled through Delta Chat core.

The media part is WebRTC in a QtWebEngine page (call/call.html); this module passes the
SDP offer/answer between that page and core (`place_outgoing_call`,
`accept_incoming_call`, `end_call` and the call events).
"""

import base64
import json
import logging
import mimetypes
import os

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot

from . import sounds
from .util import error_text

HERE = os.path.dirname(os.path.abspath(__file__))
CALL_PAGE = os.path.join(HERE, "call", "call.html")

try:
    from PySide6 import QtWebEngineQuick  # noqa: F401

    WEBENGINE = True
except ImportError:
    WEBENGINE = False


def _data_url(path):
    if not path or not os.path.exists(path):
        return ""
    mime = mimetypes.guess_type(path)[0] or "image/png"
    with open(path, "rb") as f:
        return f"data:{mime};base64," + base64.b64encode(f.read()).decode()


def _ev(ev, key):
    """Call events use snake_case keys in this core version; accept camelCase too."""
    camel = "".join(w.capitalize() if i else w for i, w in enumerate(key.split("_")))
    return ev.get(key, ev.get(camel))


class Calls(QObject):
    """One call at a time. QML shows CallWindow while `active` and talks to the page."""

    changed = Signal()
    # JavaScript to run in the call page (QML forwards it to the WebEngineView).
    runScript = Signal(str)
    asyncDone = Signal(object, object)

    def __init__(self, backend):
        super().__init__(backend)
        self._backend = backend
        self._call = {}
        self.asyncDone.connect(lambda cb, res: cb and cb(res))

    @property
    def _rpc(self):
        return self._backend._rpc

    available = Property(bool, lambda s: WEBENGINE, constant=True)
    pageUrl = Property(str, lambda s: QUrl.fromLocalFile(CALL_PAGE).toString(), constant=True)
    active = Property(bool, lambda s: bool(s._call), notify=changed)
    call = Property("QVariantMap", lambda s: s._call, notify=changed)
    # Lets tests and people who never want to share their mic/camera keep them off.
    mediaAllowed = Property(bool, lambda s: not os.environ.get("DELTACAT_NO_MEDIA"), constant=True)

    def _set(self, **kw):
        self._call = {**self._call, **kw}
        self.changed.emit()

    def _peer(self, acc, chat_id):
        """Name and avatar (picture, or the colored initial like in the chat list)."""
        from .avatars import avatar_file

        try:
            chat = self._rpc.get_basic_chat_info(acc, chat_id)
        except Exception:
            chat = {}
        name = chat.get("name", "")
        try:
            avatar = _data_url(avatar_file(chat.get("profileImage") or "", name, chat.get("color"), 256))
        except Exception:
            avatar = ""
        return name, avatar

    def _ice_servers(self, acc):
        try:
            return json.loads(self._rpc.ice_servers(acc) or "[]")
        except Exception:
            logging.exception("could not get ICE servers")
            return []

    # ------------------------------------------------------------------ starting

    @Slot(bool)
    def startCall(self, video):
        """Call the contact of the current 1:1 chat."""
        if self._call or not WEBENGINE:
            return
        acc, chat = self._backend._acc, self._backend._chat
        name, avatar = self._peer(acc, chat)
        self._set(
            acc=acc,
            chatId=chat,
            msgId=0,
            mode="outgoing",
            video=video,
            name=name,
            avatar=avatar,
            iceServers=self._ice_servers(acc),
            state="calling",
        )

    def _ring(self, acc, chat_id, msg_id, video, offer):
        name, avatar = self._peer(acc, chat_id)
        self._set(
            acc=acc,
            chatId=chat_id,
            msgId=msg_id,
            mode="incoming",
            video=video,
            offer=offer,
            name=name,
            avatar=avatar,
            iceServers=self._ice_servers(acc),
            state="incoming",
        )
        return name

    @Slot(int)
    def answerMessage(self, msg_id):
        """Reopen the incoming call window for a call message that is still ringing."""
        if self._call or not WEBENGINE:
            return
        acc, chat = self._backend._acc, self._backend._chat
        try:
            info = self._rpc.call_info(acc, msg_id)
        except Exception as e:
            self._backend.notice.emit(error_text(e))
            return
        if (info.get("state") or {}).get("kind") != "Alerting":
            return
        self._ring(acc, chat, msg_id, bool(info.get("hasVideo")), info.get("sdpOffer") or "")

    def on_event(self, acc, kind, ev):
        """Core events (any profile), forwarded by Backend."""
        msg_id = _ev(ev, "msg_id")
        if kind == "IncomingCall":
            if self._call or not WEBENGINE:
                return  # busy: let it ring on other devices
            chat_id = _ev(ev, "chat_id")
            video = bool(_ev(ev, "has_video"))
            name = self._ring(acc, chat_id, msg_id, video, _ev(ev, "place_call_info") or "")
            self._set(notification=self._backend.notify_call(acc, chat_id, name, video))
            if self._backend._settings.incomingCallSound:
                sounds.start_ring(sounds.INCOMING_CALL)
            return
        if not self._call or acc != self._call.get("acc") or msg_id != self._call.get("msgId"):
            return
        if kind == "OutgoingCallAccepted":
            answer = _ev(ev, "accept_call_info") or ""
            self.runScript.emit(f"dc.onAnswer({json.dumps(answer)})")
        elif kind == "IncomingCallAccepted" and not _ev(ev, "from_this_device"):
            self._finish("Answered on another device")
        elif kind == "CallEnded":
            self._finish("Call ended")

    # ------------------------------------------------------------------ page

    def _prefs(self):
        from PySide6.QtCore import QSettings

        q = QSettings()
        return {k: q.value(f"calls/{k}", "", type=str) for k in ("audioInput", "videoInput", "audioOutput")}

    def _save_prefs(self, prefs):
        from PySide6.QtCore import QSettings

        q = QSettings()
        for k in ("audioInput", "videoInput", "audioOutput"):
            if k in prefs:
                q.setValue(f"calls/{k}", prefs[k] or "")

    @Slot()
    def pageLoaded(self):
        """The call page is ready: give it the call details."""
        c = self._call
        if not c:
            return
        config = {
            "mode": c["mode"],
            "video": c["video"],
            "offer": c.get("offer", ""),
            "name": c["name"],
            "avatar": c["avatar"],
            "iceServers": c["iceServers"],
            "prefs": self._prefs(),
        }
        self.runScript.emit(f"dc.init({json.dumps(config)})")

    @Slot(str)
    def pageMessage(self, line):
        """Console lines "DCCALL {json}" from the call page."""
        if not line.startswith("DCCALL "):
            return
        try:
            msg = json.loads(line[7:])
        except ValueError:
            return
        cmd = msg.get("cmd")
        c = self._call
        if not c:
            return
        acc = c["acc"]
        if cmd == "start":
            sdp = msg.get("sdp", "")

            def placed(msg_id):
                if self._call:
                    self._set(msgId=msg_id)
                    if self._call.get("hangUpPending"):
                        self._end_in_core()

            self._async(
                lambda: self._rpc.place_outgoing_call(acc, c["chatId"], sdp, c["video"]),
                placed,
                lambda e: self._failed(acc, c["chatId"], e),
            )
        elif cmd == "accept":
            self._stop_alerting()
            sdp = msg.get("sdp", "")
            self._async(
                lambda: self._rpc.accept_incoming_call(acc, c["msgId"], sdp),
                None,
                lambda e: self._failed(acc, c["chatId"], e),
            )
        elif cmd == "prefs":
            self._save_prefs(msg.get("prefs") or {})
        elif cmd == "state":
            state = msg.get("state", "")
            self._set(state=state)
            if state == "ringing" and c.get("mode") == "outgoing":
                if self._backend._settings.outgoingCallSound:
                    sounds.start_ring(sounds.OUTGOING_CALL)
            elif state != "incoming":
                sounds.stop_ring()
        elif cmd == "end":
            self._stop_alerting()
            if c.get("mode") == "outgoing" and not c.get("msgId"):
                # Hung up before the offer was sent: end once place_outgoing_call returns.
                self._set(hangUpPending=True)
            self._end_in_core()
            self._set(ended=True)
            reason = msg.get("reason")
            if reason:
                # Ended by the page because of network trouble (or no answer).
                self._backend.notice.emit(reason)
            QTimer.singleShot(2500 if reason else 1200, self.close)

    def _stop_alerting(self):
        from . import notifications

        sounds.stop_ring()
        if self._call.get("notification"):
            notifications.close(self._call["notification"])
            self._set(notification=0)

    def _end_in_core(self):
        c = self._call
        if c and c.get("msgId"):
            acc, msg_id = c["acc"], c["msgId"]
            self._async(lambda: self._rpc.end_call(acc, msg_id))

    def _finish(self, text):
        self._stop_alerting()
        self._set(ended=True)
        self.runScript.emit(f"dc.remoteEnded({json.dumps(text)})")
        QTimer.singleShot(1500, self.close)

    def _failed(self, acc, chat_id, err):
        """Placing or accepting the call failed in core: end the call instead of hanging."""
        c = self._call
        if not c or c.get("ended") or c.get("acc") != acc or c.get("chatId") != chat_id:
            return
        text = error_text(err)
        self._backend.notice.emit(text)
        self._end_in_core()
        self._finish(text)

    @Slot()
    def close(self):
        """Close the call window (ends the call in core if it is still running)."""
        self._stop_alerting()
        if self._call and not self._call.get("ended"):
            self._end_in_core()
        self._call = {}
        self.changed.emit()

    def _async(self, fn, on_done=None, on_error=None):
        import threading

        def run():
            try:
                res = fn()
            except Exception as e:
                logging.warning("call: %s", error_text(e))
                self.asyncDone.emit(on_error or (lambda err: self._backend.notice.emit(error_text(err))), e)
            else:
                self.asyncDone.emit(on_done, res)

        threading.Thread(target=run, daemon=True).start()
