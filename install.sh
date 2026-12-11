#!/bin/bash
# Build HiDPI Lite and install it to ~/Applications, then (re)launch it.
set -euo pipefail
cd "$(dirname "$0")"
APP="$HOME/Applications/HiDPI Lite.app"
VERSION="0.4.0"

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
  echo "Apple's command line tools are needed to build HiDPI Lite."
  echo "Run:  xcode-select --install   (a ~1 GB download), then run this script again."
  exit 1
fi
if [ "$(uname -m)" != "arm64" ]; then echo "HiDPI Lite supports Apple Silicon Macs only."; exit 1; fi

echo "Building…"
swift build -c release 2>&1 | grep -Ev 'search path .* not found' || true
BIN="$(swift build -c release --show-bin-path)/HiDPILite"
[ -x "$BIN" ] || { echo "Build failed"; exit 1; }

# Stop a running copy so we can replace it (it restores native on quit).
pkill -x HiDPILite 2>/dev/null && sleep 2 || true

mkdir -p "$HOME/Applications"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/HiDPILite"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.hidpilite</string>
  <key>CFBundleName</key><string>HiDPI Lite</string>
  <key>CFBundleExecutable</key><string>HiDPILite</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Includes code adapted from force-hidpi (MIT, Sam McLeod).</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1   # ad-hoc local signature, no Apple account
open "$APP"
echo "Installed and started: $APP"
