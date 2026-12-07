import logging
import os
import shutil
import tempfile
import threading
import unicodedata

from deltachat_rpc_client import Rpc
from PySide6.QtCore import Property, QObject, Qt, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtNetwork import QNetworkInformation

from . import notifications, sounds
from .avatars import avatar_file, vcard_avatar_file
from .calls import Calls
from .links import is_link
from .models import AccountsModel, ChatsModel, MessagesModel
from .qrimage import qr_image_url
from .settings import Settings
from .durations import AudioDurations
from .thumbnails import VideoThumbnails
from .webxdc import Webxdc, icon_file, view_type_for
from .util import (
    chatlist_time,
    dialog_time,
    day_key,
    day_label,
    error_text,
    full_time,
    human_size,
    is_emoji_only,
    local_path,
    msg_time,
    rich_text,
    search_snippet,
    search_time,
)

PAGE_SIZE = 150
SELF_ID = 1
ARCHIVED_ONLY = 0x01
MULTI_USER_CHATS = ("Group", "OutBroadcast", "InBroadcast", "Mailinglist")
STATE_NAMES = {18: "pending", 20: "pending", 24: "failed", 26: "delivered", 28: "read"}
LINK_COLOR = "#38a3d8"
# Tabs of the "Apps & media" dialog and the message types they show (up to three).
MEDIA_TABS = {
    "apps": ("Webxdc", None, None),
    "gallery": ("Image", "Gif", "Video"),
    "audio": ("Audio", "Voice", None),
    "files": ("File", "Vcard", None),
}
SEARCH_LIMIT = 500

# Extra search words for popular emoji (Unicode names are often old-fashioned).
EMOJI_KEYWORDS = {
    "❤️": "red heart love",
    "😂": "lol laugh tears joy",
    "🤣": "lol rofl laugh",
    "👍": "like ok yes good",
    "👎": "dislike no bad",
    "🎉": "party tada celebrate",
    "🥳": "party celebrate",
    "🙏": "please thanks thank you pray",
    "😮": "wow surprised",
    "😢": "sad cry",
    "😭": "cry sob sad",
    "🔥": "fire lit hot",
    "💯": "hundred perfect",
    "🤔": "thinking hmm",
    "😍": "love heart eyes",
    "🥰": "love hearts",
    "😊": "smile happy blush",
    "😀": "smile happy",
    "😃": "smile happy",
    "🙂": "smile",
    "😉": "wink",
    "😎": "cool sunglasses",
    "👋": "hi hello bye wave",
    "👏": "clap applause bravo",
    "🤷": "shrug dunno",
    "🤦": "facepalm",
    "😡": "angry mad",
    "😠": "angry mad",
    "😴": "sleep tired",
    "✅": "done check yes",
    "✔️": "done check yes",
    "❌": "no wrong cross",
    "👀": "eyes look",
    "💩": "poop",
    "☕": "coffee tea",
    "🍺": "beer",
    "🍻": "beer cheers",
    "🥂": "cheers champagne",
    "🍕": "pizza",
    "🎂": "birthday cake",
    "🎁": "gift present",
    "💪": "strong muscle",
    "🤝": "handshake deal",
    "🙈": "monkey see no evil",
    "😘": "kiss",
    "😅": "sweat phew",
    "😬": "grimace awkward",
    "🤯": "mind blown",
}


def clean_login_params(params):
    """EnteredLoginParam from QML: trim strings, drop empty values, ports as ints."""
    out = {}
    for key, value in dict(params).items():
        if isinstance(value, str):
            value = value if key.lower().endswith("password") else value.strip()
            if value == "":
                continue
        if value is None:
            continue
        if key.endswith("Port"):
            try:
                value = int(value)
            except (TypeError, ValueError):
                continue
        out[key] = value
    out.setdefault("password", "")
    return out


class EventRpc(Rpc):
    """Rpc client that hands every core event to a callback instead of per-account queues."""

    def __init__(self, on_event, **kwargs):
        super().__init__(**kwargs)
        self._on_event = on_event

    def events_loop(self):
        try:
            while events := self.get_next_event_batch():
                for event in events:
                    self._on_event(event["contextId"], event["event"])
                if self.closing:
                    return
        except Exception:
            if not self.closing and self.process.poll() is None:
                logging.exception("Exception in the event loop")


