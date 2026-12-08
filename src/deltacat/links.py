"""Recognizing Delta Chat links on the command line.

The handled schemes are declared by `data/deltacat.desktop`, installed by packages.
"""

# Invites (openpgp4fpr:) and relay/login codes.
URL_SCHEMES = ("openpgp4fpr", "dcaccount", "dclogin")
# Invite links on the web; accepted on the command line (https: itself isn't claimed).
INVITE_PREFIXES = ("https://i.delta.chat/", "http://i.delta.chat/")


def is_link(arg):
    """True if a command line argument is a Delta Chat link rather than a folder."""
    return arg.strip().lower().startswith(tuple(s + ":" for s in URL_SCHEMES) + INVITE_PREFIXES)
