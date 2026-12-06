# Lumen Deskpad Connect

Windows companion for the Lumen iOS Deskpad tool.

## Run

From this folder:

```bash
npm start
```

The start script uses a locally installed Electron runtime. It checks
`DESKPAD_ELECTRON_PATH`, `node_modules/electron`, common local Electron
installs, then `where electron`; it never downloads Node or Electron.

## Build

```bash
npm run build
```

The builder uses the local Electron runtime, local `@electron/asar`, and the
local NSIS toolchain. It writes:

```text
build/Lumen-Deskpad-Connect-1.0.0-setup.exe
```

No environment or toolchain is downloaded by the build script.

## Pairing

1. Launch the app on Windows.
2. Open Lumen on iPhone/iPad.
3. Go to Tools → Deskpad → scan the QR code.
4. The phone checks `/health`, opens the WebSocket, and enters the landscape
   console.

The server listens on the LAN at port `17890` with a per-session token. Nothing
is sent to CloudBase.

## Modules

- Connection / latency / reconnect
- Volume and mute
- Media playback
- Two-way clipboard and saved snippets
- Quick launch (apps, URLs, files)
- Shortcut keys
- Lock / sleep / screenshot / show desktop

Windows may ask for firewall access on first launch. Window control and
synthetic keys may require allowing the app to control this computer.
