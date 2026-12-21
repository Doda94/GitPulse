<p align="center">
  <img src="docs/images/banner.png" alt="GitPulse: your GitHub inbox, review requests and pull requests, in the menu bar" width="100%">
</p>

<p align="center">
  <a href="https://doda94.github.io/GitPulse/"><b>Website</b></a> ·
  <a href="https://github.com/Doda94/GitPulse/releases/latest"><b>Download</b></a> ·
  <a href="#install"><b>Install</b></a>
</p>

<p align="center">
  <a href="https://github.com/Doda94/GitPulse/releases/latest"><img alt="Download the latest release" src="https://img.shields.io/badge/download-latest%20release-2f6be6?logo=github"></a>
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white">
  <img alt="Universal" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-555">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-3da639"></a>
</p>

GitPulse is a native macOS menu bar app for the GitHub work that needs you: unread notifications, pull requests waiting for your review, and the state of your own PRs. New items show up as macOS banners, so you can close the GitHub tab. It started as a replacement for Swarmia's GitHub notifications.

<p align="center">
  <img src="docs/images/inbox-light.png" alt="Inbox tab with unread notifications grouped by day" width="32%">
  <img src="docs/images/reviews-light.png" alt="Reviews tab with PRs waiting for your review" width="32%">
  <img src="docs/images/my-prs-dark.png" alt="My PRs tab in dark mode with CI and review status" width="32%">
</p>

## Features

