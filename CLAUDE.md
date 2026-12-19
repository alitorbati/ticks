# Parallel: notes for agents

A macOS menu bar app (SwiftUI `MenuBarExtra`) showing the local time for the user and the people they add on a 24-hour line. The whole app is `Parallel.swift`; there is no Xcode project.

## Build and run locally

```sh
./build.sh          # universal (arm64 + x86_64) Parallel.app, signed ad hoc (no Keychain prompts)
pkill -x Parallel; open Parallel.app
```

The released copy lives in `/Applications/Parallel.app` (installed by Homebrew). Quit it before running a local build so only one is in the menu bar.

The app icon is `packaging/AppIcon.icns`, drawn by `tools/icon.swift` (the website favicon's line-and-dot mark, white on black). After changing the drawing, run `tools/make-icon.sh`.

## Auto-updates (Sparkle)

The app updates itself with [Sparkle](https://sparkle-project.org) 2.11.0, downloaded (checksum-pinned) into `vendor/` by `tools/fetch-sparkle.sh`; `build.sh` links it, bundles it in `Contents/Frameworks` (minus the XPC services, which only sandboxed apps need) and signs it inside out.

- Behavior (set in `build.sh`'s Info.plist): checks `https://alitorbati.github.io/parallel/appcast.xml` about once a day without asking first, asks before installing, and its update window offers "Automatically download and install updates in the future". The gear menu has Check for Updates…. `UpdatesDelegate` brings the update window to the front, since the app lives in the menu bar.
- Updates must be signed with the Sparkle EdDSA key: private half in the login Keychain (`generate_keys --account parallel`), public half is `PUBLIC_ED_KEY` in `build.sh`. Losing the private key means existing installs can't be updated; it should be backed up (export with `vendor/Sparkle-2.11.0/bin/generate_keys --account parallel -x <file>`).
- The feed is `website/appcast.xml`, written by `tools/appcast.py` during `release.sh` and published with the website.
- To test an update locally: build two versions (`VERSION=x RELEASE=1 ./build.sh`), make a disk image of the newer one, sign it with `sign_update --account parallel`, serve a test appcast on `http://127.0.0.1`, point the older copy at it with `defaults write com.alitorbati.parallel SUFeedURL <url>` (and `SULastCheckTime` in the past to check on launch). Delete `SUFeedURL` afterwards.

## Toolchain constraints

- Only the Xcode **Command Line Tools** are installed, not Xcode. They lack the SwiftUI macro plugin, so **`@State` does not compile**. Keep view state in the `UIState` `ObservableObject` instead.
- Minimum macOS is 14 (the rolling time digits use `.contentTransition(.numericText)`).

## Settings

Stored in `UserDefaults` under bundle ID `com.alitorbati.parallel`: `people` (JSON) and `stripMode` (`centered` / `myDay` / `localDay`). Changing the bundle ID orphans users' data, so don't, or migrate it.

## Releasing an update

1. Bump the version in `VERSION`.
2. Optionally write release notes for the update window in `packaging/notes/<version>.html`.
3. Run `./release.sh`. It builds and signs with the Developer ID, notarizes and staples the app, packs it into a disk image (`tools/make-dmg.sh`: the app, an arrow, and an Applications shortcut), signs, notarizes and staples that as `dist/Parallel-<version>.dmg` (plus a `dist/Parallel.dmg` copy, which the website's download button links to via `/releases/latest/download/Parallel.dmg`), adds the release to `website/appcast.xml`, and writes the Homebrew cask to `../homebrew-tap/Casks/parallel.rb`. Notarization runs twice, a few minutes each. It publishes nothing.
4. Run the publish commands it prints, in order; the feed goes last, so apps only see the update once its files exist:
   ```sh
   git tag v<version> && git push origin v<version>
   gh release create v<version> dist/Parallel-<version>.dmg dist/Parallel.dmg --title "Parallel <version>" --notes "..."
   (cd ../homebrew-tap && git add -A && git commit -m "parallel <version>" && git push)
   git add website/appcast.xml && git commit -m "Update feed: <version>" && git push
   ```
5. Check: the website deploy succeeds and `https://alitorbati.github.io/parallel/appcast.xml` lists the version; `brew update && brew upgrade --cask --greedy parallel` (the cask is `auto_updates`, so plain `brew upgrade` skips it); `spctl -a -vv -t execute /Applications/Parallel.app` should say `source=Notarized Developer ID`.

Publishing is public and outward-facing: confirm with the user before step 4.

### Release prerequisites (already set up on this Mac)

- "Developer ID Application: Ali Torbati (6FMW46Y3ZB)" certificate and key in the login Keychain, plus Apple's "Developer ID Certification Authority" (G2) intermediate. Check with `security find-identity -v -p codesigning`.
- `create-dmg` (`brew install create-dmg`). It arranges the disk image window by scripting Finder.
- The Sparkle update key (see Auto-updates above).
- Keychain access is set to Always Allow for `codesign` (Developer ID key) and Sparkle's `sign_update` (update key), so building and releasing don't ask for a password. macOS asks once more after a Sparkle upgrade (the tool moves to a new `vendor/` path) or on a new Mac; choose Always Allow again.
- Notarization credentials in the Keychain profile `ticks-notary` (named before the rename; it's only a label). Check with `xcrun notarytool history --keychain-profile ticks-notary`.

## Repos

- App: https://github.com/alitorbati/parallel (public), local at `~/Code/parallel`
- Homebrew tap: https://github.com/alitorbati/homebrew-tap (public), local at `~/Code/homebrew-tap`. Users install with `brew install --cask alitorbati/tap/parallel`.

## Website

A static marketing site in `website/` (plain HTML and CSS, no build step), published to https://alitorbati.github.io/parallel by `.github/workflows/website.yml` on every push to `main` that touches `website/`.

- Style matches the app: three text sizes (`--small`, `--base`, `--large` in `style.css`), monochrome, light/dark always follows the system (`prefers-color-scheme`; no manual toggle).
- Screenshots in `website/images/` are rendered from the real app views, in light and dark, at a fixed time (10:30 AM in Los Angeles) with made-up people. After UI changes, regenerate them with `tools/make-screenshots.sh`.
- Preview locally: `python3 -m http.server 8000 -d website`, then open http://localhost:8000.
