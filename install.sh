#!/usr/bin/env bash
# Installs GitPulse into ~/Applications and launches it.
#
#   gh api repos/Doda94/GitPulse/contents/install.sh -H "Accept: application/vnd.github.raw" | bash
#
# Downloads the DMG from the latest GitHub release. If there is no release, or with
# --source, it clones the repo and builds it (needs Xcode or the Swift toolchain).
# INSTALL_DIR=/Applications overrides the destination.
set -euo pipefail

REPO="Doda94/GitPulse"
INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
FROM_SOURCE=0
[[ "${1:-}" == "--source" ]] && FROM_SOURCE=1

say() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || die "GitPulse is a macOS app."
command -v gh >/dev/null || die "GitPulse needs the GitHub CLI. Install it (brew install gh), run 'gh auth login', then re-run this."
gh auth status >/dev/null 2>&1 || die "gh is not logged in. Run 'gh auth login', then re-run this."

TMP="$(mktemp -d)"
MOUNT=""
cleanup() {
  [[ -n "$MOUNT" ]] && hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT

quit_running() {
  osascript -e 'quit app "GitPulse"' >/dev/null 2>&1 || true
  pkill -x GitPulse >/dev/null 2>&1 || true
  sleep 1
}

install_from_source() {
  command -v swift >/dev/null || die "Building from source needs Xcode or the Swift toolchain (xcode-select --install)."
  say "Cloning $REPO"
  gh repo clone "$REPO" "$TMP/src" -- --depth 1 --quiet
  say "Building (this takes a minute)"
  (cd "$TMP/src" && ./build.sh)
  APP_SRC="$TMP/src/build/GitPulse.app"
}

install_from_release() {
  say "Downloading the latest release of $REPO"
  if ! gh release download --repo "$REPO" --pattern 'GitPulse-*.dmg' --dir "$TMP" >/dev/null 2>&1; then
    return 1
  fi
  local dmg
  dmg="$(ls "$TMP"/GitPulse-*.dmg | head -1)"
  MOUNT="$TMP/mnt"
  mkdir -p "$MOUNT"
  hdiutil attach "$dmg" -nobrowse -readonly -quiet -mountpoint "$MOUNT"
  APP_SRC="$MOUNT/GitPulse.app"
}

APP_SRC=""
if [[ $FROM_SOURCE -eq 1 ]]; then
  install_from_source
elif ! install_from_release; then
  say "No release DMG found, building from source instead"
  install_from_source
fi
[[ -d "$APP_SRC" ]] || die "GitPulse.app not found in the download."

say "Installing to $INSTALL_DIR/GitPulse.app"
quit_running
mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/GitPulse.app"
ditto "$APP_SRC" "$INSTALL_DIR/GitPulse.app"
# The app is ad-hoc signed, not notarized; drop the quarantine flag so Gatekeeper lets it open.
xattr -dr com.apple.quarantine "$INSTALL_DIR/GitPulse.app" 2>/dev/null || true

open "$INSTALL_DIR/GitPulse.app"
say "Done. GitPulse is running in your menu bar (bell icon)."
