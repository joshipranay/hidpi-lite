# HiDPI Lite

**Your monitor isn't blurry. Your Mac's scaling is.**

HiDPI Lite is a free menu bar app that makes text on a 1440p monitor big enough to read *and* sharp.

### [⬇ Download for Mac](https://github.com/joshipranay/hidpi-lite/releases/latest)

Free and open source. For Apple Silicon Macs (M1 or later).

![The same text before and with HiDPI Lite: blurry on the left, sharp on the right](images/before-after.png)

## Is this for you?

If you plug a Mac into a 27" 1440p monitor, macOS makes you choose:

| Your options | Comfortable size | Sharp |
|---|:---:|:---:|
| Monitor's native size | ✗ tiny | ✓ |
| macOS "1920×1080" | ✓ | ✗ blurry |
| **HiDPI Lite** | **✓** | **✓** |

It helps most on monitors that are not Retina, such as 1440p. 4K and 5K monitors already get sharp scaling from macOS, so you don't need it there.

## One small menu

![The HiDPI Lite menu with Larger, Medium, Smaller and Native text sizes](images/menu.png)

- **Three sharp text sizes**, plus your monitor's normal setting.
- **Keeps your refresh rate**, such as 120Hz.
- **Remembers your setup** for each monitor, including where it sits next to your Mac.
- **Hard to get stuck.** Every change undoes itself after 10 seconds unless you click **Keep**, and **⌃⌥⌘0** (Control-Option-Command-zero) takes you back to normal from any app.
- **Private.** No network access, no tracking.

## Install

1. **[Download the latest version](https://github.com/joshipranay/hidpi-lite/releases/latest)** and double-click the zip.
2. Drag **HiDPI Lite** into your **Applications** folder and open it.
3. macOS will block it the first time. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

A small screen icon appears in your menu bar. Click it and pick a size.

**Why does macOS block it?** Apple charges developers a yearly fee to have apps checked, and this free app hasn't been through that. If you'd rather not bypass the warning, you can build the app from its source code (below).

## Good to know

- **It relies on undocumented Apple features**, so a future macOS update could break it. If the screen ever looks wrong, press **⌃⌥⌘0** or quit the app; quitting restores your monitor. There is no warranty.
- **Windows may jump for a moment** when you change size.
- **Tested on** an M5 MacBook Air with macOS 27.2 and one 27" 1440p Acer monitor. If you try another setup, please [tell me how it went](https://github.com/joshipranay/hidpi-lite/issues).

## More details

<details>
<summary><b>What each menu item does</b></summary>

| Menu item | What it does |
|---|---|
| **Larger, Medium, Smaller** | Sharp text at 75%, 80% or 87.5% of your monitor's native size. On a 2560×1440 monitor that looks like 1920×1080, 2048×1152 or 2240×1260. |
| **Native** | Your monitor's normal setting. The app steps aside. |
| **Refresh rate** | Your monitor's fastest rate, or 60Hz to run cooler. |
| **Back to native now** | Same as pressing ⌃⌥⌘0. |
| **Settings** | Launch at login (on by default) and the log, which helps with bug reports. |

</details>

<details>
<summary><b>Build it from source</b></summary>

You need Apple's free command line tools (`xcode-select --install`, about 1 GB, one time).

```bash
git clone https://github.com/joshipranay/hidpi-lite.git
cd hidpi-lite
bash install.sh
```

This builds the app on your Mac, installs it in `~/Applications` and starts it, with no security warning. To update later, run `git pull && bash install.sh`.

</details>

<details>
<summary><b>Uninstall</b></summary>

If you built it from source, run `bash uninstall.sh` in the project folder.

If you downloaded it:

1. Click the menu bar icon and choose **Quit HiDPI Lite**. Your monitor goes back to normal.
2. Drag **HiDPI Lite** from Applications to the Bin.
3. To remove its settings too, run this in Terminal:

```bash
rm -f ~/Library/LaunchAgents/local.hidpilite.plist; defaults delete local.hidpilite
```

</details>

<details>
<summary><b>How it works</b></summary>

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

</details>

## Credits

Private API declarations and hotkey code adapted from
[sammcj/force-hidpi](https://github.com/sammcj/force-hidpi) — MIT, © 2026 Sam McLeod.
See `THIRD_PARTY_LICENSE-force-hidpi.txt`. HiDPI Lite is MIT licensed; see [LICENSE](LICENSE).
