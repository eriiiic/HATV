# HATV — Home Assistant Companion for Apple TV

A native **tvOS 26** Home Assistant companion app built on the same official Swift stack and design language as [`home-assistant/iOS`](https://github.com/home-assistant/iOS), redesigned from the ground up for Apple TV 10-foot living-room ergonomics and **Liquid Glass**.

## Highlights

- **Official `home-assistant/HAKit` Networking**: Automatic WebSocket lifecycle, reconnect, heartbeat, live compressed entity state caching (`HACache`), service calls, camera streams, history, weather forecasts, and Assist pipelines.
- **Effortless tvOS Onboarding**: Automatic local server discovery via **Bonjour (`_home-assistant._tcp`)** + **iPhone QR LAN pairing** (scan a QR code on your iPhone to transfer your server URL and token without typing on the Siri Remote) + manual multi-server setup.
- **Native tvOS 26 Navigation & Liquid Glass**: Sidebar-adaptable `TabView`, focus-native `.card` tiles, `.glass` / `.glassProminent` controls, `GlassEffectContainer`, and Home Assistant's semantic domain color system.
- **Hybrid Companion Experience**:
  - **Dashboards**: Native Lovelace rendering (sections, views, tiles, entities, glance, thermostats, media controls, weather forecasts, cameras, sensor charts, gauges, areas, stacks, markdown, and smart custom-card fallback) + auto-generated Smart Overview.
  - **Areas**: Floor-grouped room browser with live lights/temperature summaries and room-wide actions.
  - **Cameras**: Live 16:9 camera wall with All / Favorites / Area filters, fullscreen `AVKit` HLS playback, snapshot fallback, and Patrol auto-cycle mode.
  - **Assist**: Native Home Assistant Assist conversation pipeline (`assist_pipeline/run`) with Siri Remote dictation support and quick prompts.
  - **More Info Controls**: Domain-tailored tvOS controls for Lights (power, brightness, Kelvin, RGB), Climate, Media Players, Covers, Locks (with confirmation), Alarms, and 24-hour Swift Charts history.
  - **Top Shelf Extension**: Quick access to Dashboards, Home Status, Assist, and Favorite Cameras directly from the Apple TV Home Screen via `hatv://` deep links.

## Modular Architecture

Mirroring `home-assistant/iOS`'s modular Swift Package design:

- `Packages/HATVKit/`
  - `HATVModels`: Immutable `Sendable` entity, registry, Assist, and Top Shelf models with `unknown`-safe enums.
  - `HATVIconic`: Home Assistant `mdi:*`, domain, device-class, and weather icon resolver to Apple SF Symbols.
  - `HATVDesignSystem`: Home Assistant brand & state colors (`#009AC7` / `#18BCF2`), tvOS 26 Liquid Glass surfaces, tokens, and focus-native tiles.
  - `HATVNetworking`: `HAKitSessionClient`, `BonjourDiscoveryService`, `LocalPairingServer`, `KeychainCredentialStore`, and `HAURLNormalizer`.
  - `HATVLovelace`: Clean Lovelace parser, action model, visibility evaluator, and card kind registry.
- `HATV/`: Thin tvOS 26 SwiftUI app following one-type-per-file and `#Preview` conventions.
- `HATVTopShelfExtension/`: tvOS Top Shelf provider sharing `HATVModels` via App Group `group.app.delattre.me.HATV`.

## Building & Testing

Requires **Xcode 26+** and **tvOS 26 SDK**:

```bash
# Build app + Top Shelf extension
xcodebuild build \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO

# Run unit tests on Apple TV Simulator
xcodebuild test \
  -project HATV.xcodeproj \
  -scheme HATV \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  -only-testing:HATVTests \
  CODE_SIGNING_ALLOWED=NO
```
