#!/usr/bin/env bash
# Builds GitPulse.app. Usage: ./build.sh [install|run]
set -euo pipefail

cd "$(dirname "$0")"
APP="build/GitPulse.app"
BUNDLE_ID="com.markododig.GitPulse"

echo "==> swift build -c release"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/GitPulse"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/GitPulse"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleName</key><string>GitPulse</string>
    <key>CFBundleDisplayName</key><string>GitPulse</string>
    <key>CFBundleExecutable</key><string>GitPulse</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "==> Ad-hoc codesign"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"

case "${1:-}" in
  install)
    echo "==> Installing to ~/Applications"
    osascript -e 'quit app "GitPulse"' >/dev/null 2>&1 || true
    pkill -x GitPulse >/dev/null 2>&1 || true
    sleep 1
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/GitPulse.app"
    ditto "$APP" "$HOME/Applications/GitPulse.app"
    open "$HOME/Applications/GitPulse.app"
    echo "Installed and launched ~/Applications/GitPulse.app"
    ;;
  run)
    open "$APP"
    ;;
  "") ;;
  *) echo "Unknown argument: $1 (use install or run)" >&2; exit 1 ;;
esac
