# Ticks

A small macOS menu bar app that shows the current time for you and your coworkers.

- Each person gets a 24-hour line: solid for working hours (9am–6pm weekdays), dashes for mornings and evenings, dots for night.
- Click or drag along any line to see that time for everyone; release to snap back to now.
- Toggle between a view centered on now and a full-day (midnight to midnight) view.
- Add coworkers by searching for any city; the time zone is looked up automatically.

## Install

```sh
brew install --cask alitorbati/tap/ticks
```

To start it automatically, add Ticks under System Settings → General → Login Items.

## Build

Requires macOS 14+ and the Xcode Command Line Tools (full Xcode not needed).

```sh
./build.sh
open Ticks.app
```

`build.sh` makes a universal (Apple Silicon + Intel) app. It signs with your Developer ID if one is in your Keychain, otherwise ad hoc.

## Release

1. Bump `VERSION`.
2. Run `./release.sh`. It builds, signs, notarizes with Apple, zips the app, and updates the cask in `../homebrew-tap`.
3. Run the publish commands it prints (tag, GitHub release, push the tap).

Notarization needs credentials stored once with:

```sh
xcrun notarytool store-credentials ticks-notary --apple-id <email> --team-id <TEAM ID>
```
