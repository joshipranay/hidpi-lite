# HiDPI Lite

**Make a non-Retina external monitor look like a Retina display on Apple Silicon Macs.**

On a 27" 2560×1440 monitor, macOS gives you two bad choices: native resolution (sharp
but tiny text) or "1920×1080" (bigger but blurry). HiDPI Lite adds a third: everything
at the size of 1920×1080, rendered at 3840×2160 and shrunk onto the panel — big *and*
sharp, the way macOS treats 4K/5K displays.

It is a tiny menu bar app that does only this. No network access, no analytics, no
auto-update. Free and open source (MIT).

> ⚠️ **Please read:** HiDPI Lite uses undocumented Apple features (a "virtual display"
> mirrored onto your monitor). A future macOS update could break it. If your screen
> ever looks wrong, press **⌃⌥⌘0** (Control-Option-Command-zero) to go back to native,
> or quit the app — quitting always restores your monitor. No warranty.

## Requirements
- Mac with Apple Silicon (M1 or later). Tested on an M5 MacBook Air, macOS 27.2.
- An external monitor **without** built-in Retina modes — typically 1440p or 1080p.
  (4K/5K monitors already get Retina modes from macOS; the app ignores them.)

## Install — choose one

### Option A: Download the app (easiest)
1. Go to **[Releases](../../releases/latest)** and download `HiDPI-Lite-<version>.zip`.
2. Double-click the zip, then drag **HiDPI Lite** into your **Applications** folder.
3. Open it. macOS will block it the first time, because it isn't signed with a paid
   Apple developer certificate:
   - Click **Done** (not "Move to Bin").
   - Open **System Settings → Privacy & Security**, scroll down, and next to
     *"HiDPI Lite was blocked…"* click **Open Anyway**, then confirm with your password.
4. A TV icon appears in your menu bar.

### Option B: Build it yourself from source (no security warning)
Needs Apple's free command line tools (`xcode-select --install`, ~1 GB, one time).
```bash
git clone <this repository's URL> hidpi-lite
cd hidpi-lite
bash install.sh
```
This builds the app on your Mac, installs it to `~/Applications`, and starts it.
To update later: `git pull && bash install.sh`.

## Using it
Click the TV icon in the menu bar (filled = sharp scaling on):

| Menu item | What it does |
|---|---|
| **Text size → Larger / … / Native** | Three sharp sizes at 75%, 80% and 87.5% of your monitor's native size (on 2560×1440: looks like 1920×1080, 2048×1152, 2240×1260), or Native (app steps aside). |
| **Refresh rate** | Your monitor's native rate (e.g. 120Hz) or 60Hz (cooler). |
| **Back to native now** | Instantly back to native. Shortcut **⌃⌥⌘0** works from any app. |
| **Launch at login** | On by default. |
| **Open Log…** | Timestamped log, handy for bug reports. |

After every change a **"Keep this display setting?"** box appears on your Mac's own
screen. If you don't click **Keep** within 10 seconds, the previous setting comes back.

Your choice, refresh rate and screen arrangement are remembered per monitor, and
survive sleep, lid close, unplugging and restarts.

**Known limitation:** when switching text size, windows may jump once — macOS briefly
repositions the screen and HiDPI Lite moves it back within about half a second.

## Uninstall
- **If you built from source:** run `bash uninstall.sh` in the project folder.
- **If you downloaded the app:** download [`uninstall.sh`](uninstall.sh) and run
  `bash uninstall.sh` in Terminal, or do it by hand:
  1. Menu bar icon → **Quit HiDPI Lite** (your monitor returns to native).
  2. Drag **HiDPI Lite** from Applications to the Bin.
  3. In Terminal:
     `rm -f ~/Library/LaunchAgents/local.hidpilite.plist; defaults delete local.hidpilite`

## How it works
macOS only offers Retina ("HiDPI") modes to high-density displays. HiDPI Lite creates a
virtual display (private `CGVirtualDisplay` API) that *does* offer Retina modes, and has
your monitor hardware-mirror it. macOS renders at 2× and the display pipeline shrinks
the image to the panel. Display override files were tried first and are ignored on
M4/M5 Macs; see the [CHANGELOG](CHANGELOG.md).

Design choices that keep it stable: one virtual display created once and reused; every
change applied in a single configuration transaction; display events caused by the app
itself are ignored and others are debounced; nothing is re-applied unless the screen
actually differs from what you asked for. All private API declarations live in
`Sources/PrivateShim`.

## Credits
Private API declarations and hotkey code adapted from
[sammcj/force-hidpi](https://github.com/sammcj/force-hidpi) — MIT, © 2026 Sam McLeod.
See `THIRD_PARTY_LICENSE-force-hidpi.txt`.
