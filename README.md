# HASS TV Companion

**A native Apple TV app for [Home Assistant](https://www.home-assistant.io).** Your dashboards, rooms, cameras, energy and Assist on the big screen, rebuilt in SwiftUI for the Siri Remote.

[Website](https://hasstvcompanion.delattre.me/) · [Report a bug](https://github.com/eriiiic/HATV/issues) · [License: MIT](LICENSE)

![Dashboard on Apple TV](docs/screenshots/dashboard.webp)

> HASS TV Companion is an independent, community project. It is **not** affiliated with, endorsed by, or sponsored by Home Assistant, Nabu Casa, or the Open Home Foundation. "Home Assistant" is a trademark of its owners and is used here only to say what this app connects to.

## What it is

HASS TV Companion is a tvOS client for a self-hosted Home Assistant server. It talks directly to your server over its WebSocket and REST APIs. There is no account, no cloud service of ours, no ads, no analytics and no tracking. Your access token stays in the Apple TV Keychain.

The App Store release is coming soon. Until then you can build it from source (see below).

## Features

- **Your Lovelace dashboards, natively.** `sections`, `masonry` and `panel` views, subviews, badges, server themes and wallpapers, laid out for a 10-foot focus UI. Text size from Compact to Extra Large.
- **Built-in and community cards.** Tile (with card features), thermostat, weather, history and statistics graphs, markdown with live templates, entities, glance, camera and picture cards, plus popular HACS cards such as Mushroom, Bubble Card, button-card, decluttering-card, auto-entities, Advanced Camera Card and more.
- **More Info controls** for lights (brightness, color temperature, color, effects), climate (including dual setpoints), media players, covers, locks, alarm panels, fans, humidifiers, valves, lawn mowers, timers and updates, with 24h / 7d history charts.
- **Areas:** every room grouped by floor, with temperature, humidity, lights and room cameras.
- **Energy:** solar, grid, battery, gas, water and per-device usage.
- **Security:** alarm, locks, garage doors, and smoke, CO and leak sensors on one screen.
- **Cameras:** full-screen live view and multi-camera mosaics (2×2, 1+3, 3×2, 3×3), with Siri Remote swipe switching.
- **Assist:** talk to your Home Assistant voice assistant with Siri Remote dictation, with optional spoken replies.
- **Ambient display:** a large clock with weather, home status, timers and now playing, on your wallpaper or pure black.
- **Top Shelf:** quick cards for dashboards, scenes, home status, energy, cameras and Assist.
- **Household safe:** guest / view-only mode, and confirmation or an app passcode for unlocking, disarming and opening the garage.
- **Easy setup:** automatic discovery on your network (Bonjour), sign-in by scanning a QR code with your iPhone, multiple servers, and a built-in **Sample Home** to try the app without a server.

| Areas | Energy | Ambient |
|---|---|---|
| ![Areas](docs/screenshots/areas.webp) | ![Energy](docs/screenshots/energy.webp) | ![Ambient](docs/screenshots/ambient.webp) |

| Assist | Settings |
|---|---|
| ![Assist](docs/screenshots/assist.webp) | ![Settings](docs/screenshots/settings.webp) |

## Requirements

- An Apple TV running **tvOS 26** or later
- A **Home Assistant** server reachable from the Apple TV (local network or remote URL such as Home Assistant Cloud)
- To build: a Mac with **Xcode 26** or later and the tvOS 26 SDK

## Build from source

1. Clone the repository:

   ```bash
   git clone https://github.com/eriiiic/HATV.git
   cd HATV
   open HATV.xcodeproj
   ```

   Swift Package dependencies ([HAKit](https://github.com/home-assistant/HAKit) and the LiveKit WebRTC framework) resolve automatically on first open.

2. **Run in the Simulator.** Pick the `HATV` scheme and an Apple TV simulator, then Run. No signing changes are needed. Choose **Try Sample Home** on the welcome screen if you don't want to connect a server.

3. **Run on a real Apple TV.** The project is signed with the maintainer's team, so you need your own identifiers:
   - In **Signing & Capabilities**, set your own Team for the `HATV` and `HATVTopShelfExtension` targets.
   - Change the bundle identifiers (for example `com.yourname.HATV` and `com.yourname.HATV.TopShelf`).
   - Change the App Group `group.app.delattre.me.HATV` to one of yours in both `.entitlements` files and in `HATopShelfModels.appGroupIdentifier` (`Packages/HATVKit/Sources/HATVModels/HATopShelfModels.swift`). The app and the Top Shelf extension share camera snapshots and quick cards through it.

   Please don't commit these signing changes in a pull request.

### Command line

```bash
# Build the app and Top Shelf extension
xcodebuild build \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO

# App unit and UI tests on the Apple TV simulator
xcodebuild test \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  -only-testing:HATVTests \
  -only-testing:HATVUITests \
  CODE_SIGNING_ALLOWED=NO

# HATVKit package tests
xcodebuild test \
  -package-path Packages/HATVKit \
  -scheme HATVKit-Package \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  CODE_SIGNING_ALLOWED=NO
```

## Project layout

| Path | What's inside |
|---|---|
| `HATV/` | The tvOS SwiftUI app: `App/` (state, routing, Sample Home) and `Features/` (Dashboards, Areas, Cameras, Energy, Security, Assist, Ambient, Settings, Onboarding, More Info) |
| `HATVTopShelfExtension/` | The Top Shelf extension |
| `Packages/HATVKit/` | Swift package shared by both targets |
| ├ `HATVModels` | `Sendable` entity, registry, Assist and Top Shelf models |
| ├ `HATVNetworking` | HAKit session client, Bonjour discovery, QR / LAN pairing, Keychain storage, URL normalization |
| ├ `HATVLovelace` | Lovelace parser, layout engine, actions, card features, badges, visibility rules, button-card JS evaluator |
| ├ `HATVDesignSystem` | Colors, 10-foot typography, surfaces and focusable tiles |
| └ `HATVIconic` | Maps `mdi:*` icons, domains and device classes to SF Symbols |
| `HATVTests/`, `HATVUITests/` | App tests |

## Contributing

Contributions are welcome: bug reports, card support, translations and fixes. See [CONTRIBUTING.md](CONTRIBUTING.md). For security issues, please follow [SECURITY.md](SECURITY.md) instead of opening a public issue.

When you report a dashboard rendering problem, the card's YAML (with entity names changed if you like) and a screenshot help a lot.

## Acknowledgements

- [HAKit](https://github.com/home-assistant/HAKit), the Home Assistant Swift WebSocket library (Apache 2.0)
- [LiveKit WebRTC xcframework](https://github.com/livekit/webrtc-xcframework) for WebRTC camera streams
- [RainViewer](https://www.rainviewer.com) for the optional weather radar tiles
- The Home Assistant community and the authors of the HACS cards this app recreates

## License

Released under the [MIT License](LICENSE). Third-party dependencies keep their own licenses.
