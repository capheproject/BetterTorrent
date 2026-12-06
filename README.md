# BetterTorrent

A calm, native macOS app for BitTorrent. BetterTorrent is a new SwiftUI front end for the
**qBittorrent engine**: it runs a headless qBittorrent in the background and talks to it over
its local Web API, so you get qBittorrent's proven engine without its interface.

<img width="2575" height="1419" alt="bettertorrent" src="https://github.com/user-attachments/assets/e1104d75-62ce-4c21-beaf-4716bdae730b" />


- Apple Silicon only, macOS 15 or later (looks best on macOS 26 and 27)
- Light and dark mode, following the system or set in Settings
- Everyday things up front: toolbar, sidebar filters, one tidy row per torrent, full menu bar
- Power features tucked away: Inspector (⌘I) with Files / Peers / Trackers, Advanced settings,
  and every raw engine option behind Settings ▸ Advanced ▸ All engine options
- Opens `.torrent` files and `magnet:` links; drag and drop anywhere in the window
- Optional: menu-bar speed (off by default), Dock badge, notifications when downloads finish

## Build

Needs the Xcode Command Line Tools and the GitHub CLI (`gh`, signed in). Full Xcode is optional.

```sh
scripts/build-app.sh            # builds, bundles the engine, installs /Applications/BetterTorrent.app
scripts/build-app.sh --no-install
```

### Engine

BetterTorrent ships its own **headless qBittorrent engine** (`qbittorrent-nox`) inside the app,
so no other torrent app is needed. qBittorrent publishes no Mac build of it, so this repo builds
one in the cloud:

- `.github/workflows/engine.yml` runs `scripts/ci/build-engine.sh` on GitHub's Apple Silicon
  runners. It compiles libtorrent and qBittorrent (version in `ENGINE_VERSION`), copies Qt into the
  bundle, rewrites every library path to be relative, self-tests the result and publishes
  `qbittorrent-nox-<version>-macos-arm64.tar.gz` as the release `engine-<version>`.
- `scripts/build-app.sh` downloads that release into `engine/dist` and bundles it at
  `BetterTorrent.app/Contents/Resources/engine`.

To update the engine, change `ENGINE_VERSION` and push; the workflow rebuilds it.

The engine gets its own profile in `~/Library/Application Support/BetterTorrent/Engine`. Its Web API
listens on 127.0.0.1 only, on a random port, with a fresh random password every launch.

### Icon

`swift scripts/make-icon.swift` redraws `Resources/AppIcon.icns` and `AppIcon.png`.

### Smoke test

Runs the engine and API end to end without the UI, in a throwaway profile:

```sh
BETTERTORRENT_PROFILE=/tmp/bt-smoke build/BetterTorrent.app/Contents/MacOS/BetterTorrent --smoke-test
```

## Project layout

```
Sources/BetterTorrent/
  App/       app entry, menus, AppModel (state, polling, actions)
  API/       qBittorrent Web API client and models
  Engine/    finds, configures, starts and stops the engine
  Views/     sidebar, torrent list, inspector, add sheet, Settings/
  Support/   colours, formatting, smoke test
Resources/   Info.plist, app icon
scripts/     build-app.sh, make-icon.swift, ci/build-engine.sh
```

## Licence

GPL-3.0 (the bundled qBittorrent engine is GPL-2.0-or-later). BetterTorrent is an independent
project and is not affiliated with the qBittorrent project.
