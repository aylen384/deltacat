"""Recognizing Delta Chat links on the command line.

Menu entry, icon and link-handler registration are not done by the app: distribution
packages install `data/deltacat.desktop` (which declares the handled schemes).
"""

# Delta Chat link schemes DeltaCat handles: invites (openpgp4fpr:) and relay/login codes.
URL_SCHEMES = ("openpgp4fpr", "dcaccount", "dclogin")
# Invite links on the web; accepted on the command line (https: itself isn't claimed).
INVITE_PREFIXES = ("https://i.delta.chat/", "http://i.delta.chat/")


def is_link(arg):
    """True if a command line argument is a Delta Chat link rather than a folder."""
    low = arg.strip().lower()
    return low.startswith(tuple(s + ":" for s in URL_SCHEMES)) or low.startswith(INVITE_PREFIXES)
