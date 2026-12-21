#!/usr/bin/env bash
# Builds GitPulse.app. Usage: ./build.sh [install|run|dmg]
#   (none)   release build -> build/GitPulse.app
#   install  build, copy to ~/Applications, launch
#   run      build and open from build/
#   dmg      universal (arm64 + x86_64) build -> build/GitPulse-<version>.dmg
# VERSION=1.2 ./build.sh dmg sets the bundle version (default: 1.0).
# DEMO=1 ./build.sh compiles in the --demo mode used for README screenshots; never ship that build.
set -euo pipefail

cd "$(dirname "$0")"
APP="build/GitPulse.app"
BUNDLE_ID="com.markododig.GitPulse"
VERSION="${VERSION:-1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"

SWIFT_ARGS=(-c release)
if [[ "${1:-}" == "dmg" ]]; then
  [[ -z "${DEMO:-}" ]] || { echo "Refusing to package a DEMO build" >&2; exit 1; }
  SWIFT_ARGS+=(--arch arm64 --arch x86_64)
fi
[[ -z "${DEMO:-}" ]] || SWIFT_ARGS+=(-Xswiftc -DDEMO)

echo "==> swift build ${SWIFT_ARGS[*]}"
swift build "${SWIFT_ARGS[@]}"
BIN="$(swift build "${SWIFT_ARGS[@]}" --show-bin-path)/GitPulse"

echo "==> Assembling $APP ($VERSION, build $BUILD_NUMBER)"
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
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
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
  dmg)
    DMG="build/GitPulse-${VERSION}.dmg"
    STAGE="build/dmg-stage"
    echo "==> Creating $DMG"
    rm -rf "$STAGE" "$DMG"
    mkdir -p "$STAGE"
    ditto "$APP" "$STAGE/GitPulse.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "GitPulse" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGE"
    echo "Built $DMG"
    ;;
  "") ;;
  *) echo "Unknown argument: $1 (use install, run or dmg)" >&2; exit 1 ;;
esac
