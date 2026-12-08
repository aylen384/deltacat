import html
import os
import re
import threading
import unicodedata

from PySide6.QtCore import QDate, QDateTime, QLocale, Qt, QUrl
from PySide6.QtGui import QImage, QPainter

URL_RE = re.compile(
    r"(?P<url>(?:https?://|www\.|(?i:openpgp4fpr|dcaccount|dclogin):)[^\s<>\"]+[^\s<>\"'.,:;!?)\]])"
    r"|(?P<mail>[\w.+-]+@[\w-]+(?:\.[\w-]+)+)"
)
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
SHORT = QLocale.FormatType.ShortFormat
LONG = QLocale.FormatType.LongFormat

CACHE_ROOT = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "deltacat")


def transparent_image(w, h):
    img = QImage(w, h, QImage.Format.Format_ARGB32_Premultiplied)
    img.fill(Qt.GlobalColor.transparent)
    return img


def antialiased_painter(device):
    p = QPainter(device)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    return p


def write_file(path, data):
    """Write `data` to `path` atomically, creating its folder."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


def data_dirs():
    """XDG data folders, the user's first."""
    home = os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))
    return [home, *os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")]


def run_async(done_signal, fn, on_done=None, on_error=None):
    """Run `fn` in a thread; `done_signal` (connected to `cb(res)`) delivers its result to
    `on_done` or its exception to `on_error`."""

    def run():
        try:
            res = fn()
        except Exception as e:
            done_signal.emit(on_error, e)
        else:
            done_signal.emit(on_done, res)

    threading.Thread(target=run, daemon=True).start()


def local_path(url):
    """File path for a file URL from QML; plain paths are returned unchanged."""
    url = url or ""
    return QUrl(url).toLocalFile() if "://" in url else url


def error_text(exc):
    """Readable message for a (JSON-RPC) error."""
    if isinstance(exc, OSError):
        # args[0] would be just the error number.
        return str(exc)
    arg = exc.args[0] if exc.args else exc
    if isinstance(arg, dict):
        return str(arg.get("message", arg))
    text = ANSI_RE.sub("", str(arg))
    if "RPC server failed to start" in text and "Error: " in text:
        text = text.split("Error: ", 1)[1]
    return text


def _escape_with(pattern, text, markup):
    """Escape `text`, replacing each match of `pattern` with the HTML `markup(match)`."""
    out, pos = [], 0
    for m in pattern.finditer(text):
        out += [html.escape(text[pos : m.start()]), markup(m)]
        pos = m.end()
    out.append(html.escape(text[pos:]))
    return "".join(out)


def rich_text(text, link_color):
    """Escape text and turn URLs and email addresses into links."""

    def link(m):
        s = m.group(0)
        href = "mailto:" + s if m.group("mail") else "https://" + s if s.startswith("www.") else s
        return f'<a style="color:{link_color};" href="{html.escape(href)}">{html.escape(s)}</a>'

    return _escape_with(URL_RE, text, link).replace("\n", "<br>").replace("  ", " &nbsp;")


def is_emoji_only(text):
    """True for short messages that consist only of emoji (displayed big)."""
    text = text.strip()
    if not text or len(text) > 16:
        return False
    for c in text:
        if c in "\u200d\ufe0f\ufe0e\u20e3 ":
            continue
        cat = unicodedata.category(c)
        if ord(c) < 0x2100 or cat[0] in "LNP" and not (0x1F000 <= ord(c) <= 0x1FFFF):
            return False
    return True


def _dt(ts):
    return QDateTime.fromSecsSinceEpoch(int(ts))


def day_label(ts):
    date = _dt(ts).date()
    today = QDate.currentDate()
    if date == today:
        return "Today"
    if date == today.addDays(-1):
        return "Yesterday"
    return QLocale().toString(date, LONG)


def day_key(ts):
    return _dt(ts).date().toJulianDay()


def msg_time(ts):
    return QLocale().toString(_dt(ts).time(), SHORT)


def _long_time(ts, weekday, sep):
    """Locale long date with short weekday/month names (minus trailing periods: "Mi", "Dez"), then the time."""
    dt = _dt(ts)
    date = dt.date()
    locale = QLocale()
    fmt = locale.dateFormat(LONG)
    if weekday:
        day = locale.dayName(date.dayOfWeek(), SHORT).rstrip(".")
        fmt = re.sub(r"d{3,4}", f"'{day}'", fmt)
    else:
        fmt = re.sub(r"d{3,4}[,.]?\s*", "", fmt)
    month = locale.monthName(date.month(), SHORT).rstrip(".")
    fmt = re.sub(r"M{3,4}", f"'{month}'", fmt)
    return f"{locale.toString(date, fmt.strip(' ,'))}{sep}{dt.time().toString('HH:mm:ss')} {dt.timeZoneAbbreviation()}"


def full_time(ts):
    """Hover box time, e.g. "Mi, 2. Dez 2026, 14:44:55 CET"."""
    return _long_time(ts, True, ", ")


def dialog_time(ts):
    """Message info dialog time, e.g. "2. Dez 2026 14:44:55 CET"."""
    return _long_time(ts, False, " ")


def _recent_day(dt, strip=False):
    """ "" for today, the short weekday within the last week, else the short date."""
    locale = QLocale()
    days = dt.date().daysTo(QDate.currentDate())
    if days == 0:
        return ""
    if 0 < days < 7:
        day = locale.dayName(dt.date().dayOfWeek(), SHORT)
        return day.rstrip(".") if strip else day
    return locale.toString(dt.date(), SHORT)


def chatlist_time(ts_ms):
    if not ts_ms:
        return ""
    dt = QDateTime.fromMSecsSinceEpoch(int(ts_ms))
    return _recent_day(dt) or QLocale().toString(dt.time(), SHORT)


def search_snippet(text, query, color, context=60):
    """Escaped excerpt of `text` around the first match of `query`, matches in bold."""
    text = " ".join((text or "").split())
    query = query.strip()
    if not query:
        return html.escape(text[: 2 * context])
    pattern = re.compile(re.escape(query), re.IGNORECASE)
    first = pattern.search(text)
    if first and first.start() > context:
        cut = text.rfind(" ", 0, first.start() - context // 2)
        text = "…" + text[(cut + 1 if cut >= 0 else first.start() - context // 2) :]
    return _escape_with(pattern, text, lambda m: f'<font color="{color}"><b>{html.escape(m.group(0))}</b></font>')


def search_time(ts):
    """Search result time: "14:44" today, "Mo 14:44" this week, else "02.12.26 14:44"."""
    if not ts:
        return ""
    dt = _dt(ts)
    clock = QLocale().toString(dt.time(), SHORT)
    day = _recent_day(dt, strip=True)
    return f"{day} {clock}" if day else clock


def human_size(n):
    n = float(n or 0)
    if n < 1024:
        return f"{n:.0f} B"
    for unit in ("KB", "MB", "GB"):
        n /= 1024
        if n < 1024 or unit == "GB":
            return f"{n:.1f} {unit}"
