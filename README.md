# Parallel

A small macOS menu bar app that shows the current time for you and the people you care about.

- Each person gets a 24-hour line: solid for working hours (9am–6pm weekdays), dashes for mornings and evenings, dots for night.
- Click or drag along any line to see that time for everyone; release to snap back to now.
- Pick a layout: My now (centered on the current time), My day (your midnight to midnight), or All days (each person's own midnight to midnight).
- Add people by searching for any city; the time zone is looked up automatically.

## Install

```sh
brew install --cask alitorbati/tap/parallel
```

Or download `Parallel.dmg` from the [website](https://alitorbati.github.io/parallel) and drag Parallel to Applications.

Parallel updates itself: it checks about once a day and asks before installing (or installs automatically if you choose). To start it at login, add it under System Settings → General → Login Items.

## Build

Requires macOS 14+ and the Xcode Command Line Tools (full Xcode not needed).

```sh
./build.sh
open Parallel.app
```

`build.sh` makes a universal (Apple Silicon + Intel) app, signed ad hoc for local use. The first build downloads the [Sparkle](https://sparkle-project.org) update framework into `vendor/`. `release.sh` builds with `RELEASE=1`, which signs with your Developer ID.

## Release

1. Bump `VERSION`.
2. Run `./release.sh`. It builds, signs and notarizes the app and a disk image, adds the release to the update feed (`website/appcast.xml`), and updates the cask in `../homebrew-tap`.
3. Run the publish commands it prints (tag, GitHub release, push the tap, then push the feed).

More detail (prerequisites, checks, toolchain notes) is in [CLAUDE.md](CLAUDE.md).

Notarization needs credentials stored once with:

```sh
xcrun notarytool store-credentials ticks-notary --apple-id <email> --team-id <TEAM ID>
```
