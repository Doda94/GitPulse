# GitPulse

A native macOS menu bar app that surfaces your GitHub notifications, review requests and open PRs, with macOS banners for anything new. Built as a replacement for Swarmia's GitHub notification features.

## Requirements

- macOS 13+ (Xcode / Swift 5.9+ toolchain only to build from source)
- The GitHub CLI (`gh`) installed and logged in (`gh auth login`). GitPulse runs `gh auth token` and calls the GitHub API directly; the token is kept in memory only and never stored or logged.
- For orgs with SAML SSO, authorize the token for the org (https://github.com/settings/tokens, or `gh auth refresh`). GitPulse shows an "Authorize SSO" button when GitHub reports it.

## Install

With `gh` logged in, one command installs to `~/Applications` and launches it:

```sh
gh api repos/Doda94/GitPulse/contents/install.sh -H "Accept: application/vnd.github.raw" | bash
```

It downloads the DMG from the latest GitHub release, or clones and builds from source if there is no release (pass `--source` to always build; `INSTALL_DIR=/Applications` to change the destination).

Or download `GitPulse-<version>.dmg` from Releases and drag the app to Applications. The app is ad-hoc signed, not notarized, so a browser-downloaded copy is blocked on first open: allow it under System Settings → Privacy & Security → Open Anyway, or run `xattr -dr com.apple.quarantine /Applications/GitPulse.app`. The install script avoids this.

## Build

```sh
swift build                 # debug build
./build.sh                  # release build -> build/GitPulse.app (ad-hoc signed)
./build.sh install          # build, copy to ~/Applications, launch
./build.sh run              # build and open from build/
VERSION=1.0 ./build.sh dmg  # universal build -> build/GitPulse-1.0.dmg
```

To publish a release the installer can find: `gh release create v1.0 build/GitPulse-1.0.dmg`.

A real `.app` bundle with a bundle id is required for macOS notifications; `build.sh` creates it (`LSUIElement=true`, no Dock icon).

## Lists

- **Inbox**: unread GitHub notifications (`GET /notifications`). `ci_activity` and `subscribed` are hidden by default. Clicking a row opens it and marks the thread read.
- **Reviews**: open PRs requesting your review, with diff size and a "Waiting" chip after two days.
- **My PRs**: your open PRs with draft badge, CI status (`statusCheckRollup`), review decision and per-reviewer state.

Shown as a floating tab bar (Tabs) or one feed with collapsible sections (Unified). Search covers titles, repos, people and PR numbers; the filter menu picks repositories or hides drafts. A blue dot marks items newer than the last time the popover closed.

Hover a row for Mark read, Copy link and Open; right-click for the same plus Open without marking read. Mark read waits 5 seconds before telling GitHub so it can be undone (GitHub can't mark a thread unread); quitting sends pending reads first.

Keys: ↑/↓ select, ↩ open, E mark read, ⌘1–⌘3 tabs, ⌘F search, ⌘R refresh, ⌘, settings, Esc clear.

On macOS 26+ the controls use Liquid Glass; older systems fall back to materials.

The menu bar icon is a bell with a count of unread inbox items plus pending reviews (`bell.slash` on auth errors).

## Self test

```sh
.build/debug/GitPulse --self-test
```

Runs the data layer headlessly and prints gh path, login, counts and the first items with their URLs. Exits non-zero on auth errors.

`--test-notification` posts a test banner about 2 seconds after launch (also available in Settings).

`--diagnose` (run the binary inside the installed bundle) prints the bundle id, the status item's on-screen frame, the store's counts and the macOS notification permission, then exits. `GITPULSE_DIAGNOSE_DELAY=30` waits longer before printing:

```sh
~/Applications/GitPulse.app/Contents/MacOS/GitPulse --diagnose
```

If banners never appear, check System Settings → Notifications → GitPulse; `--diagnose` reports `authorization=denied` when they are off.

## Polling and settings

Notifications poll every 60s by default (30/60/120/300), never faster than GitHub's `X-Poll-Interval`, using `If-Modified-Since` (304s are free). GraphQL (reviews, my PRs) refreshes every 3 minutes, and everything refreshes when the popover opens. Settings (⋯ menu or ⌘,): poll interval, macOS notifications on/off, show CI/subscribed, layout (Tabs/Unified), rows (Comfortable/Compact), group by (Date/Repo/None), appearance (System/Light/Dark), launch at login.

## How notifications work

New notification threads (or threads with newer activity), new review requests, and new reviews by others on your PRs trigger a banner; clicking it opens the item on GitHub. Seen state is stored in UserDefaults, and the first successful fetch of each category is seeded silently, so there is no flood on first launch and restarts do not re-notify. Turning "Show notifications" off still updates the seen state.

## Known limitations

- Ad-hoc signed only; Launch at login needs the app in `~/Applications` or `/Applications`.
- "Mark all read" marks every unread thread read on GitHub, including hidden CI/subscribed ones, and GitHub has no API to mark them unread again. It asks for a second click to confirm.
- GraphQL lists show at most 50 PRs per list; reviews are the last 50 per PR.
- Background polls use `If-Modified-Since`, so threads you read elsewhere (github.com, email) may linger until the next popover open or manual refresh, which always does a full fetch.
- A review on your PR can produce two banners: one for the review itself and one for the notification thread GitHub updates on the PR. Reviews by GitHub Apps (`Bot` accounts) are not announced; machine users that are regular accounts are.
- Review Requests uses `review-requested:@me`, which includes requests to your teams (GitHub's web "Review requests" tab can be narrower).
- From Login Items / Finder the first fetch can take ~10s (gh reading the keychain from a GUI context).
- Menu bar icon count and banners only update while the app is running.
