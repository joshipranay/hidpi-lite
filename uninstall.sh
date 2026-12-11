#!/bin/bash
# Completely remove HiDPI Lite and put the monitor back to native.
set -u
LABEL="local.hidpilite"
APP="$HOME/Applications/HiDPI Lite.app"

echo "Quitting HiDPI Lite (this returns the monitor to native)…"
if pgrep -x HiDPILite >/dev/null; then
  pkill -TERM -x HiDPILite
  for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x HiDPILite >/dev/null || break; sleep 0.5; done
  pkill -KILL -x HiDPILite 2>/dev/null || true   # virtual screens die with the process
fi

echo "Removing login item, app, settings and logs…"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$APP"
[ -d "/Applications/HiDPI Lite.app" ] && rm -rf "/Applications/HiDPI Lite.app" 2>/dev/null
defaults delete "$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/Preferences/$LABEL.plist"
rm -f "$HOME/Library/Logs/HiDPILite.log" "$HOME/Library/Logs/.HiDPILite.lock"

# Report
left=0
pgrep -x HiDPILite >/dev/null && { echo "  ! still running"; left=1; }
[ -e "$APP" ] && { echo "  ! app still present"; left=1; }
[ -e "/Applications/HiDPI Lite.app" ] && { echo "  ! /Applications/HiDPI Lite.app still present (drag it to the Bin)"; left=1; }
[ -e "$HOME/Library/LaunchAgents/$LABEL.plist" ] && { echo "  ! login item still present"; left=1; }
defaults read "$LABEL" >/dev/null 2>&1 && { echo "  ! settings still present"; left=1; }
[ $left -eq 0 ] && echo "HiDPI Lite fully removed. No virtual screens, login items or settings remain."
SRC="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
[ -f "$SRC/Package.swift" ] && echo "(The source code in $SRC was left alone.)"
exit 0
