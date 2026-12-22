# HiDPI Lite — Changelog

## 0.5.0 — Friendlier menu (2026-12-22)
- Every text size now has a name (Larger, Medium, Smaller, Native) and a colour icon whose
  letter shrinks with the size; the "looks like" resolution moved to a second line.
- The top line says in words whether sharp text is on, with the monitor's name below.
- "Launch at login" and "Open Log…" moved into a Settings submenu.

## 0.4.0 — Ready to share (2026-12-11)
- Text sizes now scale with each monitor's native resolution (75%, 80%, 87.5%), so they
  make sense on any non-Retina panel. On a 2560×1440 panel they are unchanged:
  1920×1080, 2048×1152, 2240×1260. Saved choices from earlier versions are migrated.
- Sizes whose Retina backing would exceed 6720 px (the M4/M5 limit) are greyed out.
- Startup logs which monitors were found and their available sizes.
- `install.sh` checks for Apple's command line tools; `uninstall.sh` also removes a copy
  in /Applications.

## 0.3.1 — Login item fix (2026-12-11)
- Fix: the app did not start after a restart once the user's home folder had been
  renamed. The login item stored a fixed path and launchd failed with EX_CONFIG. It now
  launches by bundle ID (`open -b local.hidpilite`), which works wherever the app lives.

## 0.3.0 — Steps 4 & 5: safety net + daily-use features (2026-12-09)
- "Keep this display setting?" 10-second countdown after each preset or refresh change,
  shown on the MacBook screen; reverts to the previous setting unless you click Keep.
- Fix: Keep/Revert respond to the first click (a background app's window otherwise
  swallowed the first click; one test click was missed).
- Panic shortcut ⌃⌥⌘0 → native, from any app (Carbon hotkey; no Accessibility permission).
- Fix: macOS moved the screen to the right of the MacBook on every size change for ~3 s;
  the position is now corrected 0.3 s after the change.
- Launch at login (LaunchAgent with no KeepAlive), on by default, toggle in the menu.
- First run defaults to "Looks like 1920×1080"; last preset/refresh remembered per monitor.
- `install.sh` and `uninstall.sh` (full removal + leftover check); README.

## 0.2.0 — Step 2 & 3: sharp scaling + stability (2026-12-09)
- Sharp presets via ONE virtual screen per monitor, created once and kept; preset and
  refresh changes only switch its mode. (Old build recreated it repeatedly → blanking,
  "CGVirtualDisplay creation failed".)
- Every change is a single configuration transaction. Callbacks caused by our own
  changes are ignored for 2.5 s; others are debounced 1.5 s; then desired vs actual is
  compared and nothing happens if they match (idempotent apply). Two failures in a row
  revert to native instead of retrying forever.
- Arrangement: never forces the scaled screen to be main or to (0,0). Position is stored
  per monitor as "side of the MacBook + offset + who has the menu bar", so it survives
  preset size changes and restarts. Changes you make in System Settings are adopted.
- Mac sleep and screen sleep pause the app; one clean check 3 s after wake.
  Unplugging removes the virtual screen; replugging restores the last preset.
- Quit (or kill) always returns the monitor to native.
- Fix: a mirrored monitor reports a different mode list, so it was wrongly treated as
  unplugged. Known monitors are now tracked by vendor/model/serial while mirrored.
- Fix: a mirrored monitor reports the virtual screen's mode as its own, which made the
  success check fail; that check now only looks at the virtual screen.
- Fix: macOS can re-place a screen whose size changed in the same transaction; the
  post-apply check now restores the saved position (origin-only, no blanking).

## 0.1.0 — Step 1: menu bar app + detection (2026-12-09)
- New app (replaces the force-hidpi fork). Menu bar only, no Dock icon.
- Detects external displays that lack useful HiDPI modes using the panel's
  **native** resolution from its mode list (IOKit native flag), never the current
  mode. Fixes old bug 4 (Acer not found when set to 1920×1080).
- Timestamped log at `~/Library/Logs/HiDPILite.log` (old log had no timestamps,
  which made the flicker loop hard to prove).
- Single-instance lock; a second copy exits with code 0 so it can never cause a
  launchd restart loop (the old login item restarted the app on every error).
- All private Apple APIs isolated in `Sources/PrivateShim` with source notes.
- Investigation notes: macOS display override files are read on the M5 (the
  product name was applied) but their extra HiDPI resolutions are ignored, so
  the override approach was dropped in favour of virtual display + mirroring.
