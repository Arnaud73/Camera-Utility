# Camera Utility

A small macOS app that sets a camera's date and time over USB, built on [libgphoto2](http://www.gphoto.org/). It can also edit the owner, artist and copyright stored in the camera, and shows the battery level, shutter count, firmware and serial number when the camera provides them.

The app adapts to what each model exposes. Its interface is currently in French only.

## Build

You need macOS 14 or later, Xcode and libgphoto2 (`brew install libgphoto2`).

```bash
./scripts/build-app.sh
open "build/Camera Utility.app"
```

The app uses the library installed by Homebrew, so it will not run on a Mac without libgphoto2.

To change the icon, edit `scripts/make-icon.swift`, then run:

```bash
swift scripts/make-icon.swift build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
```

## Command line

The app relies on `camera-clock`, which also works on its own:

```bash
"build/Camera Utility.app/Contents/Helpers/camera-clock" status
"build/Camera Utility.app/Contents/Helpers/camera-clock" sync
"build/Camera Utility.app/Contents/Helpers/camera-clock" set ownername "First Last" copyright "(c) First Last"
```

- `status` changes nothing on the camera.
- `sync` writes the Mac's time, reconnects and reads the time back to check it.
- `set` does the same for `ownername`, `artist` and `copyright`. Accents are stripped and other non-ASCII characters are rejected.

## Design notes

- **No `syncdatetime`.** In libgphoto2 2.5.34, this setting writes UTC to Canon EOS cameras instead of local time.
- **`TZ=UTC` in `camera-clock`.** The local time conversion in libgphoto2 2.5.34 fails on macOS during daylight saving time. We make it a no-op, and `WallClock` applies the Mac's time zone.
- **`ptpcamerad`.** This macOS service can hold the camera. If it blocks the connection, `camera-clock` kills it and retries, because it ignores a normal stop request on macOS 27. macOS restarts it on demand. An import running in Photos would be interrupted.

## Tested cameras

| Camera | Read | Set the time | Owner, artist, copyright |
|---|---|---|---|
| Canon EOS 5D Mark II (firmware 2.1.2) | works (2026-12-23) | works (2026-12-23) | reading works (2026-12-23), writing not tested |
| Canon EOS 70D | not tested | not tested | not tested |
| Canon EOS 30D | not tested | not tested | not tested |

## Tests

```bash
swift test
```
