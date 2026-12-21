#!/usr/bin/env bash
# Regenerates the README images in docs/images from a demo build (made-up data, no network).
# Needs Screen Recording permission for the terminal running it. Leaves a demo build in
# build/GitPulse.app; run ./build.sh afterwards for a normal one.
# Usage: scripts/screenshots.sh [--no-build]
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="docs/images"
BIN="build/GitPulse.app/Contents/MacOS/GitPulse"
mkdir -p "$OUT"

[[ "${1:-}" == "--no-build" ]] || DEMO=1 ./build.sh >/dev/null

# shot <file> <window flag> [-key value ...]
shot() {
  local file="$1" mode="$2"; shift 2
  local log; log="$(mktemp)"
  # Defaults are pinned so the user's own settings don't leak into the images.
  "$BIN" -appearance light -layout tabs -density comfortable -grouping date -showCIAndSubscribed NO -pollInterval 60 -showNotifications YES \
    -AppleLocale en_US -AppleLanguages "(en)" \
    "$@" "$mode" --demo >"$log" 2>/dev/null &
  local pid=$!
  local id=""
  for _ in $(seq 50); do
    id="$(sed -n 's/^WINDOW //p' "$log")"
    [[ -n "$id" ]] && break
    sleep 0.1
  done
  [[ -n "$id" ]] || { kill "$pid" 2>/dev/null; echo "no window for $file" >&2; exit 1; }
  sleep 2.5 # let SwiftUI and the glass settle
  screencapture -x -o -l"$id" "$OUT/$file"
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  rm -f "$log"
  echo "  $OUT/$file"
}

echo "==> Capturing"
"$BIN" --export-icon "$OUT/icon.png" --demo && echo "  $OUT/icon.png"
shot banner.png        --banner
shot social.png        --social
shot inbox-light.png   --showcase -demoSelect 3
shot reviews-light.png --showcase -demoTab reviews
shot my-prs-dark.png   --showcase -demoTab myPRs -appearance dark
shot unified-dark.png  --showcase -layout unified -appearance dark
shot settings-light.png --showcase -demoSettings YES
shot hero.png          --showcase -demoTransparent YES

# Link previews want 1280x640 and a small file; the capture is 2x.
sips -z 640 1280 "$OUT/social.png" >/dev/null
echo "==> Done"
