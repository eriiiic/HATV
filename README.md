# HATV — Home Assistant Companion for Apple TV

A native **tvOS 26** Home Assistant companion app built on the official [`home-assistant/HAKit`](https://github.com/home-assistant/HAKit) WebSocket stack and Home Assistant's design language, engineered for Apple TV 10-foot living-room ergonomics, **Liquid Glass**, and full Lovelace + HACS custom card compatibility.

## Highlights

- **Official `home-assistant/HAKit` Real-Time Engine**: WebSocket lifecycle, reconnect, heartbeat, compressed entity state caching (`HACache`), live `render_template` subscriptions, recorder statistics, weather forecasts, logbook/calendars/to-do lists, and Assist (`assist_pipeline/run` + optional TTS speech playback).
- **Hardened tvOS Onboarding & Multi-Server Management**:
  - Automatic local server discovery via **Bonjour (`_home-assistant._tcp`)** with live endpoint resolution.
  - PIN-verified **iPhone QR LAN pairing** (`LocalPairingServer`) + manual setup, URL/token rotation, and multi-server switching.
  - Keychain token storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and strict same-origin `Bearer` header scoping.
- **Unified Home Assistant Lovelace + HACS Experience**:
  - Faithfully renders `sections` (12-column spans), `masonry`, `panel`, subviews, and `hui-view-badges` (`entity`, `state-label`, `entity-filter`, `mushroom-template-badge`).
  - Complete native support for Home Assistant & HACS cards: `tile` (with inline `LovelaceCardFeature` controls), `thermostat` (single & dual-setpoint `target_temp_low`/`target_temp_high` + `water_heater`), `weather-forecast` / `clock-weather-card` / `windrose-card`, `weather-radar-card` (1:1 Web Mercator RainViewer tile alignment), `custom:advanced-camera-card` / `frigate-card`, full `custom:mushroom-*` suite, `custom:bubble-card` (`#hash` popups & horizontal button stacks), `custom:room-summary-card`, `button-card` (`button_card_templates`) & `decluttering-card`, `auto-entities`, `entity-filter`, `history-graph` & `statistics-graph`, `markdown` (tables, blockquotes, live Jinja2), `horizon-card`, `todo-list`, `logbook`, `calendar`, and `map`.
  - Full Home Assistant **Server Themes** (`frontend/get_themes`), view/dashboard/theme **Wallpapers** (`media-source://`, `/api/image/serve/`, `/local/`), and user-configurable **10-Foot Text Size** (`Compact`, `Standard`, `Large`, `Extra Large`) in Settings & Theme Picker.
- **Apple TV Specialist Camera, Energy & Room Tabs**:
  - **Cameras**: Lightweight `AVPlayerLayer` (`HATVPlayerLayerView`) fullscreen & multi-camera **Live Mosaic** (`2×2`, `1+3` Spotlight, `3×2`, `3×3`) with resolution caps, debounced focus streaming, idle-timer suppression, Siri Remote swipe camera switching, Patrol cycle, and Same-Area Quick Controls with lock/garage confirmations.
  - **Energy**: Dedicated Solar, Grid, Battery, Gas, Water & Per-Device `kWh` dashboard normalizing `Wh`/`kWh`/`MWh` and `W`/`kW` units.
  - **Areas**: Floor-grouped rooms with live `16:9` room camera tiles, interactive room thermostats, and active status badges.
  - **More Info**: Graphical domain controls for Lights (brightness, clamped Kelvin, RGB, effects), Dual-Setpoint Climate, Media Players (authenticated artwork), Covers, Locks (`lock.open` + confirmation), PIN/text-code Alarms, Humidifiers, Valves, Lawn Mowers, Timers, and Updates, plus time-weighted 24h/7d Swift Charts history.
  - **`@2x` Top Shelf Extension**: Crisp `1816×1024` `.hdtv` quick cards (Dashboards, Home Status, Energy, Cameras, Assist) and Favorite Camera cards composited over cached live camera snapshots via App Group `group.app.delattre.me.HATV`.

## Modular Architecture

- `Packages/HATVKit/`
  - `HATVModels`: Immutable `Sendable` entity, registry, capability, Assist, and Top Shelf models with `.unknown`-safe enums.
  - `HATVIconic`: Token-safe Home Assistant `mdi:*`, domain, device-class, and weather icon resolver to Apple SF Symbols.
  - `HATVDesignSystem`: Home Assistant brand & state colors, dynamic 10-foot `HATypography` scaling, tvOS 26 surfaces, and focus-native tiles.
  - `HATVNetworking`: `HAKitSessionClient`, `BonjourDiscoveryService`, `LocalPairingServer`, `KeychainCredentialStore`, and `HAURLNormalizer`.
  - `HATVLovelace`: Lovelace parser, `LovelaceLayoutEngine`, `LovelaceAction` (confirmations, Assist, area/device targets), `LovelaceCardFeature`, badges, and visibility/filter evaluators.
- `HATV/`: tvOS 26 SwiftUI app (`UIUserInterfaceStyle = Dark` enforced for 10-foot dark living-room fidelity).
- `HATVTopShelfExtension/`: tvOS Top Shelf extension sharing `HATVModels` & camera thumbnails via App Group.

## Building & Testing

Requires **Xcode 26+** and **tvOS 26 SDK**:

```bash
# Build app + Top Shelf extension
xcodebuild build \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO

# Run unit & UI tests on Apple TV Simulator
xcodebuild test \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  -only-testing:HATVTests \
  -only-testing:HATVUITests \
  CODE_SIGNING_ALLOWED=NO

# Run HATVKit Swift Package tests
xcodebuild test \
  -package-path Packages/HATVKit \
  -scheme HATVKit-Package \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  CODE_SIGNING_ALLOWED=NO
```

