import html
import re
import unicodedata

from PySide6.QtCore import QDate, QDateTime, QLocale, QUrl

URL_RE = re.compile(
    r"(?P<url>(?:https?://|www\.|(?i:openpgp4fpr|dcaccount|dclogin):)[^\s<>\"]+[^\s<>\"'.,:;!?)\]])"
    r"|(?P<mail>[\w.+-]+@[\w-]+(?:\.[\w-]+)+)"
)


def local_path(url):
    """File path for a file URL from QML; plain paths are returned unchanged."""
    url = url or ""
    return QUrl(url).toLocalFile() if "://" in url else url


ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")


def error_text(exc):
    """Turn a JSON-RPC error into a readable message."""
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


def rich_text(text, link_color):
    """Escape text and turn URLs and email addresses into links."""
    out = []
    pos = 0
    for m in URL_RE.finditer(text):
        out.append(html.escape(text[pos : m.start()]))
        s = m.group(0)
        if m.group("mail"):
            href = "mailto:" + s
        elif s.startswith("www."):
            href = "https://" + s
        else:
            href = s
        out.append(f'<a style="color:{link_color};" href="{html.escape(href)}">{html.escape(s)}</a>')
        pos = m.end()
    out.append(html.escape(text[pos:]))
    return "".join(out).replace("\n", "<br>").replace("  ", " &nbsp;")


def is_emoji_only(text):
    """True for short messages that consist only of emoji (displayed big, like nheko does)."""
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


def day_label(ts):
    date = QDateTime.fromSecsSinceEpoch(int(ts)).date()
    today = QDate.currentDate()
    if date == today:
        return "Today"
    if date == today.addDays(-1):
        return "Yesterday"
    return QLocale().toString(date, QLocale.FormatType.LongFormat)


def day_key(ts):
    return QDateTime.fromSecsSinceEpoch(int(ts)).date().toJulianDay()


def msg_time(ts):
    return QLocale().toString(QDateTime.fromSecsSinceEpoch(int(ts)).time(), QLocale.FormatType.ShortFormat)


def _short_date(date, weekday):
    """Locale long date with short weekday/month names, minus their trailing periods ("Mi", "Dez")."""
    locale = QLocale()
    fmt = locale.dateFormat(QLocale.FormatType.LongFormat)
    if weekday:
        day = locale.dayName(date.dayOfWeek(), QLocale.FormatType.ShortFormat).rstrip(".")
        fmt = re.sub(r"d{3,4}", f"'{day}'", fmt)
    else:
        fmt = re.sub(r"d{3,4}[,.]?\s*", "", fmt)
    month = locale.monthName(date.month(), QLocale.FormatType.ShortFormat).rstrip(".")
    fmt = re.sub(r"M{3,4}", f"'{month}'", fmt)
    return locale.toString(date, fmt.strip(" ,"))


def full_time(ts):
    """Hover box time, e.g. "Mi, 2. Dez 2026, 14:44:55 CET"."""
    dt = QDateTime.fromSecsSinceEpoch(int(ts))
    return f"{_short_date(dt.date(), True)}, {dt.time().toString('HH:mm:ss')} {dt.timeZoneAbbreviation()}"


def dialog_time(ts):
    """Message info dialog time, without weekday, e.g. "2. Dez 2026 14:44:55 CET"."""
    dt = QDateTime.fromSecsSinceEpoch(int(ts))
    return f"{_short_date(dt.date(), False)} {dt.time().toString('HH:mm:ss')} {dt.timeZoneAbbreviation()}"


def chatlist_time(ts_ms):
    if not ts_ms:
        return ""
    dt = QDateTime.fromMSecsSinceEpoch(int(ts_ms))
    today = QDate.currentDate()
    days = dt.date().daysTo(today)
    locale = QLocale()
    if days == 0:
        return locale.toString(dt.time(), QLocale.FormatType.ShortFormat)
    if 0 < days < 7:
        return locale.dayName(dt.date().dayOfWeek(), QLocale.FormatType.ShortFormat)
    return locale.toString(dt.date(), QLocale.FormatType.ShortFormat)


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
    out = []
    pos = 0
    for m in pattern.finditer(text):
        out.append(html.escape(text[pos : m.start()]))
        out.append(f'<font color="{color}"><b>{html.escape(m.group(0))}</b></font>')
        pos = m.end()
    out.append(html.escape(text[pos:]))
    return "".join(out)


def search_time(ts):
    """Search result time: "14:44" today, "Mo 14:44" this week, else "02.12.26 14:44"."""
    if not ts:
        return ""
    dt = QDateTime.fromSecsSinceEpoch(int(ts))
    locale = QLocale()
    clock = locale.toString(dt.time(), QLocale.FormatType.ShortFormat)
    days = dt.date().daysTo(QDate.currentDate())
    if days == 0:
        return clock
    if 0 < days < 7:
        return f"{locale.dayName(dt.date().dayOfWeek(), QLocale.FormatType.ShortFormat).rstrip('.')} {clock}"
    return f"{locale.toString(dt.date(), QLocale.FormatType.ShortFormat)} {clock}"


def human_size(n):
    n = float(n or 0)
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024
    return ""