- **Inbox**: unread GitHub notifications, grouped by day or repo. Mentions, assignments and review requests are highlighted. Opening one marks it read, with 5 seconds to undo.
- **Reviews**: PRs requesting your review (or your team's), with diff size and a **Waiting** chip once they're two days old.
- **My PRs**: your open PRs with CI status, review decision and each reviewer's state at a glance.
- **Banners**: macOS notifications for new threads, review requests and reviews on your PRs. Click one to jump to GitHub. Nothing floods you on first launch.
- **Menu bar count**: a bell with unread inbox items plus pending reviews.
- **Fast to drive**: search across titles, repos, people and `#numbers`; filter by repo or hide drafts; full keyboard control.
- **Liquid Glass** on macOS 26, with material fallbacks back to macOS 13. Light, dark or system appearance.
- **No new tokens**: it reuses your `gh` login. The token stays in memory and is never stored or logged.

<p align="center">
  <img src="docs/images/unified-dark.png" alt="Unified layout in dark mode with collapsible sections" width="32%">
  <img src="docs/images/settings-light.png" alt="Settings" width="32%">
</p>

## Install

GitPulse needs the [GitHub CLI](https://cli.github.com), logged in:

```sh
brew install gh
gh auth login
```

### One command (recommended)

```sh
gh api repos/Doda94/GitPulse/contents/install.sh -H "Accept: application/vnd.github.raw" | bash
```

This downloads the DMG from the [latest release](https://github.com/Doda94/GitPulse/releases/latest), installs `GitPulse.app` into `~/Applications` and launches it. Look for the bell in your menu bar. Run the same command again to update.

Options: `bash -s -- --source` builds from source instead (needs Xcode or the Swift toolchain), and `INSTALL_DIR=/Applications` changes where it goes.

### DMG

Download `GitPulse-<version>.dmg` from [Releases](https://github.com/Doda94/GitPulse/releases), open it and drag **GitPulse** onto **Applications**.

GitPulse is ad-hoc signed but not notarized, so macOS blocks a copy downloaded in a browser the first time you open it. Allow it under **System Settings → Privacy & Security → Open Anyway**, or run:

```sh
xattr -dr com.apple.quarantine /Applications/GitPulse.app
```

The one-command install doesn't hit this.

### From source

```sh
git clone https://github.com/Doda94/GitPulse.git
cd GitPulse
./build.sh install
```

### First launch

1. Click the bell in the menu bar. GitPulse picks up your `gh` login on its own.
2. Allow notifications when macOS asks, or later in **System Settings → Notifications → GitPulse**.
3. Optional: turn on **Launch at login** in Settings (**⋯ → Settings…** or **⌘,**).

For orgs with SAML SSO, authorize the token for the org at <https://github.com/settings/tokens> or with `gh auth refresh`. GitPulse shows an **Authorize SSO** button when GitHub asks for it.

## Using GitPulse

| Key | Action |
| --- | --- |
| `↑` `↓` | Select a row |
| `↩` | Open on GitHub |
| `E` | Mark as read |
| `⌘1` `⌘2` `⌘3` | Inbox, Reviews, My PRs |
| `⌘F` | Search |
| `⌘R` | Refresh |
| `⌘,` | Settings |
| `Esc` | Clear selection or search |

Hover a row for **Mark read**, **Copy link** and **Open**. Right-click for the same plus **Open without marking read**. Mark read waits 5 seconds before telling GitHub, so it can be undone (GitHub can't mark a thread unread again). Quitting sends any pending reads first. A blue dot marks items that are new since you last closed the popover.

**Settings:** poll interval (30s, 1m, 2m, 5m), banners on or off, show CI activity and subscribed threads (hidden by default), layout (floating **Tabs** or one **Unified** feed), row density, grouping (date, repo, none), appearance, launch at login.

<details>
<summary><b>How polling and banners work</b></summary>

- Notifications poll every 60s by default and never faster than GitHub's `X-Poll-Interval`. Polls use `If-Modified-Since`, so 304 responses don't count against the rate limit.
- Reviews and My PRs (GraphQL) refresh every 3 minutes. Everything refreshes when the popover opens.
- A banner fires for new notification threads (or newer activity on one), new review requests, and new reviews by others on your PRs.
- Seen state is kept in UserDefaults. The first fetch of each list is recorded silently, so the first launch doesn't flood you and restarts don't re-notify. Turning banners off still updates the seen state.

</details>

<details>
<summary><b>Troubleshooting</b></summary>

- **No banners:** check **System Settings → Notifications → GitPulse**, or run the diagnostics below, which print `authorization=denied` when banners are off.
- **Bell with a slash:** GitPulse can't authenticate. Run `gh auth status` and `gh auth login`.
- **Slow first load from Login Items or Finder:** the first fetch can take ~10s while `gh` reads the keychain from a GUI context.

```sh
~/Applications/GitPulse.app/Contents/MacOS/GitPulse --diagnose     # bundle id, menu bar item, counts, notification permission
.build/debug/GitPulse --self-test                                  # data layer only: gh path, login, counts, first items
~/Applications/GitPulse.app/Contents/MacOS/GitPulse --test-notification
```

`GITPULSE_DIAGNOSE_DELAY=30` makes `--diagnose` wait longer before printing.

</details>

<details>
<summary><b>Known limitations</b></summary>

- Ad-hoc signed only. Launch at login needs the app in `~/Applications` or `/Applications`.
- **Mark all read** marks every unread thread read on GitHub, including hidden CI and subscribed ones, and GitHub has no API to undo that. It asks for a second click to confirm.
- GraphQL lists show at most 50 PRs per list, and the last 50 reviews per PR.
- Background polls use `If-Modified-Since`, so threads you read elsewhere may linger until the next popover open or manual refresh, which always does a full fetch.
- A review on your PR can produce two banners: one for the review and one for the notification thread GitHub updates. Reviews by GitHub Apps (`Bot` accounts) aren't announced.
- **Reviews** uses `review-requested:@me`, which includes requests to your teams, so it can be broader than GitHub's own "Review requests" tab.
- The count and banners only update while the app is running.

</details>

## Development

```sh
swift build                    # debug build
./build.sh                     # release build -> build/GitPulse.app (ad-hoc signed, no Dock icon)
./build.sh run                 # build and open from build/
./build.sh install             # build, copy to ~/Applications, launch
VERSION=1.1 ./build.sh dmg     # universal build -> build/GitPulse-1.1.dmg
```

Notifications need a real `.app` bundle with a bundle id, which `build.sh` creates.

**Releasing:** `VERSION=1.1 ./build.sh dmg`, then `gh release create v1.1 build/GitPulse-1.1.dmg`. The installer always picks up the latest release.

**Website:** `docs/index.html` is the landing page at <https://doda94.github.io/GitPulse/>, served by GitHub Pages from the `docs/` folder on `main`.

**Screenshots:** `scripts/screenshots.sh` regenerates everything in `docs/images` (README and site images, the 1280×640 link-preview card and the icon) from a demo build (`DEMO=1 ./build.sh`), which shows made-up data and never calls GitHub. Release builds don't include demo mode. The terminal running the script needs Screen Recording permission.

## License

[MIT](LICENSE) © 2026 Marko Dodig
