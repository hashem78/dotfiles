---
name: mirroring-android-screen-to-mac
description: Use when the user asks to show, mirror, cast or control an Android phone's screen on the Mac, to hear the phone's sound on the Mac, or to keep the phone screen off while the mirror stays on. Also use when `adb pair` fails with "protocol fault (couldn't read status message)", `adb connect` fails with "No route to host", scrcpy dies with "dyld: Library not loaded ... libx265", or `adb` is "command not found" on the Mac.
---

# Mirroring an Android Phone to the Mac over Wireless adb

scrcpy over wireless debugging, at the phone's native resolution and top refresh rate, with sound. Mac only.

## Setup facts on this Mac

| Thing | Where |
|---|---|
| scrcpy | Homebrew, `/opt/homebrew/bin/scrcpy` |
| adb | Android SDK, `~/Library/Android/sdk/platform-tools/adb`. It is not on `PATH`, and no Homebrew adb is installed. Point scrcpy at it with `ADB`; do not install a second adb. |
| Phone | Galaxy S24, SM-S921B: 1080x2340, 120 Hz, hardware HEVC `c2.exynos.hevc.encoder`. AV1 on it is software only. |

```bash
export ADB="$HOME/Library/Android/sdk/platform-tools/adb"
export PATH="$HOME/Library/Android/sdk/platform-tools:$PATH"
```

## Connect

1. Check first: `adb devices -l`. A paired phone on the same Wi-Fi reconnects by itself over mDNS and shows as `adb-<serial>-<id>._adb-tls-connect._tcp device`. If it is listed, skip to Mirror.
2. Not paired yet: the user turns on Settings > Developer options > Wireless debugging, taps "Pair device with pairing code", and gives the IP, pairing port and code. Run `adb pair <ip>:<pairing-port> <code>`.
3. Find the connect port with `adb mdns services` (`_adb-tls-connect._tcp` row). It differs from the pairing port and changes each time Wireless debugging restarts. `adb connect <ip>:<connect-port>` only if mDNS did not connect it.

## Mirror

Check the encoders once per new phone: `scrcpy --list-encoders`. Pick the `(hw)` h265 encoder; fall back to h264 when there is none. Run as a background task:

```bash
scrcpy --video-codec=h265 --video-encoder=c2.exynos.hevc.encoder \
  --video-bit-rate=40M --max-fps=120 --max-size=0 --video-buffer=0 \
  --audio-codec=opus --stay-awake --turn-screen-off --always-on-top
```

- `--always-on-top` is the only way to pin the window: AeroSpace has no always-on-top command, and its floating windows still fall behind others.

- Sound is on by default (Android 11 and later); the phone's own speaker goes quiet while scrcpy forwards it.
- `--turn-screen-off` keeps the phone dark and the mirror live. In the window, Cmd+O turns the phone screen off and Cmd+Shift+O turns it on. The power button locks the phone, so the mirror shows the lock screen.
- `--max-fps` matches the phone's top rate (`adb shell dumpsys display | grep -oE "fps=[0-9.]+" | sort -u`).
- With more than one device listed, add `-s <serial>` from `adb devices`.

## Traps

| Symptom | Cause and fix |
|---|---|
| `dyld: Library not loaded: .../libx265.<n>.dylib` from scrcpy | Homebrew moved x265 on and the old ffmpeg still links the removed one. `brew upgrade ffmpeg scrcpy`. |
| `adb pair`: `protocol fault (couldn't read status message)`, then `adb connect`: `No route to host` | The running adb server cannot reach the local network, though the Mac itself can (`ping` and `nc -z <ip> <port>` succeed). `adb kill-server`, `adb start-server`, then pair again with the same code while the pairing popup is still open. |
| `adb connect <ip>:<pairing-port>` fails | The pairing port is not the connect port. Read the connect port from `adb mdns services`. |
| Mirror lags or stutters | Wi-Fi round trip was 160 to 190 ms on 2026-12-15, where a LAN gives under 10 ms. Turn off battery saver on the phone, move closer to the router, then lower `--video-bit-rate` to 20M. |
