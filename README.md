# DeltaCat

A Delta Chat desktop client written in Python and Qt Quick (PySide6), styled after
the [nheko](https://nheko-reborn.github.io/) Matrix client.

It talks to Delta Chat core through `deltachat-rpc-client` / `deltachat-rpc-server`.

## Usage
Run from a source checkout without installing:

```
./run [LINK] [--accounts-dir DIR]
```

```
deltacat [LINK] [--accounts-dir DIR]
```

- `LINK` – an invite link (`https://i.delta.chat/…`, `openpgp4fpr:…`) or a `dcaccount:` /
  `dclogin:` link. If DeltaCat is already running for that accounts folder,
  the link is passed to the running window instead of starting a second one.
- `--accounts-dir` – the Delta Chat accounts folder; defaults to `~/.local/share/deltacat/accounts`
  (or `$DC_ACCOUNTS_PATH`).
- `DELTACAT_NO_CAMERA=1` – never use the camera for QR scanning.
- `DELTACAT_NO_MEDIA=1` – never give calls access to microphone or camera.

Settings are stored in `~/.config/deltacat/deltacat.conf`, profiles in
`~/.local/share/deltacat/accounts` and cached images in `~/.cache/deltacat`.

## Dependencies

- Python ≥ 3.10
- PySide6 ≥ 6.8 (QtQuick, QtSvg, QtMultimedia, QtNetwork)
  - QtWebEngine and QtWebChannel for calls and webxdc apps – without them the call buttons are hidden and apps can't be started)
- `python-deltachat-rpc-client` and the `deltachat-rpc-server` binary it is calling internally.
- `python-zxing-cpp` and `python-numpy` for scanning QR codes with the camera or from images

## Features

- Material layout similar to nheko
- All the usual stuff
- WebXDC Apps
- Audio / Video Calls in 1:1 chats

All the DeltaChat business logic is implemented in the deltachat-rpc-server (deltachat-core) so this is mostly a frontend.

## Layout

- `src/deltacat/main.py` – entry point, image providers
- `src/deltacat/backend.py` – `Backend` QObject exposed to QML; wraps the RPC client and core events
- `src/deltacat/settings.py` – profile settings, relays, backups, second device
- `src/deltacat/instance.py` – single instance / link forwarding
- `src/deltacat/calls.py`, `src/deltacat/call/call.html` – calls (signalling via core, WebRTC in QtWebEngine)
- `src/deltacat/sounds.py` – message and call sounds
- `src/deltacat/webxdc.py`, `src/deltacat/xdc/` – webxdc apps (URL scheme, sandbox, `webxdc.js` API)
- `src/deltacat/links.py` – recognizing Delta Chat links on the command line
- `src/deltacat/qml/` – the user interface
- `run` – starts DeltaCat from the source checkout
- `data/` – desktop file and AppStream metadata for packages

## Transparency Notice

This project was created making heavy use of AI and manually tested by a human
in an iterative process.
This was deemed acceptable as all the business logic of DeltaChat is provided via
python-deltachat-rpc-client - hence this is only a front end.
