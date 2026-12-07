# DeltaCat

A Delta Chat desktop client written in Python and Qt Quick (PySide6), styled after
the [nheko](https://nheko-reborn.github.io/) Matrix client.

It talks to Delta Chat core through `deltachat-rpc-client` / `deltachat-rpc-server`.

## Install

```
pip install --user .            # or: pip install --user '.[all]' for QR scanning + portal dialogs
```

Optional extras:

- `qr` – `zxing-cpp` and `numpy` for scanning QR codes with the camera or from images
- `portal` – `PyGObject` for native file dialogs through xdg-desktop-portal

Run from a source checkout without installing:

```
./run [LINK] [--accounts-dir DIR]
```

## Usage

```
deltacat [LINK] [--accounts-dir DIR]
```

- `LINK` – an invite link (`https://i.delta.chat/…`, `openpgp4fpr:…`) or a `dcaccount:` /
  `dclogin:` link. If DeltaCat is already running for that accounts folder,
  the link is passed to the running window instead of starting a second one.
- `--accounts-dir` – the Delta Chat accounts folder; defaults to `~/.local/share/deltacat/accounts`
  (or `$DC_ACCOUNTS_PATH`). Only one app can use an accounts folder at a time.
- `DELTACAT_NO_CAMERA=1` – never use the camera for QR scanning.
- `DELTACAT_NO_MEDIA=1` – never give calls access to microphone or camera.

Settings are stored in `~/.config/deltacat/deltacat.conf`, profiles in
`~/.local/share/deltacat/accounts` and cached images in `~/.cache/deltacat`.

## Packaging

`pyproject.toml` builds a regular wheel (`python3 -m build` or `pip wheel .`). The wheel
installs the `deltacat` command, plus `share/applications/deltacat.desktop`,
`share/icons/hicolor/scalable/apps/deltacat.svg` and
`share/metainfo/chat.deltacat.DeltaCat.metainfo.xml` – the desktop file declares the
`x-scheme-handler/openpgp4fpr`, `dcaccount` and `dclogin` MIME types; installing it (plus
`update-desktop-database`) is all that's needed for DeltaCat to open those links.

Runtime requirements: Python ≥ 3.10, PySide6 ≥ 6.8 (QtQuick, QtSvg, QtMultimedia,
QtNetwork; QtWebEngine and QtWebChannel for calls and webxdc apps – without them the call
buttons are hidden and apps can't be started),
`deltachat-rpc-client` and the `deltachat-rpc-server` binary.

## Features

- nheko layout: profile sidebar, chat list, timeline with grouped messages, dark and light theme
- Profiles: create a chatmail profile (any relay), log in with email (advanced server
  settings), invite/`DCACCOUNT:`/`DCLOGIN:` links, restore a backup, add as second device
- Multiple profiles, unread badges, tray icon, desktop notifications (`notify-send`)
- Sounds for new messages, incoming calls and outgoing calls (each can be switched off), taken
  from the freedesktop sound theme (`sound-theme-freedesktop`); call sounds stop after 60 s
- Messages: replies, editing, reactions, deleting, images, GIFs, files, links, message info;
  audio files and voice messages play right in the chat (play/pause, seek); shared contacts
  show as contact cards to start a chat from
- Search in a chat (search icon or Ctrl+F), "Apps & media" per chat (chat menu, contact info,
  group settings)
- Groups: members, name, topic, picture; contact info; QR code invites and scanning
- Voice and video calls in 1:1 chats (WebRTC, compatible with the other Delta Chat apps)
- [Webxdc](https://webxdc.org) apps: sandboxed (no network), status updates, send to chat,
  file import, realtime channels and app notifications; add apps from the app store
  (configurable, default `https://webxdc.org/apps/` like the Android app) and share them
  with other chats
- Settings: read receipts, media quality, relays, connectivity, storage, backups, second device

## Layout

- `src/deltacat/main.py` – entry point, image providers
- `src/deltacat/backend.py` – `Backend` QObject exposed to QML; wraps the RPC client and core events
- `src/deltacat/settings.py` – profile settings, relays, backups, second device
- `src/deltacat/instance.py` – single instance / link forwarding
- `src/deltacat/calls.py`, `src/deltacat/call/call.html` – calls (signalling via core, WebRTC in QtWebEngine)
- `src/deltacat/sounds.py` – message and call sounds
- `src/deltacat/webxdc.py`, `src/deltacat/xdc/` – webxdc apps (URL scheme, sandbox, `webxdc.js` API)
- `src/deltacat/links.py` – recognizing Delta Chat links on the command line
- `run` – starts DeltaCat from the source checkout
- `src/deltacat/qml/` – the user interface
- `data/` – desktop file, icon and AppStream metadata for packages