class Backend(QObject):
    eventArrived = Signal(int, object)
    asyncDone = Signal(object, object)
    notice = Signal(str)
    inviteRequested = Signal("QVariantMap")
    # A Delta Chat link to open (command line / clicked in another app).
    urlRequested = Signal(str)

    accountChanged = Signal()
    chatChanged = Signal()
    selfInfoChanged = Signal()
    chatInfoChanged = Signal()
    pinnedChanged = Signal()
    replyChanged = Signal()
    loginChanged = Signal()
    startupErrorChanged = Signal()
    archivedChanged = Signal()
    connectivityChanged = Signal()
    draftChanged = Signal()
    # The draft was loaded from core (chat switched, or an app put something into it).
    draftReplaced = Signal()
    # Messages with files/apps may have changed (the "Apps & media" dialog reloads).
    mediaChanged = Signal()
    # Asks the timeline to open `chatId` and scroll to `msgId`.
    messageRequested = Signal(int, int)
    # Asks the main window to pick the chat to forward `msgId` to.
    forwardRequested = Signal(int)
    # Asks the main window to pick the chat to share the contact `contactId` with.
    shareContactRequested = Signal(int)

    def __init__(self, accounts_dir, parent=None):
        super().__init__(parent)
        self._accounts_dir = accounts_dir
        self._rpc = None
        self._acc = 0
        self._chat = 0
        self._self_info = {}
        self._chat_info = {}
        # Pinned messages of the current chat, oldest first.
        self._pinned = []
        self._reply = {}
        self._draft = {}
        # Unsent text in the composer; saved as the chat's draft when it was edited.
        self._composer_text = ""
        self._draft_dirty = False
        self._login = {"busy": False, "progress": 0, "status": "", "error": ""}
        self._startup_error = ""
        self._archived = False
        self._query = ""
        self._limit = PAGE_SIZE
        self._window_active = True
        self._connectivity = 0
        self._offline = False
        self._closing = False

        self._settings = Settings(self)
        self._calls = Calls(self)
        self._webxdc = Webxdc(self)
        self._accounts = AccountsModel(self)
        self._chats = ChatsModel(self)
        self._messages = MessagesModel(self)
        self._thumbnails = VideoThumbnails(self)
        # A new video thumbnail: show it in the chat and the media dialog.
        self._thumbnails.ready.connect(lambda *_: self._mark("messages", "media", "pinned"))
        # Audio lengths core doesn't know: show them once found out.
        self._durations = AudioDurations(self)
        self._durations.ready.connect(lambda *_: self._mark("messages"))

        self._dirty = set()
        self._flush_timer = QTimer(self, singleShot=True, interval=40)
        self._flush_timer.timeout.connect(self._flush)
        # Delays showing "Updating…" while connected, so quick fetches don't flash it.
        self._working_timer = QTimer(self, singleShot=True, interval=1000)
        self._working_timer.timeout.connect(lambda: self._rpc and self._load_connectivity(settled=True))

        self.eventArrived.connect(self._on_event)
        self.asyncDone.connect(lambda cb, res: cb and cb(res))

    # ---------------------------------------------------------------- startup

    def start(self):
        try:
            self._rpc = EventRpc(self.eventArrived.emit, accounts_dir=self._accounts_dir)
            self._rpc.start()
        except Exception as e:
            self._rpc = None
            self._startup_error = error_text(e)
            self.startupErrorChanged.emit()
            return
        try:
            ids = self._rpc.get_all_account_ids()
            if not ids:
                ids = [self._rpc.add_account()]
            selected = self._rpc.get_selected_account_id()
            self._rpc.start_io_for_all_accounts()
            self._watch_network()
            self._select_account(selected if selected in ids else ids[0])
        except Exception as e:
            logging.exception("loading the profiles failed")
            self.shutdown()
            self._startup_error = error_text(e)
            self.startupErrorChanged.emit()

    def _watch_network(self):
        # Core doesn't notice network changes by itself; it relies on maybe_network().
        if not QNetworkInformation.loadDefaultBackend():
            logging.info("no network information backend, only checking on window focus")
            return
        info = QNetworkInformation.instance()
        self._offline = info.reachability() == QNetworkInformation.Reachability.Disconnected
        info.reachabilityChanged.connect(self._on_reachability_changed)

    def _on_reachability_changed(self, reachability):
        self._offline = reachability == QNetworkInformation.Reachability.Disconnected
        self._maybe_network()
        self._mark("connectivity")

    def _maybe_network(self):
        """Make core re-check its connections now (and retry sending) instead of on its next timeout."""
        if self._closing or not self._rpc:
            return
        try:
            self._rpc.maybe_network()
        except Exception:
            logging.exception("maybe_network failed")

    def shutdown(self):
        if self._rpc and not self._closing:
            self.save_draft()
        self._closing = True
        if self._rpc:
            self._rpc.close()
            self._rpc = None

    def _async(self, fn, on_done=None, on_error=None):
        def run():
            try:
                res = fn()
            except Exception as e:
                self.asyncDone.emit(on_error or (lambda err: self.notice.emit(error_text(err))), e)
            else:
                self.asyncDone.emit(on_done, res)

        threading.Thread(target=run, daemon=True).start()

    def _call(self, fn, *args):
        """Call an RPC method, report errors to the UI and return None on failure."""
        try:
            return fn(*args)
        except Exception as e:
            self.notice.emit(error_text(e))
            return None

    # ---------------------------------------------------------------- events

    def _on_event(self, acc, ev):
        if self._closing or not self._rpc:
            return
        kind = ev.get("kind")
        chat_id = ev.get("chatId", 0)

        if kind in (
            "AccountsChanged",
            "AccountsItemChanged",
            "IncomingMsg",
            "IncomingMsgBunch",
            "MsgsNoticed",
            "MsgsChanged",
            "ChatlistItemChanged",
            "ChatModified",
        ):
            self._mark("accounts")
        if kind == "IncomingMsg":
            self._notify(acc, chat_id, ev.get("msgId"))
        if kind == "IncomingReaction":
            self._notify_reaction(acc, ev)
        if kind in ("IncomingCall", "IncomingCallAccepted", "OutgoingCallAccepted", "CallEnded"):
            self._calls.on_event(acc, kind, ev)
            # Call messages show the call state, which these events change.
            if acc == self._acc and self._chat:
                self._mark("messages")
        if kind.startswith("Webxdc") or kind == "IncomingWebxdcNotify":
            self._webxdc.on_event(acc, kind, ev)
        if acc != self._acc:
            return

        self._settings.on_event(kind, ev)

        if kind == "ImexProgress" and self._login.get("busy"):
            self._set_login(progress=ev.get("progress", 0))

        if kind == "ConfigureProgress":
            progress = ev.get("progress", 0)
            self._set_login(progress=progress, status=ev.get("comment") or self._login["status"])
            if progress == 1000:
                self._mark("self", "chats", "accounts")
        elif kind == "ConnectivityChanged":
            self._mark("connectivity")
        elif kind in ("SelfavatarChanged", "ConfigSynced", "TransportsModified"):
            self._mark("self", "accounts")

        if kind in (
            "ChatlistChanged",
            "ChatlistItemChanged",
            "ChatModified",
            "ChatDeleted",
            "ContactsChanged",
            "IncomingMsg",
            "MsgsNoticed",
            "MsgsChanged",
            "MsgRead",
            "MsgDelivered",
            "MsgFailed",
            "MsgDeleted",
            "ReactionsChanged",
        ):
            self._mark("chats")
        if kind in ("IncomingMsg", "IncomingMsgBunch", "MsgsChanged", "MsgDeleted", "ChatDeleted"):
            self._mark("media")
        # An app's summary may have changed; only reload if its message is shown.
        if kind == "WebxdcStatusUpdate" and self._messages.indexOf("msgId", ev.get("msgId")) >= 0:
            self._mark("messages")

        if self._chat and chat_id in (0, self._chat):
            if kind in (
                "MsgsChanged",
                "IncomingMsg",
                "MsgDelivered",
                "MsgRead",
                "MsgFailed",
                "MsgDeleted",
                "ReactionsChanged",
                "IncomingReaction",
                "ChatEphemeralTimerModified",
            ):
                self._mark("messages")
            if kind in ("ChatModified", "ContactsChanged"):
                self._mark("chatinfo", "messages")
            # Edits change a pinned message's summary too.
            if kind in ("PinnedMessagesChanged", "MsgsChanged", "MsgDeleted"):
                self._mark("pinned")
        if kind == "ChatDeleted" and chat_id == self._chat:
            self._draft_dirty = False
            self.selectChat(0)

    def _mark(self, *what):
        self._dirty.update(what)
        if not self._flush_timer.isActive():
            self._flush_timer.start()

    def _flush(self):
        dirty, self._dirty = self._dirty, set()
        if not self._rpc:
            return
        try:
            if "self" in dirty:
                self._load_self()
            if "connectivity" in dirty:
                self._load_connectivity()
            if "accounts" in dirty:
                self._load_accounts()
            if "chats" in dirty:
                self._load_chats()
            if "chatinfo" in dirty:
                self._load_chat_info()
            if "messages" in dirty:
                self._load_messages()
            if "pinned" in dirty:
                self._load_pinned()
            if "media" in dirty:
                self.mediaChanged.emit()
        except Exception:
            logging.exception("refresh failed")

    def notify_call(self, acc, chat_id, name, video):
        """Notification for an incoming call (the call window also opens).
        Returns the notification id, so it can be closed when the call is answered or missed."""
        if not self._settings.notificationsEnabled:
            return 0
        try:
            chat = self._rpc.get_basic_chat_info(acc, chat_id)
            icon = avatar_file(chat.get("profileImage") or "", name, chat.get("color"))
        except Exception:
            icon = ""
        return notifications.notify(
            name or "Call",
            "Incoming video call" if video else "Incoming call",
            icon,
            urgency=notifications.URGENCY_CRITICAL,
            timeout_ms=0,  # stays until we close it
            silent=True,
        )

    def stays_silent(self, chat, mention):
        """Whether `chat` is muted for a notification. Mentions (replies and reactions to
        your messages, app notifications for you) still notify in muted groups, unless
        turned off in the settings - like in the other Delta Chat apps."""
        if not chat.get("isMuted"):
            return False
        return not (mention and self._settings.mentionNotifications and chat.get("chatType") in MULTI_USER_CHATS)

    def _in_front(self, acc, chat_id):
        """Any DeltaCat window in front (the main window or an app window) and this chat open."""
        in_front = self._window_active or QGuiApplication.applicationState() == Qt.ApplicationState.ApplicationActive
        return in_front and acc == self._acc and chat_id == self._chat

    def _quotes_self(self, acc, m):
        quote = m.get("quote") or {}
        if quote.get("kind") != "WithMessage" or not quote.get("messageId"):
            return False
        try:
            return self._rpc.get_message(acc, quote["messageId"]).get("fromId") == SELF_ID
        except Exception:
            return False

    def _notify(self, acc, chat_id, msg_id):
        notify = self._settings.notificationsEnabled
        sound = self._settings.messageSound
        if not msg_id or not (notify or sound):
            return
        if self._in_front(acc, chat_id):
            return
        try:
            chat = self._rpc.get_basic_chat_info(acc, chat_id)
            m = self._rpc.get_message(acc, msg_id)
            # Calls get their own notification (see notify_call), which is closed again.
            if m.get("viewType") == "Call":
                return
            if self.stays_silent(chat, bool(chat.get("isMuted")) and self._quotes_self(acc, m)):
                return
            if not notify:
                sounds.play_message()
                return
            info = self._rpc.get_message_notification_info(acc, msg_id)
        except Exception:
            return
        body = info.get("summaryText") or ""
        if info.get("summaryPrefix"):
            body = f"{info['summaryPrefix']}: {body}"
        self._show_notification(info.get("chatName") or "New message", body, info.get("chatProfileImage"), chat, sound)

    def _notify_reaction(self, acc, ev):
        """Core only reports reactions to your own messages."""
        notify = self._settings.notificationsEnabled
        sound = self._settings.messageSound
        msg_id = ev.get("msgId")
        if not msg_id or not ev.get("reaction") or not (notify or sound):
            return
        try:
            m = self._rpc.get_message(acc, msg_id)
            chat_id = ev.get("chatId") or m.get("chatId")
            if self._in_front(acc, chat_id):
                return
            chat = self._rpc.get_basic_chat_info(acc, chat_id)
            if self.stays_silent(chat, True):
                return
            if not notify:
                sounds.play_message()
                return
            contact = self._rpc.get_contact(acc, ev.get("contactId"))
            info = self._rpc.get_message_notification_info(acc, msg_id)
        except Exception:
            return
        who = contact.get("displayName") or ""
        body = f"{who} reacted {ev['reaction']} to “{info.get('summaryText') or ''}”"
        self._show_notification(chat.get("name") or "New reaction", body, chat.get("profileImage"), chat, sound)

    def _show_notification(self, title, body, image, chat, sound):
        try:
            # Round chat avatar (or colored initial), like in the chat list.
            icon = avatar_file(image or "", title, chat.get("color"))
        except Exception:
            logging.exception("could not create notification icon")
            icon = ""
        if sound:
            sounds.play_message()
        # We play our own sounds (or none): keep the notification server quiet.
        notifications.notify(title, body, icon, silent=True)

    # ---------------------------------------------------------------- loading

    def _load_accounts(self):
        items = []
        for acc in self._rpc.get_all_account_ids():
            info = self._rpc.get_account_info(acc)
            configured = info.get("kind") == "Configured"
            addr = self._rpc.get_config(acc, "addr") or "" if configured else ""
            unread = len(self._rpc.get_fresh_msgs(acc)) if configured else 0
            items.append(
                {
                    "key": acc,
                    "accountId": acc,
                    "name": info.get("displayName") or addr or "New profile",
                    "addr": addr,
                    # Profile label ("Work", "Family"): only for you, to tell profiles apart.
                    "tag": (info.get("privateTag") or "").strip(),
                    "avatar": info.get("profileImage") or "",
                    "color": info.get("color") or LINK_COLOR,
                    "unread": unread,
                    "configured": configured,
                }
            )
        self._accounts.sync(items)

    def _load_self(self):
        acc = self._acc
        configured = self._rpc.is_configured(acc)
        info = self._rpc.get_account_info(acc)
        addr = (self._rpc.get_config(acc, "addr") or "") if configured else ""
        name = self._rpc.get_config(acc, "displayname") or ""
        self._self_info = {
            "accountId": acc,
            "configured": configured,
            "name": name or addr,
            "displayName": name,
            "addr": addr,
            "avatar": self._rpc.get_config(acc, "selfavatar") or "",
            "color": info.get("color") or LINK_COLOR,
        }
        self.selfInfoChanged.emit()

    def _load_connectivity(self, settled=False):
        value = self._rpc.get_connectivity(self._acc) if self._self_info.get("configured") else 0
        # Core only notices a lost connection after a timeout; show it right away.
        if self._offline and value:
            value = min(value, 1000)
        if 3000 <= value < 4000 and self._connectivity >= 4000 and not settled:
            if not self._working_timer.isActive():
                self._working_timer.start()
            return
        self._working_timer.stop()
        if value != self._connectivity:
            self._connectivity = value
            self.connectivityChanged.emit()

    def _load_chats(self):
        if not self._self_info.get("configured"):
            self._chats.clear()
            return
        acc = self._acc
        flags = ARCHIVED_ONLY if self._archived else 0
        entries = self._rpc.get_chatlist_entries(acc, flags, self._query or None, None)
        fetched = self._rpc.get_chatlist_items_by_entries(acc, entries) if entries else {}
        items = []
        for cid in entries:
            it = fetched.get(str(cid)) or fetched.get(cid)
            if not it:
                continue
            if it.get("kind") == "ArchiveLink":
                items.append(
                    {
                        "key": "archive",
                        "chatId": -1,
                        "isArchiveLink": True,
                        "name": "Archived chats",
                        "avatar": "",
                        "color": "#666a73",
                        "summary": "",
                        "time": "",
                        "unread": it.get("freshMessageCounter", 0),
                        "muted": False,
                        "pinned": False,
                        "isGroup": False,
                        "isContactRequest": False,
                        "msgState": "",
                    }
                )
                continue
            if it.get("kind") != "ChatListItem":
                continue
            prefix, text = it.get("summaryText1") or "", it.get("summaryText2") or ""
            items.append(
                {
                    "key": cid,
                    "chatId": cid,
                    "isArchiveLink": False,
                    "name": it.get("name", ""),
                    "avatar": it.get("avatarPath") or "",
                    "color": it.get("color") or LINK_COLOR,
                    "summary": f"{prefix}: {text}" if prefix and text else (text or prefix),
                    "time": chatlist_time(it.get("lastUpdated")),
                    "unread": it.get("freshMessageCounter", 0),
                    "muted": it.get("isMuted", False),
                    "pinned": it.get("isPinned", False),
                    "isGroup": it.get("isGroup", False),
                    "isContactRequest": it.get("isContactRequest", False),
                    "msgState": STATE_NAMES.get(it.get("summaryStatus"), ""),
                }
            )
        self._chats.sync(items)

    def _load_chat_info(self):
        if not self._chat:
            self._chat_info = {}
            self.chatInfoChanged.emit()
            return
        acc = self._acc
        try:
            chat = self._rpc.get_full_chat_by_id(acc, self._chat)
        except Exception:
            self._chat = 0
            self._chat_info = {}
            self.chatChanged.emit()
            self.chatInfoChanged.emit()
            return
        chat_type = chat.get("chatType")
        contacts = chat.get("contactIds", [])
        is_multi = chat_type in ("Group", "OutBroadcast", "InBroadcast", "Mailinglist")
        description = ""
        if chat_type in ("Group", "OutBroadcast", "InBroadcast"):
            try:
                description = self._rpc.get_chat_description(acc, self._chat) or ""
            except Exception:
                description = ""
        member_count = len([c for c in contacts if c != SELF_ID]) if chat_type == "OutBroadcast" else len(contacts)
        if chat_type == "OutBroadcast":
            members_text = f"{member_count} recipients"
        else:
            members_text = f"{member_count} members"
        if chat.get("isSelfTalk"):
            subtitle = "Messages I sent to myself"
        elif chat.get("isDeviceChat"):
            subtitle = "Locally generated messages"
        elif chat_type == "Single":
            subtitle = ""
        elif description:
            subtitle = " ".join(description.split())
        elif chat_type == "Mailinglist":
            subtitle = chat.get("mailingListAddress") or "Mailing list"
        elif chat_type == "InBroadcast":
            subtitle = "Channel"
        else:
            subtitle = members_text
        self_in = chat.get("selfInGroup", False)
        # Unencrypted ("ad hoc") groups can't be managed; see FullChat.isEncrypted.
        can_manage = chat.get("isEncrypted", False) and (
            (chat_type == "Group" and self_in) or chat_type == "OutBroadcast"
        )
        self._chat_info = {
            "chatId": self._chat,
            "name": chat.get("name", ""),
            "subtitle": subtitle,
            "description": description,
            "membersText": members_text,
            "avatar": chat.get("profileImage") or "",
            "color": chat.get("color") or LINK_COLOR,
            "type": chat_type,
            "isGroup": chat_type == "Group",
            "isMulti": is_multi,
            "canManage": can_manage,
            "isEncrypted": chat.get("isEncrypted", False),
            "isContactRequest": chat.get("isContactRequest", False),
            "canSend": chat.get("canSend", False),
            "isMuted": chat.get("isMuted", False),
            "isPinned": chat.get("pinned", False),
            "isArchived": chat.get("archived", False),
            "isSelfTalk": chat.get("isSelfTalk", False),
            "isDeviceChat": chat.get("isDeviceChat", False),
            "selfInGroup": self_in,
            "contactId": contacts[0] if chat_type == "Single" and contacts and not chat.get("isSelfTalk") and not chat.get("isDeviceChat") else 0,
        }
        self.chatInfoChanged.emit()

    def _load_messages(self):
        if not self._chat:
            self._messages.clear()
            self._messages.set_has_more(False)
            return
        acc, chat = self._acc, self._chat
        ids = self._rpc.get_message_ids(acc, chat, False, False)
        window = ids[-self._limit :]
        fetched = self._rpc.get_messages(acc, window) if window else {}
        self_name = self._self_info.get("name") or "Me"
        self_avatar = self._self_info.get("avatar") or ""

        items = []
        prev = None
        fresh = []
        for mid in window:
            m = fetched.get(str(mid)) or fetched.get(mid)
            if not m or m.get("kind") != "message":
                continue
            ts = m.get("timestamp", 0)
            from_id = m.get("fromId", 0)
            outgoing = from_id == SELF_ID
            is_info = bool(m.get("isInfo")) or from_id == 2
            sender = m.get("sender") or {}
            override = m.get("overrideSenderName")
            if outgoing:
                name, avatar = self_name, self_avatar
            else:
                name = f"~{override}" if override else sender.get("displayName", "")
                avatar = "" if override else sender.get("profileImage") or ""
            new_day = prev is None or day_key(prev["timestamp"]) != day_key(ts)
            show_header = not is_info and (
                new_day
                or prev.get("isInfo")
                or prev.get("fromId") != from_id
                or prev.get("overrideSenderName") != override
                or ts - prev.get("timestamp", 0) > 300
            )
            quote = m.get("quote") or {}
            quote_sender = quote.get("authorDisplayName") or ""
            quoted = fetched.get(str(quote.get("messageId"))) if quote.get("messageId") else None
            if quoted and quoted.get("fromId") == SELF_ID:
                quote_sender = self_name
            reactions = (m.get("reactions") or {}).get("reactions") or []
            text = m.get("text") or ""
            view_type = m.get("viewType", "Text")
            file = m.get("file") or ""
            app = self._webxdc_item(mid, file) if view_type == "Webxdc" else {}
            thumb, thumb_w, thumb_h = self._thumbnails.get(file) if view_type == "Video" else ("", 0, 0)
            call = {}
            if view_type == "Call":
                try:
                    call = self._rpc.call_info(acc, mid) or {}
                except Exception:
                    logging.debug("call_info failed for %s", mid, exc_info=True)
            call_state = call.get("state") or {}
            vcard = (m.get("vcardContact") or {}) if view_type == "Vcard" else {}
            if m.get("state") == 10 and not outgoing:
                fresh.append(mid)
            items.append(
                {
                    "key": mid,
                    "msgId": mid,
                    "isInfo": is_info,
                    # Call messages are drawn as a call card instead of core's text.
                    "text": "" if view_type == "Call" else rich_text(text, LINK_COLOR),
                    "plainText": text,
                    "emojiOnly": view_type == "Text" and is_emoji_only(text),
                    "senderId": from_id,
                    "senderName": name,
                    "senderColor": sender.get("color") or LINK_COLOR,
                    "senderAvatar": avatar,
                    "outgoing": outgoing,
                    "time": msg_time(ts),
                    "fullTime": full_time(ts),
                    "daySeparator": day_label(ts) if new_day else "",
                    "showHeader": show_header,
                    "viewType": view_type,
                    "file": QUrl.fromLocalFile(file).toString() if file else "",
                    "fileName": m.get("fileName") or "",
                    "fileSize": human_size(m.get("fileBytes")),
                    "duration": m.get("duration")
                    or (self._durations.get(file) if view_type in ("Audio", "Voice") else 0),
                    "imgWidth": m.get("dimensionsWidth") or thumb_w,
                    "imgHeight": m.get("dimensionsHeight") or thumb_h,
                    "thumbnail": QUrl.fromLocalFile(thumb).toString() if thumb else "",
                    "quoteText": quote.get("text") or "",
                    "quoteSender": quote_sender,
                    "quoteColor": quote.get("authorDisplayColor") or LINK_COLOR,
                    "quoteMsgId": quote.get("messageId") or 0,
                    "deliveryState": STATE_NAMES.get(m.get("state"), "") if outgoing else "",
                    "error": m.get("error") or "",
                    "reactions": [
                        {"emoji": r["emoji"], "count": r["count"], "mine": r.get("isFromSelf", False)}
                        for r in reactions
                    ],
                    "edited": bool(m.get("isEdited")),
                    "forwarded": bool(m.get("isForwarded")),
                    "downloadAvailable": m.get("downloadState") == "Available",
                    "canEdit": outgoing and view_type == "Text" and not is_info and not m.get("isForwarded"),
                    "callVideo": bool(call.get("hasVideo")),
                    "callState": (call_state.get("kind") or "").lower(),
                    "callDuration": call_state.get("duration") or 0,
                    "webxdcName": app.get("name", ""),
                    "webxdcIcon": app.get("icon", ""),
                    "webxdcSummary": app.get("summary", ""),
                    # Info message posted by an app; clicking it opens the app.
                    "webxdcInfo": m.get("systemMessageType") == "WebxdcInfoMessage" and bool(m.get("parentId")),
                    # Shared contact (vCard): shown as a contact card to start a chat from.
                    "vcardName": vcard.get("displayName") or "",
                    "vcardAddr": vcard.get("addr") or "",
                    "vcardColor": vcard.get("color") or LINK_COLOR,
                    "vcardAvatar": vcard_avatar_file(vcard.get("profileImage")),
                    "pinned": bool(m.get("isPinned")),
                    # Core refuses to pin info messages and messages that failed to send.
                    "canPin": not is_info and m.get("state") not in (19, 24),
                    # "… pinned a message": clicking it shows that message.
                    "pinTargetId": (m.get("parentId") or 0)
                    if m.get("systemMessageType") in ("MessagePinned", "MessageUnpinned")
                    else 0,
                }
            )
            prev = m
        items.reverse()
        self._messages.set_has_more(len(ids) > len(window))
        self._messages.sync(items)
        if self._window_active:
            self._mark_seen(fresh)

    def _load_pinned(self):
        pinned = []
        if self._chat:
            acc = self._acc
            try:
                ids = self._rpc.get_pinned_messages(acc, self._chat)
                fetched = self._rpc.get_messages(acc, ids) if ids else {}
            except Exception:
                logging.exception("loading the pinned messages failed")
                ids, fetched = [], {}
            for mid in ids:
                m = fetched.get(str(mid)) or fetched.get(mid)
                if not m or m.get("kind") != "message":
                    continue
                view_type = m.get("viewType", "Text")
                file = m.get("file") or ""
                thumb = ""
                if view_type in ("Image", "Gif", "Sticker") and file:
                    thumb = QUrl.fromLocalFile(file).toString()
                elif view_type == "Video" and file:
                    thumb = self._video_thumbnail(file)
                app = self._webxdc_item(mid, file) if view_type == "Webxdc" else {}
                # The type emoji is left out where a picture or the app's icon shows the type.
                shows_type = bool(thumb) or view_type == "Webxdc"
                try:
                    summary = self._rpc.get_message_summary_text(acc, mid, True, not shows_type, 200)
                except Exception:
                    summary = m.get("text") or m.get("fileName") or view_type
                if view_type == "Webxdc":
                    summary = app.get("name") or summary
                outgoing = m.get("fromId") == SELF_ID
                sender = m.get("sender") or {}
                override = m.get("overrideSenderName")
                if outgoing:
                    name = self._self_info.get("name") or "Me"
                else:
                    name = f"~{override}" if override else sender.get("displayName", "")
                pinned.append(
                    {
                        "msgId": mid,
                        "viewType": view_type,
                        "summary": summary,
                        "senderName": name,
                        "senderColor": sender.get("color") or LINK_COLOR,
                        "thumbnail": thumb,
                        "webxdcIcon": app.get("icon", ""),
                    }
                )
        if pinned != self._pinned:
            self._pinned = pinned
            self.pinnedChanged.emit()

    @Slot(int, bool)
    def setPinned(self, msg_id, pinned):
        """Pin or unpin a message for everyone in the chat."""
        self._call(self._rpc.set_pinned_message_state, self._acc, msg_id, pinned)
        self._mark("pinned", "messages")

    def _video_thumbnail(self, file):
        """file: URL of a video's thumbnail; "" while it is made (or if it can't be)."""
        thumb = self._thumbnails.get(file)[0]
        return QUrl.fromLocalFile(thumb).toString() if thumb else ""

    def _webxdc_item(self, msg_id, file, acc=None):
        """Name, icon (file URL), summary and document of the app in a message."""
        acc = acc or self._acc
        try:
            info = self._rpc.get_webxdc_info(acc, msg_id)
        except Exception:
            return {"name": os.path.basename(file) if file else "App", "icon": "", "summary": "", "document": ""}
        icon = icon_file(self._rpc, acc, msg_id, file, info.get("icon"))
        return {
            "name": info.get("name") or "App",
            "icon": QUrl.fromLocalFile(icon).toString() if icon else "",
            "summary": info.get("summary") or "",
            "document": info.get("document") or "",
        }

    def _load_draft(self):
        draft = None
        if self._chat:
            try:
                draft = self._rpc.get_draft(self._acc, self._chat)
            except Exception:
                logging.exception("loading the draft failed")
        draft = draft or {}
        file = draft.get("file") or ""
        self._draft = (
            {
                "text": draft.get("text") or "",
                "file": file,
                "fileUrl": QUrl.fromLocalFile(file).toString() if file else "",
                "fileName": draft.get("fileName") or (os.path.basename(file) if file else ""),
                "fileSize": human_size(draft.get("fileBytes")) if file else "",
                "viewType": draft.get("viewType") or "File",
            }
            if draft
            else {}
        )
        # The composer shows the draft's text (draftReplaced); it is saved again only if edited.
        self._composer_text = self._draft.get("text", "")
        self._draft_dirty = False
        if not self._reply.get("editId"):
            quote = draft.get("quote") or {}
            quote_text = quote.get("text") or ""
            reply = (
                {
                    "msgId": quote["messageId"],
                    "sender": quote.get("authorDisplayName") or "",
                    "color": quote.get("authorDisplayColor") or LINK_COLOR,
                    "text": quote_text.replace("\n", " ")[:200],
                    "fullText": quote_text,
                }
                if quote.get("messageId")
                else {}
            )
            if reply != self._reply:
                self._reply = reply
                self.replyChanged.emit()
        self.draftChanged.emit()
        self.draftReplaced.emit()

    def save_draft(self):
        """Store the composer's unsent text (with the reply and the attached file) as the
        current chat's draft in core, if it was edited since the draft was loaded."""
        if not self._draft_dirty:
            return
        self._draft_dirty = False
        if not self._rpc or not self._chat or self._reply.get("editId"):
            return
        text = self._composer_text if self._composer_text.strip() else None
        file = self._draft.get("file") or None
        quote = self._reply.get("msgId") or None
        try:
            if text or file or quote:
                self._rpc.misc_set_draft(
                    self._acc,
                    self._chat,
                    text,
                    file,
                    (self._draft.get("fileName") or None) if file else None,
                    quote,
                    (self._draft.get("viewType") or None) if file else None,
                )
            else:
                self._rpc.remove_draft(self._acc, self._chat)
        except Exception:
            logging.exception("saving the draft failed")

    @Slot(str)
    def setComposerText(self, text):
        """The composer's text, kept so it can be saved as draft (see save_draft())."""
        # While editing a message, the composer holds that message's text, not the draft.
        if not self._chat or self._reply.get("editId") or text == self._composer_text:
            return
        self._composer_text = text
        self._draft_dirty = True

    def _mark_seen(self, fresh=None):
        if not self._chat:
            return
        try:
            if fresh:
                self._rpc.markseen_msgs(self._acc, fresh)
            self._rpc.marknoticed_chat(self._acc, self._chat)
        except Exception:
            logging.exception("marking messages seen failed")

    def _select_account(self, acc):
        self.save_draft()
        self._acc = acc
        self._chat = 0
        self._archived = False
        self._query = ""
        self._reply = {}
        self._draft = {}
        self._composer_text = ""
        self._draft_dirty = False
        self._rpc.select_account(acc)
        self._load_self()
        self._set_login(busy=False, progress=0, status="", error="")
        self.accountChanged.emit()
        self.chatChanged.emit()
        self.archivedChanged.emit()
        self.replyChanged.emit()
        self.draftChanged.emit()
        self.draftReplaced.emit()
        self._load_connectivity()
        self._load_accounts()
        self._load_chats()
        self._load_chat_info()
        self._load_messages()
        self._load_pinned()

    def _set_login(self, **kwargs):
        self._login = {**self._login, **kwargs}
        self.loginChanged.emit()

    # ---------------------------------------------------------------- properties

    accounts = Property(QObject, lambda self: self._accounts, constant=True)
    settings = Property(QObject, lambda self: self._settings, constant=True)
    calls = Property(QObject, lambda self: self._calls, constant=True)
    webxdc = Property(QObject, lambda self: self._webxdc, constant=True)
    chats = Property(QObject, lambda self: self._chats, constant=True)
    messages = Property(QObject, lambda self: self._messages, constant=True)
    currentAccountId = Property(int, lambda self: self._acc, notify=accountChanged)
    currentChatId = Property(int, lambda self: self._chat, notify=chatChanged)
    selfInfo = Property("QVariantMap", lambda self: self._self_info, notify=selfInfoChanged)
    chatInfo = Property("QVariantMap", lambda self: self._chat_info, notify=chatInfoChanged)
    pinnedMessages = Property("QVariantList", lambda self: self._pinned, notify=pinnedChanged)
    reply = Property("QVariantMap", lambda self: self._reply, notify=replyChanged)
    draft = Property("QVariantMap", lambda self: self._draft, notify=draftChanged)
    login = Property("QVariantMap", lambda self: self._login, notify=loginChanged)
    startupError = Property(str, lambda self: self._startup_error, notify=startupErrorChanged)
    showArchived = Property(bool, lambda self: self._archived, notify=archivedChanged)
    connectivity = Property(int, lambda self: self._connectivity, notify=connectivityChanged)
    accountsDir = Property(str, lambda self: os.path.abspath(self._accounts_dir), constant=True)

    # ---------------------------------------------------------------- navigation

    @Slot(int)
    def selectAccount(self, acc):
        if acc != self._acc:
            self._select_account(acc)

    @Slot(int)
    def selectChat(self, chat_id):
        if chat_id == -1:
            self.setShowArchived(True)
            return
        if chat_id == self._chat:
            return
        self.save_draft()
        self._chat = chat_id
        self._limit = PAGE_SIZE
        self._reply = {}
        self._composer_text = ""
        self._draft_dirty = False
        self.replyChanged.emit()
        self.chatChanged.emit()
        self._load_chat_info()
        self._load_messages()
        self._load_pinned()
        self._load_draft()

    @Slot(int)
    def selectAdjacentChat(self, step):
        """Select the chat `step` rows above (negative) or below the current one in the chat list."""
        ids = [it["chatId"] for it in self._chats._items if not it["isArchiveLink"]]
        if not ids:
            return
        if self._chat in ids:
            pos = (ids.index(self._chat) + step) % len(ids)
        else:
            pos = 0 if step > 0 else len(ids) - 1
        self.selectChat(ids[pos])

    @Slot(int)
    def openChat(self, chat_id):
        """Select a chat, switching between the normal and the archived chat list as needed."""
        try:
            archived = self._rpc.get_basic_chat_info(self._acc, chat_id).get("archived", False)
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        if archived != self._archived:
            self.setShowArchived(archived)
        self.selectChat(chat_id)

    @Slot(int, int)
    def showMessage(self, chat_id, msg_id):
        self.messageRequested.emit(chat_id, msg_id)

    @Slot(int, result=bool)
    def revealMessage(self, msg_id):
        """Load older messages until `msg_id` (in the current chat) is in the model."""
        if self._messages.indexOf("msgId", msg_id) >= 0:
            return True
        if not self._chat:
            return False
        try:
            ids = self._rpc.get_message_ids(self._acc, self._chat, False, False)
        except Exception as e:
            self.notice.emit(error_text(e))
            return False
        if msg_id not in ids:
            return False
        needed = len(ids) - ids.index(msg_id)
        self._limit = max(self._limit, (needed // PAGE_SIZE + 1) * PAGE_SIZE)
        self._load_messages()
        return self._messages.indexOf("msgId", msg_id) >= 0

    @Slot(str, result="QVariantList")
    def searchInChat(self, query):
        """Messages in the current chat containing `query`, newest first."""
        query = query.strip()
        if not query or not self._chat:
            return []
        acc = self._acc
        try:
            ids = sorted(self._rpc.search_messages(acc, query, self._chat))[-SEARCH_LIMIT:]
            found = self._rpc.message_ids_to_search_results(acc, ids) if ids else {}
        except Exception as e:
            self.notice.emit(error_text(e))
            return []
        results = []
        for r in found.values():
            mine = r.get("authorId") == SELF_ID
            ts = r.get("timestamp", 0)
            results.append(
                {
                    "msgId": r["id"],
                    "timestamp": ts,
                    "senderName": (self._self_info.get("name") if mine else None) or r.get("authorName", ""),
                    "senderColor": r.get("authorColor") or LINK_COLOR,
                    "senderAvatar": (self._self_info.get("avatar") if mine else None) or r.get("authorProfileImage") or "",
                    "time": search_time(ts),
                    "fullTime": full_time(ts),
                    "snippet": search_snippet(r.get("message") or "", query, LINK_COLOR),
                }
            )
        results.sort(key=lambda r: (r["timestamp"], r["msgId"]), reverse=True)
        return results

    def _media_item(self, m, chats):
        """One message for the media dialog / image viewer. `chats` caches chat infos."""
        acc = self._acc
        mid = m["id"]
        file = m.get("file") or ""
        view_type = m.get("viewType", "File")
        app = self._webxdc_item(mid, file, acc) if view_type == "Webxdc" else {}
        vcard_name = (m.get("vcardContact") or {}).get("displayName") or "" if view_type == "Vcard" else ""
        ts = m.get("timestamp", 0)
        chat_id = m.get("chatId", 0)
        if chat_id not in chats:
            try:
                chats[chat_id] = self._rpc.get_basic_chat_info(acc, chat_id)
            except Exception:
                chats[chat_id] = {}
        chat = chats[chat_id]
        outgoing = m.get("fromId") == SELF_ID
        sender = m.get("sender") or {}
        override = m.get("overrideSenderName")
        if outgoing:
            sender_name = self._self_info.get("name") or "Me"
        else:
            sender_name = f"~{override}" if override else sender.get("displayName", "")
        chat_name = chat.get("name", "")
        is_multi = chat.get("chatType") in MULTI_USER_CHATS
        # Who posted it, and where: for the "all chats" view (groups, or own messages).
        if is_multi:
            posted_where = f"{sender_name} in {chat_name}"
        elif outgoing and not chat.get("isSelfTalk"):
            posted_where = f"{sender_name} to {chat_name}"
        else:
            posted_where = sender_name
        return {
            "msgId": mid,
            "chatId": chat_id,
            "chatName": chat_name,
            "postedBy": sender_name,
            "postedWhere": posted_where,
            "senderName": sender_name,
            "senderColor": sender.get("color") or LINK_COLOR,
            "viewType": view_type,
            "file": QUrl.fromLocalFile(file).toString() if file else "",
            "fileName": m.get("fileName") or os.path.basename(file),
            "fileSize": human_size(m.get("fileBytes")),
            "thumbnail": self._video_thumbnail(file) if view_type == "Video" else "",
            "time": chatlist_time(ts * 1000),
            "fullTime": full_time(ts),
            "outgoing": outgoing,
            "name": app.get("name") or vcard_name or m.get("fileName") or "",
            "icon": app.get("icon", ""),
            "summary": app.get("document") or app.get("summary") or "",
            "vcardName": vcard_name,
        }

    @Slot(int, result="QVariantList")
    def chatImages(self, chat_id):
        """The images, GIFs and videos in a chat (0: all chats), oldest first, for the image viewer."""
        acc = self._acc
        try:
            ids = self._rpc.get_chat_media(acc, chat_id or None, "Image", "Gif", "Video")
            fetched = self._rpc.get_messages(acc, ids) if ids else {}
        except Exception as e:
            self.notice.emit(error_text(e))
            return []
        chats = {}
        items = []
        for mid in ids:
            m = fetched.get(str(mid)) or fetched.get(mid) or {}
            if m.get("kind") == "message" and m.get("file"):
                items.append(self._media_item(m, chats))
        return items

    @Slot(int, result="QVariantMap")
    def chatMedia(self, chat_id):
        """Apps, images & videos, audio and files of a chat (0: all chats), newest first,
        for the media dialog."""
        acc = self._acc
        tabs = {}
        try:
            for tab, types in MEDIA_TABS.items():
                tabs[tab] = list(reversed(self._rpc.get_chat_media(acc, chat_id or None, *types)))
            all_ids = [i for ids in tabs.values() for i in ids]
            fetched = self._rpc.get_messages(acc, all_ids) if all_ids else {}
        except Exception as e:
            self.notice.emit(error_text(e))
            return {}
        chats = {}
        out = {}
        for tab, ids in tabs.items():
            items = []
            for mid in ids:
                m = fetched.get(str(mid)) or fetched.get(mid)
                if m and m.get("kind") == "message":
                    items.append(self._media_item(m, chats))
            out[tab] = items
        return out

    @Slot(str, result="QVariantList")
    def searchChats(self, query):
        """Chats matching `query` (all chats incl. archived when empty) for the Ctrl+K switcher."""
        acc = self._acc
        try:
            entries = self._rpc.get_chatlist_entries(acc, 0x02, query.strip() or None, None)
            fetched = self._rpc.get_chatlist_items_by_entries(acc, entries[:50]) if entries else {}
        except Exception:
            return []
        results = []
        for cid in entries[:50]:
            it = fetched.get(str(cid)) or fetched.get(cid)
            if not it or it.get("kind") != "ChatListItem":
                continue
            results.append(
                {
                    "chatId": cid,
                    "name": it.get("name", ""),
                    "avatar": it.get("avatarPath") or "",
                    "color": it.get("color") or LINK_COLOR,
                    "unread": it.get("freshMessageCounter", 0),
                    "archived": it.get("isArchived", False),
                }
            )
        return results

    @Slot(bool)
    def setShowArchived(self, value):
        self._archived = value
        self.archivedChanged.emit()
        self._load_chats()

    @Slot(str)
    def setChatFilter(self, query):
        self._query = query.strip()
        self._load_chats()

    @Slot()
    def loadOlder(self):
        if self._messages.hasMore:
            self._limit += PAGE_SIZE
            self._load_messages()

    @Slot(bool)
    def setWindowActive(self, active):
        if active and not self._window_active:
            self._maybe_network()
        if not active:
            # Keep unsent text even if DeltaCat doesn't get to quit normally.
            self.save_draft()
        self._window_active = active
        if active and self._chat:
            self._mark("messages")

    # ---------------------------------------------------------------- sending

    @Slot(str, result=bool)
    def sendText(self, text):
        """Send the composer's text (and the draft's file), or save the message being edited.
        False if that failed; the composer then keeps the text."""
        text = text.strip()
        edit_id = self._reply.get("editId")
        draft_file = "" if edit_id else self._draft.get("file", "")
        if not self._chat or not (text or draft_file):
            return True
        if edit_id:
            try:
                self._rpc.send_edit_request(self._acc, edit_id, text)
            except Exception as e:
                self.notice.emit(error_text(e))
                return False
            self.clearReply()
            return True
        data = {"text": text}
        if draft_file:
            data.update(
                file=draft_file,
                filename=self._draft.get("fileName") or os.path.basename(draft_file),
                viewtype=self._draft.get("viewType") or "File",
            )
        if self._reply.get("msgId"):
            data["quotedMessageId"] = self._reply["msgId"]
        try:
            self._rpc.send_msg(self._acc, self._chat, data)
        except Exception as e:
            self.notice.emit(error_text(e))
            return False
        # Sent: the draft (text, file and reply) is done with.
        self._call(self._rpc.remove_draft, self._acc, self._chat)
        self._draft = {}
        self._composer_text = ""
        self._draft_dirty = False
        self.draftChanged.emit()
        if self._reply:
            self._reply = {}
            self.replyChanged.emit()
        return True

    @Slot()
    def clearDraft(self):
        """Drop the draft's file (e.g. one an app put there); the typed text stays."""
        if not self._draft:
            return
        self._draft = {}
        self._draft_dirty = True
        self.draftChanged.emit()
        self.save_draft()

    @Slot()
    def reloadDraft(self):
        self._load_draft()

    @Slot(str)
    def sendFile(self, url):
        path = local_path(url)
        if not path or not self._chat:
            return
        acc, chat = self._acc, self._chat
        data = {
            "file": path,
            "filename": os.path.basename(path),
            "viewtype": view_type_for(path),
        }
        if self._reply.get("msgId"):
            data["quotedMessageId"] = self._reply["msgId"]
        self.clearReply()
        self._async(lambda: self._rpc.send_msg(acc, chat, data))

    @Slot(int)
    def replyTo(self, msg_id):
        if self._reply.get("editId"):
            self._end_edit()
        self._reply = self._quote_info(msg_id)
        self._draft_dirty = True
        self.replyChanged.emit()

    @Slot(int, result=str)
    def startEdit(self, msg_id):
        info = self._quote_info(msg_id)
        if not info:
            return ""
        # The composer gets the message's text; keep what was typed so far as draft.
        self.save_draft()
        self._reply = {**info, "msgId": 0, "editId": msg_id}
        self.replyChanged.emit()
        return info.get("fullText", "")

    @Slot(result=str)
    def editLastMessage(self):
        for it in self._messages.items():
            if it["canEdit"]:
                return self.startEdit(it["msgId"])
        return ""

    @Slot()
    def clearReply(self):
        if self._reply.get("editId"):
            self._end_edit()
        elif self._reply:
            self._reply = {}
            self._draft_dirty = True
            self.replyChanged.emit()

    def _end_edit(self):
        """Leave edit mode; the composer gets the draft (text typed before editing) back."""
        self._reply = {}
        self.replyChanged.emit()
        self._load_draft()

    def _quote_info(self, msg_id):
        for it in self._messages.items():
            if it["msgId"] == msg_id:
                text = it["plainText"] or it["fileName"] or it["viewType"]
                return {
                    "msgId": msg_id,
                    "sender": it["senderName"],
                    "color": it["senderColor"],
                    "text": text.replace("\n", " ")[:200],
                    "fullText": it["plainText"],
                }
        return {}

    @Slot(int, str)
    def react(self, msg_id, emoji):
        mine = []
        for it in self._messages.items():
            if it["msgId"] == msg_id:
                mine = [r["emoji"] for r in it["reactions"] if r["mine"]]
        self._call(self._rpc.send_reaction, self._acc, msg_id, [] if emoji in mine else [emoji])

    @Slot(int)
    def requestForward(self, msg_id):
        self.forwardRequested.emit(msg_id)

    @Slot(int, int)
    def forwardMessage(self, msg_id, chat_id):
        """Forward a message (of the current profile) to `chat_id` and open that chat. An app
        is sent as a fresh copy: core doesn't forward its state (status updates)."""
        try:
            self._rpc.forward_messages(self._acc, [msg_id], chat_id)
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        self.openChat(chat_id)

    @Slot(int, bool)
    def deleteMessage(self, msg_id, for_all):
        method = self._rpc.delete_messages_for_all if for_all else self._rpc.delete_messages
        self._call(method, self._acc, [msg_id])

    @Slot(int)
    def downloadMessage(self, msg_id):
        self._call(self._rpc.download_full_message, self._acc, msg_id)

    @Slot(int, result=str)
    def messageInfo(self, msg_id):
        return self._call(self._rpc.get_message_info, self._acc, msg_id) or ""

    @Slot(int, result="QVariantMap")
    def messageDetails(self, msg_id):
        """Data for the message info dialog: times, state, read receipts and the raw core info."""
        acc = self._acc
        try:
            m = self._rpc.get_message(acc, msg_id)
            receipts = self._rpc.get_message_read_receipts(acc, msg_id)
            contacts = self._rpc.get_contacts_by_ids(acc, [r["contactId"] for r in receipts]) if receipts else {}
            info = self._rpc.get_message_info(acc, msg_id)
        except Exception as e:
            self.notice.emit(error_text(e))
            return {}
        outgoing = m.get("fromId") == SELF_ID
        sender = m.get("sender") or {}
        if outgoing:
            sender_name = self._self_info.get("name") or "Me"
            sender_avatar = self._self_info.get("avatar") or ""
        else:
            sender_name = sender.get("displayName", "")
            sender_avatar = sender.get("profileImage") or ""
        state = m.get("state")
        state_text = {
            10: "Fresh",
            13: "Noticed",
            16: "Seen",
            18: "Preparing",
            19: "Draft",
            20: "Sending",
            24: "Failed",
            26: "Delivered",
            28: "Read",
        }.get(state, str(state))
        read_by = []
        for r in sorted(receipts, key=lambda r: r["timestamp"]):
            c = contacts.get(str(r["contactId"])) or contacts.get(r["contactId"]) or {}
            read_by.append(
                {
                    "contactId": r["contactId"],
                    "name": c.get("displayName", ""),
                    "address": c.get("address", ""),
                    "avatar": c.get("profileImage") or "",
                    "color": c.get("color") or LINK_COLOR,
                    "time": dialog_time(r["timestamp"]),
                }
            )
        received = m.get("receivedTimestamp") or 0
        return {
            "msgId": msg_id,
            "outgoing": outgoing,
            "senderId": m.get("fromId") or 0,
            "senderName": sender_name,
            "senderAvatar": sender_avatar,
            "senderColor": sender.get("color") or LINK_COLOR,
            "sent": dialog_time(m.get("timestamp", 0)),
            "received": dialog_time(received) if received and not outgoing else "",
            "state": state_text,
            "encrypted": bool(m.get("showPadlock")),
            "error": m.get("error") or "",
            "readBy": read_by,
            "info": info,
        }

    @Slot(int, str, str)
    def saveFile(self, msg_id, source, url):
        """Save a message's file to `url`; with `msg_id` 0, a copy of the local file
        `source` (e.g. an avatar)."""
        path = local_path(url)
        if not path or not (msg_id or source):
            return
        try:
            if msg_id:
                self._rpc.save_msg_file(self._acc, msg_id, path)
            else:
                shutil.copyfile(source, path)
        except Exception as e:
            self.notice.emit(error_text(e))
        else:
            self.notice.emit(f"Saved to {path}")

    @Slot("QVariantList", result="QVariantList")
    def emojiNames(self, emojis):
        """Lower-case Unicode names for emoji (sequences joined), used by the emoji search."""
        names = []
        for e in emojis:
            parts = []
            for ch in str(e):
                if ch in "\ufe0f\ufe0e\u200d\u20e3":
                    continue
                try:
                    parts.append(unicodedata.name(ch))
                except ValueError:
                    pass
            name = " ".join(parts).lower().replace(" sign", "")
            names.append(f"{name} {EMOJI_KEYWORDS.get(str(e), '')}".strip())
        return names

    @Slot(str)
    def showNotice(self, text):
        self.notice.emit(text)

    @Slot(str)
    def openUrl(self, url):
        self.urlRequested.emit(url)

    @Slot(str, result=bool)
    def isDeltaChatLink(self, url):
        """Invite, contact and relay links, which DeltaCat opens itself (mailto: isn't one)."""
        return is_link(url)

    @Slot(str, result=str)
    def fileUrl(self, path):
        """file: URL for a local path (e.g. an avatar), "" for none."""
        return QUrl.fromLocalFile(path).toString() if path else ""

    @Slot(result=str)
    def clipboardText(self):
        return QGuiApplication.clipboard().text()

    @Slot(str)
    def copyText(self, text):
        QGuiApplication.clipboard().setText(text)

    # ---------------------------------------------------------------- chats

    @Slot(str, result=str)
    def startChat(self, text):
        text = text.strip()
        if not text:
            return "Enter an email address or an invite link"
        acc = self._acc
        try:
            if "@" in text and ":" not in text:
                contact = self._rpc.create_contact(acc, text, None)
                chat = self._rpc.create_chat_by_contact_id(acc, contact)
            else:
                qr = self._rpc.check_qr(acc, text)
                kind = qr.get("kind")
                if kind in ("askVerifyContact", "askVerifyGroup", "askJoinBroadcast"):
                    chat = self._rpc.secure_join(acc, text)
                elif kind == "addr":
                    chat = self._rpc.create_chat_by_contact_id(acc, qr["contact_id"])
                elif kind == "fprOk":
                    chat = self._rpc.create_chat_by_contact_id(acc, qr["contact_id"])
                else:
                    return f"This link can't be used to start a chat ({kind})"
        except Exception as e:
            return error_text(e)
        if self._archived:
            self.setShowArchived(False)
        self._load_chats()
        self.selectChat(chat)
        return ""

    @Slot(str, result=str)
    def createGroup(self, name):
        name = name.strip()
        if not name:
            return "Enter a group name"
        try:
            chat = self._rpc.create_group_chat(self._acc, name, False)
        except Exception as e:
            return error_text(e)
        if self._archived:
            self.setShowArchived(False)
        self._load_chats()
        self.selectChat(chat)
        return ""

    def _contact_item(self, c):
        return {
            "contactId": c.get("id"),
            "name": c.get("displayName", ""),
            "address": c.get("address", ""),
            "avatar": c.get("profileImage") or "",
            "color": c.get("color") or LINK_COLOR,
            "isSelf": c.get("id") == SELF_ID,
        }

    @Slot(result="QVariantList")
    def chatMembers(self):
        if not self._chat:
            return []
        try:
            ids = self._rpc.get_chat_contacts(self._acc, self._chat)
            contacts = self._rpc.get_contacts_by_ids(self._acc, ids) if ids else {}
        except Exception as e:
            self.notice.emit(error_text(e))
            return []
        items = []
        for cid in ids:
            c = contacts.get(str(cid)) or contacts.get(cid)
            if c:
                item = self._contact_item(c)
                if item["isSelf"]:
                    item["name"] = self._self_info.get("name") or item["name"]
                    item["avatar"] = self._self_info.get("avatar") or item["avatar"]
                items.append(item)
        items.sort(key=lambda it: (not it["isSelf"], it["name"].lower()))
        return items

    @Slot(int, result="QVariantMap")
    def contactInfo(self, contact_id):
        """Data for the user info dialog."""
        acc = self._acc
        try:
            c = self._rpc.get_contact(acc, contact_id)
            chat_ids = []
            dm_chat = None
            if contact_id != SELF_ID:
                dm_chat = self._rpc.get_chat_id_by_contact_id(acc, contact_id)
                # Non-archived chats with this contact; the 1:1 chat always first.
                chat_ids = self._rpc.get_chatlist_entries(acc, 0x02, None, contact_id)
                if dm_chat:
                    chat_ids.insert(0, dm_chat)
                chat_ids = list(dict.fromkeys(chat_ids))
            groups = []
            if chat_ids:
                fetched = self._rpc.get_chatlist_items_by_entries(acc, chat_ids)
                for cid in chat_ids:
                    it = fetched.get(str(cid)) or fetched.get(cid) or {}
                    if it.get("kind") == "ChatListItem" and not it.get("isArchived"):
                        groups.append(
                            {
                                "chatId": cid,
                                "name": it.get("name", ""),
                                "avatar": it.get("avatarPath") or "",
                                "color": it.get("color") or LINK_COLOR,
                            }
                        )
        except Exception as e:
            self.notice.emit(error_text(e))
            return {}
        is_self = contact_id == SELF_ID
        last_seen = c.get("lastSeen") or 0
        return {
            "contactId": contact_id,
            "isSelf": is_self,
            "name": (self._self_info.get("name") if is_self else None) or c.get("displayName", ""),
            "authName": c.get("authName", ""),
            "localName": c.get("name", "") if c.get("name") != c.get("authName") else "",
            "avatar": (self._self_info.get("avatar") if is_self else None) or c.get("profileImage") or "",
            "color": c.get("color") or LINK_COLOR,
            "status": c.get("status", ""),
            "lastSeen": dialog_time(last_seen) if last_seen else "",
            "recentlySeen": c.get("freshness") == "RecentlySeen",
            "isBlocked": c.get("isBlocked", False),
            "isBot": c.get("isBot", False),
            "encrypted": c.get("e2eeAvail", False),
            "dmChatId": dm_chat or 0,
            "commonGroups": groups,
        }

    @Slot(int)
    def openContactChat(self, contact_id):
        chat = self._call(self._rpc.create_chat_by_contact_id, self._acc, contact_id)
        if chat:
            if self._archived:
                self.setShowArchived(False)
            self._load_chats()
            self.selectChat(chat)

    @Slot(int)
    def openVcardChat(self, msg_id):
        """Add the contact shared in a message (vCard) and open the chat with them."""
        acc = self._acc
        try:
            path = self._rpc.get_message(acc, msg_id).get("file")
            ids = self._rpc.import_vcard(acc, path) if path else []
            if not ids:
                self.notice.emit("No contact found in this file")
                return
            chat = self._rpc.create_chat_by_contact_id(acc, ids[0])
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        self._load_chats()
        self.openChat(chat)

    @Slot(int)
    def requestShareContact(self, contact_id):
        self.shareContactRequested.emit(contact_id)

    @Slot(int, int)
    def shareContact(self, contact_id, chat_id):
        """Send a contact (as vCard, with their key) to `chat_id` and open that chat."""
        acc = self._acc
        try:
            vcard = self._rpc.make_vcard(acc, [contact_id])
            name = self._contact_name(contact_id) or "contact"
            name = "".join("_" if c in '/\\:*?"<>|' or ord(c) < 32 else c for c in name).strip() or "contact"
            # Core copies the file into the profile, so it can go right after sending.
            with tempfile.TemporaryDirectory() as tmp:
                path = os.path.join(tmp, f"{name}.vcf")
                with open(path, "w", encoding="utf-8") as f:
                    f.write(vcard)
                self._rpc.send_msg(acc, chat_id, {"file": path, "filename": f"{name}.vcf", "viewtype": "Vcard"})
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        self.openChat(chat_id)

    @Slot(int, str)
    def renameContact(self, contact_id, name):
        self._call(self._rpc.change_contact_name, self._acc, contact_id, name.strip())
        self._mark("chats", "chatinfo", "messages")

    @Slot(int, bool)
    def setContactBlocked(self, contact_id, blocked):
        method = self._rpc.block_contact if blocked else self._rpc.unblock_contact
        self._call(method, self._acc, contact_id)
        self._mark("chats", "chatinfo")
        self._settings.reloadBlocked()

    @Slot(int, result=str)
    def contactEncryptionInfo(self, contact_id):
        return self._call(self._rpc.get_contact_encryption_info, self._acc, contact_id) or ""

    @Slot(str, result="QVariantList")
    def memberCandidates(self, query):
        """Contacts that can be added to the current group (key-contacts not yet in it)."""
        if not self._chat:
            return []
        try:
            members = set(self._rpc.get_chat_contacts(self._acc, self._chat))
            contacts = self._rpc.get_contacts(self._acc, 0, query.strip() or None)
        except Exception as e:
            self.notice.emit(error_text(e))
            return []
        return [self._contact_item(c) for c in contacts if c.get("id") not in members and c.get("id") != SELF_ID]

    @Slot(int)
    def addMember(self, contact_id):
        self._call(self._rpc.add_contact_to_chat, self._acc, self._chat, contact_id)
        self._load_chat_info()

    @Slot(int)
    def removeMember(self, contact_id):
        self._call(self._rpc.remove_contact_from_chat, self._acc, self._chat, contact_id)
        self._load_chat_info()

    @Slot(str)
    def setChatImage(self, url):
        """Set (file URL) or remove (empty string) the current group's/channel's picture."""
        path = local_path(url)
        self._call(self._rpc.set_chat_profile_image, self._acc, self._chat, path or None)
        self._load_chat_info()
        self._load_chats()

    @Slot(str, str)
    def updateChat(self, name, description):
        """Rename the current group/channel and/or change its topic (only what changed is sent)."""
        name = name.strip()
        if name and name != self._chat_info.get("name"):
            self._call(self._rpc.set_chat_name, self._acc, self._chat, name)
        if description.strip() != (self._chat_info.get("description") or "").strip():
            self._call(self._rpc.set_chat_description, self._acc, self._chat, description.strip())
        self._load_chat_info()
        self._load_chats()

    def _invite_data(self, chat):
        link = self._rpc.get_chat_securejoin_qr_code(self._acc, chat)
        svg = self._rpc.create_qr_svg(link)
        return {"link": link, "qrImage": qr_image_url(svg)}

    def _show_invite(self, chat, title, text):
        try:
            data = self._invite_data(chat)
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        self.inviteRequested.emit({"title": title, "text": text, "group": chat is not None, **data})

    @Slot(result="QVariantMap")
    def myInvite(self):
        """Your invite link and QR code image (for the QR dialog's "Show" tab)."""
        try:
            return self._invite_data(None)
        except Exception as e:
            self.notice.emit(error_text(e))
            return {}

    # ---------------------------------------------------------------- scanned / pasted codes

    def _contact_name(self, contact_id):
        try:
            return self._rpc.get_contact(self._acc, contact_id).get("displayName", "")
        except Exception:
            return ""

    @Slot(str, result="QVariantMap")
    def checkQr(self, text):
        """Describe a scanned or pasted code: what it is and what applyQr() would do."""
        text = text.strip()
        if not text:
            return {}
        try:
            qr = self._rpc.check_qr(self._acc, text)
        except Exception as e:
            return {"kind": "error", "title": "Unknown code", "text": error_text(e), "action": ""}
        kind = qr.get("kind")
        name = self._contact_name(qr["contact_id"]) if "contact_id" in qr else ""
        info = {"kind": kind, "title": "", "text": "", "action": "", "data": text}
        if kind == "askVerifyContact":
            info.update(title=f"Chat with {name}?", text="Start an end-to-end encrypted chat.", action="Start chat")
        elif kind == "askVerifyGroup":
            info.update(
                title=f"Join “{qr.get('grpname', '')}”?",
                text=f"Invited by {name}.",
                action="Join group",
            )
        elif kind == "askJoinBroadcast":
            info.update(title=f"Join channel “{qr.get('name', '')}”?", text=f"By {name}.", action="Join channel")
        elif kind in ("fprOk", "addr"):
            info.update(title=f"Chat with {name}?", action="Start chat")
        elif kind in ("account", "login"):
            where = qr.get("domain") or qr.get("address", "")
            info.update(
                title="Add relay?",
                text=f"Use {where} as an additional relay for this profile.",
                action="Add relay",
            )
        elif kind == "backup2":
            info.update(
                title="Set up a second device?",
                text="Copy the profile from the other device into a new profile here. "
                "Both devices need to be on the same network.",
                action="Add as new profile",
            )
        elif kind == "backupTooNew":
            info.update(title="Can't add this device", text="The other device uses a newer Delta Chat version.")
        elif kind == "url":
            info.update(title="Link", text=qr.get("url", ""), action="Open link")
        elif kind == "text":
            info.update(title="Text", text=qr.get("text", ""), action="Copy text")
        elif kind == "proxy":
            info.update(title="Use proxy?", text=qr.get("url", ""), action="Use proxy")
        elif kind.startswith("withdraw"):
            info.update(
                title="Withdraw this invite code?",
                text="It can no longer be used to contact you or join.",
                action="Withdraw",
            )
        elif kind.startswith("revive"):
            info.update(title="Re-activate this invite code?", text="It can be used again.", action="Activate")
        elif kind == "webrtcInstance":
            info.update(title="Video chat server", text=qr.get("domain", ""), action="Use server")
        else:
            info.update(title="Unsupported code", text=kind or "")
        return info

    @Slot(str, result=str)
    def applyQr(self, text):
        """Do what checkQr() announced. Returns an error message or ""."""
        info = self.checkQr(text)
        kind = info.get("kind")
        acc = self._acc
        text = text.strip()
        try:
            if kind in ("askVerifyContact", "askVerifyGroup", "askJoinBroadcast"):
                chat = self._rpc.secure_join(acc, text)
            elif kind in ("fprOk", "addr"):
                chat = self._rpc.create_chat_by_contact_id(acc, self._rpc.check_qr(acc, text)["contact_id"])
            elif kind in ("account", "login"):
                self._settings.addRelay(text)
                self.notice.emit("Adding relay… see Settings → Relays")
                return ""
            elif kind == "backup2":
                self._receive_backup(text)
                return ""
            elif kind == "text":
                self.copyText(info.get("text", ""))
                self.notice.emit("Text copied to clipboard")
                return ""
            elif kind == "proxy" or kind == "webrtcInstance" or kind.startswith(("withdraw", "revive")):
                self._rpc.set_config_from_qr(acc, text)
                self.notice.emit("Done")
                return ""
            else:
                return info.get("text") or "This code can't be used here."
        except Exception as e:
            return error_text(e)
        if self._archived:
            self.setShowArchived(False)
        self._load_chats()
        self.selectChat(chat)
        return ""

    def _receive_backup(self, qr):
        """Second device: create a new profile and fetch the other device's backup into it."""
        acc = self._rpc.add_account()
        self.notice.emit("Receiving profile from the other device…")

        def run():
            self._rpc.get_backup(acc, qr)
            self._rpc.start_io(acc)

        def done(_):
            self.notice.emit("Second device set up")
            self._select_account(acc)

        def failed(e):
            try:
                self._rpc.remove_account(acc)
            except Exception:
                logging.exception("removing half-imported profile failed")
            self._load_accounts()
            self.notice.emit(error_text(e))

        self._load_accounts()
        self._async(run, done, failed)

    @Slot()
    def showGroupInvite(self):
        """Invite QR code + link for the current group (opens the QR dialog)."""
        name = self._chat_info.get("name", "")
        self._show_invite(
            self._chat,
            f"Invite to {name}",
            "Anyone who scans this code or opens the link joins the group.",
        )

    @Slot()
    def showMyInvite(self):
        """Your own invite QR code + link (opens the QR dialog's "My QR code" tab)."""
        self._show_invite(
            None,
            "Your invite link",
            "Anyone who scans this code or opens the link can start an end-to-end encrypted chat with you.",
        )

    @Slot()
    def acceptChat(self):
        self._call(self._rpc.accept_chat, self._acc, self._chat)
        self._load_chat_info()

    @Slot()
    def blockChat(self):
        self._draft_dirty = False
        self._call(self._rpc.block_chat, self._acc, self._chat)
        self.selectChat(0)

    @Slot(int)
    def deleteChat(self, chat_id):
        """Delete a chat; groups and channels you're still in are left first, so the
        other members see that you're gone (instead of you silently disappearing)."""
        if chat_id == self._chat:
            self._draft_dirty = False
        try:
            chat = self._rpc.get_full_chat_by_id(self._acc, chat_id)
            if chat.get("chatType") in ("Group", "InBroadcast") and chat.get("selfInGroup"):
                self._rpc.leave_group(self._acc, chat_id)
        except Exception as e:
            self.notice.emit(error_text(e))
        self._call(self._rpc.delete_chat, self._acc, chat_id)
        if chat_id == self._chat:
            self.selectChat(0)

    @Slot()
    def leaveGroup(self):
        self._call(self._rpc.leave_group, self._acc, self._chat)

    @Slot(int, bool)
    def setMuted(self, chat_id, muted):
        self._call(self._rpc.set_chat_mute_duration, self._acc, chat_id, {"kind": "Forever" if muted else "NotMuted"})
        self._mark("chatinfo", "chats")

    @Slot(int, str)
    def setVisibility(self, chat_id, visibility):
        self._call(self._rpc.set_chat_visibility, self._acc, chat_id, visibility)
        self._mark("chatinfo", "chats")

    @Slot(result=str)
    def encryptionInfo(self):
        return self._call(self._rpc.get_chat_encryption_info, self._acc, self._chat) or ""

    # ---------------------------------------------------------------- profile & accounts

    @Slot(str)
    def setDisplayName(self, name):
        self._call(self._rpc.set_config, self._acc, "displayname", name.strip() or None)
        self._load_self()
        self._load_accounts()

    @Slot(str)
    def setAvatar(self, url):
        path = local_path(url)
        self._call(self._rpc.set_config, self._acc, "selfavatar", path or None)
        self._load_self()
        self._load_accounts()

    @Slot()
    def addAccount(self):
        acc = self._call(self._rpc.add_account)
        if acc:
            self._select_account(acc)

    @Slot(result=bool)
    def canCancelLogin(self):
        return len(self._accounts.items()) > 1

    @Slot()
    def cancelLogin(self):
        if self._login["busy"]:
            self._call(self._rpc.stop_ongoing_process, self._acc)
            return
        others = [it["accountId"] for it in self._accounts.items() if it["accountId"] != self._acc]
        if others:
            self._call(self._rpc.remove_account, self._acc)
            self._select_account(others[0])

    @Slot(int)
    def removeAccount(self, acc):
        self._call(self._rpc.remove_account, acc)
        try:
            ids = self._rpc.get_all_account_ids()
            if not ids:
                ids = [self._rpc.add_account()]
        except Exception as e:
            self.notice.emit(error_text(e))
            return
        if acc == self._acc or self._acc not in ids:
            self._select_account(ids[0])
        else:
            self._load_accounts()

    def _configure(self, status, job):
        acc = self._acc
        self._set_login(busy=True, progress=0, status=status, error="")

        def run():
            job(acc)
            self._rpc.start_io(acc)

        def done(_):
            self._set_login(busy=False)
            if acc == self._acc:
                self._load_self()
                self._load_connectivity()
                self._load_accounts()
                self._load_chats()

        def failed(e):
            self._set_login(busy=False, error=error_text(e))

        self._async(run, done, failed)

    @Slot(str, str)
    def createProfile(self, name, relay):
        """New chatmail profile, on the fastest relay or on `relay` (domain or DCACCOUNT: link)."""
        if name.strip():
            self._call(self._rpc.set_config, self._acc, "displayname", name.strip())
        relay = relay.strip()
        link = None
        if relay:
            if relay.lower().startswith(("dcaccount:", "dclogin:")):
                link = relay
            else:
                domain = relay.split("://", 1)[-1].strip("/").split("/")[0]
                link = f"DCACCOUNT:https://{domain}/new"
        self._configure("Creating profile…", lambda acc: self._rpc.init_transports(acc, link))

    @Slot(str, str)
    def loginWithEmail(self, addr, password):
        self.loginWithParams({"addr": addr, "password": password})

    @Slot("QVariantMap")
    def loginWithParams(self, params):
        """Log in to an email account; `params` is an EnteredLoginParam (addr, password, servers…)."""
        params = clean_login_params(params)
        self._configure("Logging in…", lambda acc: self._rpc.add_or_update_transport(acc, params))

    @Slot(str, result="QVariantMap")
    def checkLoginLink(self, link):
        """What a link/QR code does on the login page: {kind, ok, text}."""
        link = link.strip()
        if not link:
            return {}
        try:
            kind = self._rpc.check_qr(self._acc, link).get("kind")
        except Exception as e:
            return {"kind": "error", "ok": False, "text": error_text(e)}
        texts = {
            "account": "Creates a new profile on this relay.",
            "login": "Logs in to this email account.",
            "askVerifyContact": "Creates a new profile and starts a chat with the person who invited you.",
            "askVerifyGroup": "Creates a new profile and joins the group.",
            "askJoinBroadcast": "Creates a new profile and joins the channel.",
            "backup2": "Copies your profile from the other device (second device).",
            "backupTooNew": "The other device uses a newer Delta Chat version.",
        }
        ok = kind in texts and kind != "backupTooNew"
        return {"kind": kind, "ok": ok, "text": texts.get(kind, "This code can't be used to set up a profile.")}

    @Slot(str, str)
    def loginWithLink(self, link, name):
        """Set up the profile from a DCACCOUNT/DCLOGIN link, an invite link or a second-device code."""
        link = link.strip()
        kind = self.checkLoginLink(link).get("kind")
        if kind == "backup2":
            self._configure(
                "Copying profile from the other device…", lambda acc: self._rpc.get_backup(acc, link)
            )
            return
        if name.strip():
            self._call(self._rpc.set_config, self._acc, "displayname", name.strip())

        def job(acc):
            self._rpc.init_transports(acc, link)
            if kind in ("askVerifyContact", "askVerifyGroup", "askJoinBroadcast"):
                self._rpc.start_io(acc)
                self._rpc.secure_join(acc, link)

        self._configure("Setting up profile…", job)

    @Slot(str)
    def importBackup(self, url):
        """Restore a profile from a backup file (.tar exported by Delta Chat)."""
        path = local_path(url)
        if not path:
            return
        self._configure(f"Importing {os.path.basename(path)}…", lambda acc: self._rpc.import_backup(acc, path, None))
