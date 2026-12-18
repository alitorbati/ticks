# Parallel: notes for agents

A macOS menu bar app (SwiftUI `MenuBarExtra`) showing the local time for the user and the people they add on a 24-hour line. The whole app is `Parallel.swift`; there is no Xcode project.

## Build and run locally

```sh
./build.sh          # universal (arm64 + x86_64) Parallel.app, signed ad hoc (no Keychain prompts)
pkill -x Parallel; open Parallel.app
```

The released copy lives in `/Applications/Parallel.app` (installed by Homebrew). Quit it before running a local build so only one is in the menu bar.

## Toolchain constraints

- Only the Xcode **Command Line Tools** are installed, not Xcode. They lack the SwiftUI macro plugin, so **`@State` does not compile**. Keep view state in the `UIState` `ObservableObject` instead.
- Minimum macOS is 14 (the rolling time digits use `.contentTransition(.numericText)`).

## Settings

Stored in `UserDefaults` under bundle ID `com.alitorbati.parallel`: `people` (JSON) and `stripMode` (`centered` / `myDay` / `localDay`). Changing the bundle ID orphans users' data, so don't, or migrate it.

## Releasing an update

1. Bump the version in `VERSION`.
2. Run `./release.sh`. It builds, signs with the Developer ID, notarizes with Apple (waits a few minutes), staples, zips to `dist/Parallel-<version>.zip` (plus a `dist/Parallel.zip` copy, which the website's download button links to via `/releases/latest/download/Parallel.zip`), and writes the Homebrew cask to `../homebrew-tap/Casks/parallel.rb`. It publishes nothing.
3. Run the publish commands it prints:
   ```sh
   git tag v<version> && git push origin v<version>
   gh release create v<version> dist/Parallel-<version>.zip dist/Parallel.zip --title "Parallel <version>" --generate-notes
   (cd ../homebrew-tap && git add -A && git commit -m "parallel <version>" && git push)
   ```
4. Check: `brew update && brew upgrade --cask parallel`, then `spctl -a -vv -t execute /Applications/Parallel.app` should say `source=Notarized Developer ID`.

Publishing is public and outward-facing: confirm with the user before step 3.

### Release prerequisites (already set up on this Mac)

- "Developer ID Application: Ali Torbati (6FMW46Y3ZB)" certificate and key in the login Keychain, plus Apple's "Developer ID Certification Authority" (G2) intermediate. Check with `security find-identity -v -p codesigning`.
- Notarization credentials in the Keychain profile `ticks-notary` (named before the rename; it's only a label). Check with `xcrun notarytool history --keychain-profile ticks-notary`.

## Repos

- App: https://github.com/alitorbati/parallel (public), local at `~/Code/parallel`
- Homebrew tap: https://github.com/alitorbati/homebrew-tap (public), local at `~/Code/homebrew-tap`. Users install with `brew install --cask alitorbati/tap/parallel`.

## Website

A static marketing site in `website/` (plain HTML and CSS, no build step), published to https://alitorbati.github.io/parallel by `.github/workflows/website.yml` on every push to `main` that touches `website/`.

- Style matches the app: three text sizes (`--small`, `--base`, `--large` in `style.css`), monochrome, light/dark always follows the system (`prefers-color-scheme`; no manual toggle).
- Screenshots in `website/images/` are rendered from the real app views, in light and dark, at a fixed time (10:30 AM in Los Angeles) with made-up people. After UI changes, regenerate them with `tools/make-screenshots.sh`.
- Preview locally: `python3 -m http.server 8000 -d website`, then open http://localhost:8000.
