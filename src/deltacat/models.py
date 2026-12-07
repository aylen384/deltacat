from PySide6.QtCore import QAbstractListModel, QModelIndex, Qt, Signal, Property, Slot


class SyncListModel(QAbstractListModel):
    """List model whose rows are dicts. `sync()` applies minimal changes so views keep their state."""

    ROLES: list[str] = []

    def __init__(self, parent=None):
        super().__init__(parent)
        self._items = []
        self._role_names = {Qt.ItemDataRole.UserRole + 1 + i: name for i, name in enumerate(self.ROLES)}
        self._role_ids = {name: role for role, name in self._role_names.items()}

    def roleNames(self):
        return {role: name.encode() for role, name in self._role_names.items()}

    def rowCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self._items)

    def data(self, index, role=Qt.ItemDataRole.DisplayRole):
        if not index.isValid() or not 0 <= index.row() < len(self._items):
            return None
        name = self._role_names.get(role)
        return None if name is None else self._items[index.row()].get(name)

    def items(self):
        return self._items

    def clear(self):
        self.sync([])

    def sync(self, new):
        new_keys = {it["key"] for it in new}
        old_keys = {it["key"] for it in self._items}
        if not self._items or not new or not (new_keys & old_keys):
            self.beginResetModel()
            self._items = list(new)
            self.endResetModel()
            self.countChanged.emit()
            return

        i = len(self._items) - 1
        while i >= 0:
            if self._items[i]["key"] in new_keys:
                i -= 1
                continue
            j = i
            while j > 0 and self._items[j - 1]["key"] not in new_keys:
                j -= 1
            self.beginRemoveRows(QModelIndex(), j, i)
            del self._items[j : i + 1]
            self.endRemoveRows()
            i = j - 1

        for target, item in enumerate(new):
            key = item["key"]
            if target < len(self._items) and self._items[target]["key"] == key:
                self._update(target, item)
                continue
            pos = next((p for p in range(target + 1, len(self._items)) if self._items[p]["key"] == key), None)
            if pos is None:
                self.beginInsertRows(QModelIndex(), target, target)
                self._items.insert(target, item)
                self.endInsertRows()
            else:
                self.beginMoveRows(QModelIndex(), pos, pos, QModelIndex(), target)
                self._items.insert(target, self._items.pop(pos))
                self.endMoveRows()
                self._update(target, item)
        self.countChanged.emit()

    def _update(self, row, item):
        old = self._items[row]
        if old == item:
            return
        roles = [self._role_ids[k] for k in self.ROLES if old.get(k) != item.get(k)]
        self._items[row] = item
        idx = self.index(row)
        self.dataChanged.emit(idx, idx, roles)

    countChanged = Signal()
    count = Property(int, lambda self: len(self._items), notify=countChanged)

    @Slot(str, "QVariant", result=int)
    def indexOf(self, role, value):
        for i, it in enumerate(self._items):
            if it.get(role) == value:
                return i
        return -1


class AccountsModel(SyncListModel):
    ROLES = ["key", "accountId", "name", "addr", "tag", "avatar", "color", "unread", "configured"]


class ChatsModel(SyncListModel):
    ROLES = [
        "key",
        "chatId",
        "isArchiveLink",
        "name",
        "avatar",
        "color",
        "summary",
        "time",
        "unread",
        "muted",
        "pinned",
        "isGroup",
        "isContactRequest",
        "msgState",
    ]


class MessagesModel(SyncListModel):
    ROLES = [
        "key",
        "msgId",
        "isInfo",
        "text",
        "plainText",
        "emojiOnly",
        "senderId",
        "senderName",
        "senderColor",
        "senderAvatar",
        "outgoing",
        "time",
        "fullTime",
        "daySeparator",
        "showHeader",
        "viewType",
        "file",
        "fileName",
        "fileSize",
        "duration",
        "imgWidth",
        "imgHeight",
        "thumbnail",
        "quoteText",
        "quoteSender",
        "quoteColor",
        "quoteMsgId",
        "deliveryState",
        "error",
        "reactions",
        "edited",
        "forwarded",
        "downloadAvailable",
        "canEdit",
        "callVideo",
        "callState",
        "callDuration",
        "webxdcName",
        "webxdcIcon",
        "webxdcSummary",
        "webxdcInfo",
        "vcardName",
        "vcardAddr",
        "vcardColor",
        "vcardAvatar",
        "pinned",
        "canPin",
        "pinTargetId",
    ]

    hasMoreChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._has_more = False

    def set_has_more(self, value):
        if value != self._has_more:
            self._has_more = value
            self.hasMoreChanged.emit()

    hasMore = Property(bool, lambda self: self._has_more, notify=hasMoreChanged)
