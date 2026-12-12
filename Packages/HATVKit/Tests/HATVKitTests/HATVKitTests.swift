import Foundation
@testable import HATVDesignSystem
@testable import HATVIconic
@testable import HATVLovelace
@testable import HATVModels
@testable import HATVNetworking
import Testing

@Suite("HATVKit Core Tests")
struct HATVKitTests {
    @Test("HAEntityDomain, DashboardRenderStyle, and CameraMosaicLayout preserve unknown cases safely")
    func enumUnknownFallbacks() throws {
        let domainJSON = Data(#""future_ha_domain""#.utf8)
        let decodedDomain = try JSONDecoder().decode(HAEntityDomain.self, from: domainJSON)
        #expect(decodedDomain == .unknown("future_ha_domain"))
        #expect(decodedDomain.rawValue == "future_ha_domain")
        #expect(HAEntityDomain(rawValue: "light").isToggleable)
        #expect(!HAEntityDomain(rawValue: "sensor").isToggleable)

        let mosaicJSON = Data(#""future_grid""#.utf8)
        let decodedMosaic = try JSONDecoder().decode(CameraMosaicLayout.self, from: mosaicJSON)
        #expect(decodedMosaic == .unknown("future_grid"))
        #expect(CameraMosaicLayout.quad2x2.capacityPerPage == 4)
        #expect(CameraMosaicLayout.matrix3x3.capacityPerPage == 9)

        let styleJSON = Data(#""future_style""#.utf8)
        let decodedStyle = try JSONDecoder().decode(DashboardRenderStyle.self, from: styleJSON)
        #expect(decodedStyle == .unknown("future_style"))

        let bgJSON = Data(#""future_bg""#.utf8)
        let decodedBG = try JSONDecoder().decode(HATVBackgroundPreset.self, from: bgJSON)
        #expect(decodedBG == .unknown("future_bg"))

        let themeJSON = Data(#""future_theme""#.utf8)
        let decodedTheme = try JSONDecoder().decode(HATVColorThemePreset.self, from: themeJSON)
        #expect(decodedTheme == .unknown("future_theme"))
    }

    @Test("HAEntitySnapshot formats domain states and attributes")
    func entitySnapshotFormatting() {
        let light = HAEntitySnapshot(
            entityID: "light.living_room",
            state: "on",
            attributes: [
                "friendly_name": .string("Living Room Lamp"),
                "brightness": .number(128),
                "rgb_color": .array([.number(255), .number(200), .number(100)]),
                "supported_color_modes": .array([.string("rgb")]),
            ]
        )
        #expect(light.domain == .light)
        #expect(light.isActive)
        #expect(light.brightnessPercent == 50)
        #expect(light.formattedState == "50%")
        #expect(light.supportsRGBColor)

        let door = HAEntitySnapshot(
            entityID: "binary_sensor.front_door",
            state: "on",
            attributes: ["device_class": .string("door")]
        )
        #expect(door.formattedState == "Open")
        #expect(door.isActive)
    }

    @Test("HAEntityColor resolves Lovelace named theme colors and hex strings")
    func lovelaceColorResolution() {
        #expect(HAEntityColor.resolveLovelaceColor("amber") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("deep-orange") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("#18BCF2") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("nonexistent_color") == nil)
    }

    @Test("HAIconResolver maps MDI names and domains to SF Symbols")
    func iconResolution() {
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:sofa") == "sofa.fill")
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:washing-machine") == "washer.fill")
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:garage-open") == "door.garage.open")

        let climate = HAEntitySnapshot(entityID: "climate.living", state: "heat")
        #expect(HAIconResolver.symbolName(for: climate) == "flame.fill")
    }

    @Test("HAURLNormalizer handles local and remote hosts cleanly")
    func urlNormalization() {
        #expect(HAURLNormalizer.normalize("homeassistant.local:8123")?.absoluteString == "http://homeassistant.local:8123")
        #expect(HAURLNormalizer.normalize("192.168.1.50:8123/")?.absoluteString == "http://192.168.1.50:8123")
        #expect(HAURLNormalizer.normalize("ha.example.com/")?.absoluteString == "https://ha.example.com")

        let base = URL(string: "http://192.168.1.50:8123")!
        let resolved = HAURLNormalizer.resolve(path: "/api/camera_proxy/camera.front", relativeTo: base)
        #expect(resolved.absoluteString == "http://192.168.1.50:8123/api/camera_proxy/camera.front")
    }

    @Test("Lovelace parser handles subviews, room-summary-card, inline features, badges, and compound visibility")
    func lovelaceParsing() {
        let json: HAJSONObject = [
            "title": .string("Matemale"),
            "views": .array([
                .object([
                    "title": .string("Home"),
                    "path": .string("home"),
                    "type": .string("sections"),
                    "max_columns": .number(3),
                    "badges": .array([
                        .string("sensor.outdoor_temp"),
                    ]),
                    "sections": .array([
                        .object([
                            "title": .string("Gestion des pièces"),
                            "cards": .array([
                                .object([
                                    "type": .string("custom:room-summary-card"),
                                    "area": .string("salon"),
                                    "navigate": .string("/lovelace/salon"),
                                ]),
                                .object([
                                    "type": .string("custom:mushroom-light-card"),
                                    "entity": .string("light.sofa"),
                                    "show_brightness_control": .bool(true),
                                ]),
                                .object([
                                    "type": .string("custom:future-card"),
                                    "entity": .string("sensor.power"),
                                    "visibility": .array([
                                        .object([
                                            "condition": .string("numeric_state"),
                                            "entity": .string("sensor.power"),
                                            "above": .number(10),
                                        ]),
                                    ]),
                                ]),
                            ]),
                        ]),
                    ]),
                ]),
                .object([
                    "title": .string("Salon"),
                    "path": .string("salon"),
                    "subview": .bool(true),
                    "cards": .array([]),
                ]),
            ]),
        ]

        let dashboard = LovelaceDashboardConfig(json: json)
        #expect(dashboard.views.count == 2)
        #expect(dashboard.primaryViews.count == 1)
        #expect(dashboard.views[0].badges.count == 1)
        let cards = dashboard.views[0].sections[0].cards
        #expect(cards.count == 3)
        #expect(cards[0].kind == .roomSummary)
        #expect(cards[0].sectionColumns == 6)
        #expect(cards[0].tapAction == .navigate(path: "/lovelace/salon"))
        #expect(cards[1].kind == .mushroomLight)
        #expect(cards[1].features == [.lightBrightness])
        #expect(cards[2].kind == .custom("future-card"))

        let hidden = cards[2].isVisible { _ in
            HAEntitySnapshot(entityID: "sensor.power", state: "5.0")
        }
        let shown = cards[2].isVisible { _ in
            HAEntitySnapshot(entityID: "sensor.power", state: "42.0")
        }
        #expect(!hidden)
        #expect(shown)
    }

    @Test("LovelaceLayoutEngine packs 12-column section grids and height-balanced masonry columns accurately")
    func lovelaceLayoutEnginePacking() {
        let heading = LovelaceCardConfig(json: ["type": .string("heading"), "heading": .string("Rooms")], idPrefix: "c0")
        let tileA = LovelaceCardConfig(json: ["type": .string("tile"), "entity": .string("light.a")], idPrefix: "c1")
        let tileB = LovelaceCardConfig(json: ["type": .string("custom:room-summary-card"), "area": .string("salon")], idPrefix: "c2")
        let entities = LovelaceCardConfig(json: ["type": .string("entities")], idPrefix: "c3")

        let sectionRows = LovelaceLayoutEngine.packSectionCardRows(cards: [heading, tileA, tileB, entities])
        #expect(sectionRows.count == 3)
        #expect(sectionRows[0].map(\.columns) == [12])
        #expect(sectionRows[1].map(\.columns) == [6, 6])
        #expect(sectionRows[2].map(\.columns) == [12])

        let sections = [
            LovelaceSectionConfig(id: "s1", columnSpan: 2, cards: [tileA]),
            LovelaceSectionConfig(id: "s2", columnSpan: 1, cards: [tileB]),
            LovelaceSectionConfig(id: "s3", columnSpan: 2, cards: [entities]),
        ]
        let packedSections = LovelaceLayoutEngine.packSectionRows(sections: sections, maxColumns: 3)
        #expect(packedSections.count == 2)
        #expect(packedSections[0].map(\.span) == [2, 1])
        #expect(packedSections[1].map(\.span) == [2])

        let masonryCols = LovelaceLayoutEngine.distributeMasonryColumns(
            cards: [entities, tileA, tileB],
            columnCount: 2
        )
        #expect(masonryCols.count == 2)
    }

    @Test("LocalPairingServer parses HTTP POST form payloads")
    func pairingServerFormParsing() {
        let raw = "POST /pair HTTP/1.1\r\nHost: 192.168.1.10\r\n\r\npin=123456&name=My+Home&url=http%3A%2F%2Fhomeassistant.local%3A8123&token=abc.def.ghi"
        let parsed = LocalPairingServer.parseHTTPRequest(raw)
        #expect(parsed.method == "POST")
        #expect(parsed.path == "/pair")
        let fields = LocalPairingServer.parseFormURLEncoded(parsed.body)
        #expect(fields["pin"] == "123456")
        #expect(fields["name"] == "My Home")
        #expect(fields["url"] == "http://homeassistant.local:8123")
        #expect(fields["token"] == "abc.def.ghi")
    }

    @Test("mobile_app registration asks for the WebSocket push channel and sensors carry their type")
    func mobileAppPayloads() {
        let registration = HAMobileAppRegistration(
            deviceID: "abc",
            appID: "app.delattre.me.HATV",
            appName: "HATV",
            appVersion: "3.0",
            deviceName: "Living Room",
            osVersion: "26.0"
        )
        let payload = registration.payload
        #expect(payload["device_id"] as? String == "abc")
        #expect(payload["os_name"] as? String == "tvOS")
        #expect(payload["supports_encryption"] as? Bool == false)
        #expect((payload["app_data"] as? [String: Bool])?["push_websocket_channel"] == true)

        let sensor = HAMobileAppSensor(uniqueID: "hatv_dashboard", name: "Dashboard", icon: "mdi:view-dashboard", state: "Home")
        #expect(sensor.registerPayload["type"] as? String == "sensor")
        #expect(sensor.updatePayload["state"] as? String == "Home")
        #expect(sensor.updatePayload["name"] == nil)
    }

    @Test("HATVDeepLink round-trips URLs cleanly")
    func deepLinkRoundTrip() {
        let links: [HATVDeepLink] = [
            .dashboards,
            .energy,
            .areas,
            .cameras,
            .assist,
            .camera(entityID: "camera.front_door"),
            .area(areaID: "living_room"),
            .runScene(entityID: "scene.movie_time"),
            .runScene(entityID: "script.goodnight"),
        ]
        for link in links {
            #expect(HATVDeepLink(url: link.url) == link)
        }
        // Only scenes and scripts may be run from a URL.
        #expect(HATVDeepLink(url: URL(string: "hatv://scene?entity_id=lock.front_door")!) == nil)
    }

    @Test("Lovelace background extractor and complete Mushroom/Native card catalog resolve accurately")
    func mushroomAndBackgroundParsing() {
        let cssBG = LovelaceViewConfig.extractBackgroundImagePath(from: .string("center / cover no-repeat url('/local/chalet.jpg')"))
        #expect(cssBG == "/local/chalet.jpg")

        let objBG = LovelaceViewConfig.extractBackgroundImagePath(from: .object(["image": .string("/api/image/serve/abc/original")]))
        #expect(objBG == "/api/image/serve/abc/original")

        let mushroomTypes = [
            "custom:mushroom-entity-card",
            "custom:mushroom-light-card",
            "custom:mushroom-fan-card",
            "custom:mushroom-cover-card",
            "custom:mushroom-climate-card",
            "custom:mushroom-media-player-card",
            "custom:mushroom-lock-card",
            "custom:mushroom-alarm-control-panel-card",
            "custom:mushroom-person-card",
            "custom:mushroom-humidifier-card",
            "custom:mushroom-number-card",
            "custom:mushroom-select-card",
            "custom:mushroom-vacuum-card",
            "custom:mushroom-update-card",
            "custom:mushroom-template-card",
            "custom:mushroom-chips-card",
            "custom:mushroom-title-card",
        ]
        for raw in mushroomTypes {
            let kind = LovelaceCardKind(rawType: raw)
            if case .custom = kind {
                Issue.record("Expected dedicated Mushroom kind for \(raw)")
            }
        }

        #expect(LovelaceCardKind(rawType: "map") == .map)
        #expect(LovelaceCardKind(rawType: "calendar") == .calendar)
        #expect(LovelaceCardKind(rawType: "energy-distribution") == .energyDistribution)
        #expect(LovelaceCardKind(rawType: "energy-devices-graph") == .energyDevicesGraph)
    }

    @Test("History parsers extract REST and WebSocket steady-state & categorical samples")
    func historyParsing() {
        let json = Data("""
        [[
          {"entity_id":"sensor.temp","state":"21.5","last_changed":"2026-01-01T10:00:00Z"},
          {"entity_id":"sensor.temp","state":"unavailable","last_changed":"2026-01-01T11:00:00Z"},
          {"entity_id":"sensor.temp","state":"22.0","last_changed":"2026-01-01T12:00:00Z"}
        ]]
        """.utf8)
        let points = HAKitSessionClient.parseHistory(data: json)
        #expect(points.count == 2)
        #expect(points[0].value == 21.5)
        #expect(points[1].value == 22.0)

        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(24 * 3600)
        let wsSteady: [[String: Any]] = [
            ["s": "6.7", "lu": NSNumber(value: 1_700_000_000)],
        ]
        let parsedWS = HAKitSessionClient.parseWebSocketHistoryEntries(wsSteady, start: start, end: end)
        #expect(parsedWS.points.count == 2)
        #expect(parsedWS.points.first?.value == 6.7)
        #expect(parsedWS.points.last?.value == 6.7)
        #expect(parsedWS.segments.count == 1)
    }

    @Test("HA server themes, media-source:// wallpapers, weather dates, and Advanced Camera Card resolve accurately")
    func serverThemesWallpapersWeatherAndAdvancedCamera() {
        // 1. CSS colors (#RGB, #RRGGBBAA, rgb, rgba) & HAThemeConfiguration
        #expect(HAEntityColor.resolveLovelaceColor("#09F") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("#1C1C1CE6") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("rgb(28, 28, 30)") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("rgba(28, 28, 30, 0.72)") != nil)

        let chaletTheme = HAServerTheme(
            name: "Chalet Dark",
            primaryColor: "#FF9800",
            primaryBackgroundColor: "#0D1117",
            cardBackgroundColor: "rgba(22, 27, 34, 0.85)",
            cardBorderRadius: 20,
            lovelaceBackground: #"center / cover no-repeat url("/local/wallpapers/chalet (winter).jpg")"#
        )
        let catalog = HAThemesCatalog(defaultTheme: "default", defaultDarkTheme: "Chalet Dark", themes: [chaletTheme])
        #expect(catalog.activeDefaultTheme?.name == "Chalet Dark")
        let themeConfig = HAThemeConfiguration(backgroundPreset: .haDefault, colorPreset: .haClassic, serverTheme: chaletTheme)
        #expect(themeConfig.cardCornerRadius == 20)
        #expect(themeConfig.primaryBackgroundColor != nil)

        // 2. HA 2024.8+ media-source:// & metadata.thumbnail & parens CSS URL extraction
        let uploadBG = LovelaceViewConfig.extractBackgroundImagePath(
            from: .object([
                "image": .object([
                    "media_content_id": .string("media-source://image_upload/9f8e7d6c"),
                    "metadata": .object(["thumbnail": .string("/api/image/serve/9f8e7d6c/256x256")]),
                ]),
            ])
        )
        #expect(uploadBG == "/api/image/serve/9f8e7d6c/original")
        #expect(LovelaceViewConfig.cleanCSSURL(chaletTheme.lovelaceBackground ?? "") == "/local/wallpapers/chalet (winter).jpg")
        #expect(LovelaceViewConfig.cleanCSSURL("hacsfiles/themes/bg.png") == "/hacsfiles/themes/bg.png")

        // 3. Weather condition humanization, cardinal bearing, and flexible ISO / date-only forecast parsing
        #expect(HAEntitySnapshot.humanizedWeatherCondition("partlycloudy") == "Partly Cloudy")
        #expect(HAEntitySnapshot.cardinalDirection(forDegrees: 0) == "N")
        #expect(HAEntitySnapshot.cardinalDirection(forDegrees: 225) == "SW")
        #expect(HAKitSessionClient.parseISODate("2026-11-29") != nil)
        #expect(HAKitSessionClient.parseISODate("2026-11-29T14:00:00") != nil)

        let forecastEntries = HAKitSessionClient.parseForecastItems([
            [
                "datetime": "2026-11-29",
                "condition": "snowy",
                "temperature": NSNumber(value: 4.2),
                "templow": NSNumber(value: -3.5),
                "precipitation": NSNumber(value: 6.4),
                "precipitation_probability": NSNumber(value: 80),
            ],
        ])
        #expect(forecastEntries.count == 1)
        #expect(forecastEntries[0].precipitation == 6.4)
        #expect(forecastEntries[0].lowTemperature == -3.5)

        // 4. Advanced Camera Card, Weather Cards, Layout Wrapper, Array Visibility & Bubble Pop-Up
        #expect(LovelaceCardKind(rawType: "custom:advanced-camera-card") == .advancedCamera)
        #expect(LovelaceCardKind(rawType: "custom:frigate-card") == .advancedCamera)
        #expect(LovelaceCardKind(rawType: "custom:clock-weather-card") == .clockWeather)
        #expect(LovelaceCardKind(rawType: "custom:meteofrance-weather-card") == .clockWeather)
        #expect(LovelaceCardKind(rawType: "custom:windrose-card") == .windrose)
        #expect(LovelaceCardKind(rawType: "custom:mod-card") == .layoutWrapper)
        #expect(LovelaceCardKind(rawType: "webpage") == .webpage)

        let arrayVisCard = LovelaceCardConfig(
            json: [
                "type": .string("tile"),
                "entity": .string("alarm_control_panel.home"),
                "visibility": .array([
                    .object([
                        "condition": .string("state"),
                        "entity": .string("alarm_control_panel.home"),
                        "state": .array([.string("armed_away"), .string("armed_home")]),
                    ]),
                ]),
            ],
            idPrefix: "vis"
        )
        #expect(arrayVisCard.isVisible { _ in HAEntitySnapshot(entityID: "alarm_control_panel.home", state: "armed_home") })
        #expect(!arrayVisCard.isVisible { _ in HAEntitySnapshot(entityID: "alarm_control_panel.home", state: "disarmed") })

        let bubblePopup = LovelaceCardConfig(
            json: [
                "type": .string("vertical-stack"),
                "cards": .array([
                    .object([
                        "type": .string("custom:bubble-card"),
                        "card_type": .string("pop-up"),
                        "hash": .string("#salon"),
                    ]),
                ]),
            ],
            idPrefix: "popup"
        )
        #expect(bubblePopup.isHiddenBubblePopup)
        #expect(bubblePopup.bubblePopupHash == "#salon")
    }

    @Test("Badges, UI-Lovelace-Minimalist button_card_templates, decluttering_templates, and theme luminance guards")
    func badgesTemplatesAndThemeLuminance() {
        // 1. `display_type: complete`, `display_type: minimal`, `entity-filter`, `state-label`, & `custom:mushroom-template-badge`
        let completeBadge = LovelaceBadgeConfig.parse(
            from: .object([
                "type": .string("entity"),
                "entity": .string("sensor.outdoor_temp"),
                "display_type": .string("complete"),
                "state_content": .array([.string("state"), .string("humidity")]),
            ]),
            index: 0
        )
        #expect(completeBadge?.showName == true)
        #expect(completeBadge?.showState == true)
        #expect(completeBadge?.stateContent == ["state", "humidity"])

        let minimalBadge = LovelaceBadgeConfig.parse(
            from: .object([
                "type": .string("entity"),
                "entity": .string("person.eric"),
                "display_type": .string("minimal"),
                "show_entity_picture": .bool(true),
            ]),
            index: 1
        )
        #expect(minimalBadge?.showState == false)
        #expect(minimalBadge?.showEntityPicture == true)

        let filterBadge = LovelaceBadgeConfig.parse(
            from: .object([
                "type": .string("entity-filter"),
                "entities": .array([.string("light.salon"), .string("light.cuisine")]),
                "state_filter": .array([.string("on")]),
            ]),
            index: 2
        )
        #expect(filterBadge?.filterEntities.count == 2)
        #expect(filterBadge?.stateFilter == ["on"])

        let mushroomBadge = LovelaceBadgeConfig.parse(
            from: .object([
                "type": .string("custom:mushroom-template-badge"),
                "content": .string("{{ states('sensor.temp') }}"),
                "label": .string("Salon"),
                "icon": .string("mdi:thermometer"),
                "color": .string("orange"),
            ]),
            index: 3
        )
        #expect(mushroomBadge?.contentTemplate == "{{ states('sensor.temp') }}")
        #expect(mushroomBadge?.labelTemplate == "Salon")

        // 2. `button_card_templates`, `variables:`, `decluttering_templates`, and badge-only section `hasContent`
        let dash = LovelaceDashboardConfig(json: [
            "title": .string("Matemale"),
            "background": .object([
                "image": .string("/local/chalet.jpg"),
                "opacity": .number(85),
            ]),
            "button_card_templates": .object([
                "card_thermostat": .object([
                    "icon": .string("mdi:thermostat"),
                ]),
            ]),
            "decluttering_templates": .object([
                "light_tile": .object([
                    "card": .object([
                        "type": .string("tile"),
                        "entity": .string("[[entity]]"),
                        "name": .string("[[title]]"),
                    ]),
                ]),
            ]),
            "views": .array([
                .object([
                    "title": .string("Accueil"),
                    "type": .string("sections"),
                    "sections": .array([
                        .object([
                            "badges": .array([.string("person.eric")]),
                            "cards": .array([]),
                        ]),
                        .object([
                            "cards": .array([
                                .object([
                                    "type": .string("custom:button-card"),
                                    "template": .string("card_thermostat"),
                                    "variables": .object([
                                        "ulm_card_thermostat_entity": .string("climate.salon"),
                                        "ulm_card_thermostat_name": .string("Salon"),
                                        "entity_1": .object(["entity_id": .string("light.salon")]),
                                    ]),
                                ]),
                                .object([
                                    "type": .string("custom:decluttering-card"),
                                    "template": .string("light_tile"),
                                    "variables": .array([
                                        .object(["entity": .string("light.cuisine")]),
                                        .object(["title": .string("Cuisine")]),
                                    ]),
                                ]),
                            ]),
                        ]),
                    ]),
                ]),
            ]),
        ])

        #expect(dash.backgroundOpacity == 0.85)
        #expect(dash.views.first?.hasContent == true)
        let cards = dash.views.first?.sections.last?.cards ?? []
        #expect(cards.count == 2)
        #expect(cards.first?.entityID == "climate.salon")
        #expect(cards.first?.kind == .mushroomClimate)
        #expect(cards.first?.title == "Salon")
        #expect(cards.first?.headingBadges.count == 1)
        #expect(cards.last?.kind == .tile)
        #expect(cards.last?.entityID == "light.cuisine")
        #expect(cards.last?.title == "Cuisine")

        // 3. Light-only server theme luminance protection & CSS gradient stops
        #expect((HAEntityColor.relativeLuminance(of: "#fafafa") ?? 0) > 0.9)
        #expect((HAEntityColor.relativeLuminance(of: "#111111") ?? 1) < 0.1)
        let gradientStops = HAEntityColor.extractCSSGradientColors(
            from: "linear-gradient(135deg, #0d1117 0%, rgba(24, 188, 242, 0.45) 100%)"
        )
        #expect(gradientStops?.count == 2)
    }

    @Test("Security, RFC1918/Tailscale URL normalization, Bonjour host sanitization, and template NSNull safety")
    func securityAndNetworkingHelpers() {
        // 1. RFC 1918 172.16-31 vs public 172.x, Tailscale 100.64-127, .lan/.home.arpa, and public :8123 HTTPS preservation
        #expect(HAURLNormalizer.normalize("172.16.10.5:8123")?.scheme == "http")
        #expect(HAURLNormalizer.normalize("172.31.255.1:8123")?.scheme == "http")
        #expect(HAURLNormalizer.normalize("172.64.10.5")?.scheme == "https")
        #expect(HAURLNormalizer.normalize("100.100.42.10:8123")?.scheme == "http")
        #expect(HAURLNormalizer.normalize("homeassistant.lan:8123")?.scheme == "http")
        #expect(HAURLNormalizer.normalize("ha.example.com:8123")?.scheme == "https")

        // 2. Reject non-http/https scheme injection in resolve(path:relativeTo:)
        let base = URL(string: "https://ha.example.com")!
        let safeJavascript = HAURLNormalizer.resolve(path: "javascript:alert(1)", relativeTo: base)
        #expect(safeJavascript.scheme == "https")
        #expect(safeJavascript.host == "ha.example.com")

        // 3. LocalPairingServer query parameter extraction & HTML escaping
        #expect(LocalPairingServer.queryParameter("pin", inPath: "/?pin=482910") == "482910")
        #expect(LocalPairingServer.queryParameter("pin", inPath: "/") == nil)
        let escaped = LocalPairingServer.escapeHTML(#"<script>alert("xss"&'pwn')</script>"#)
        #expect(!escaped.contains("<"))
        #expect(!escaped.contains(">"))
        #expect(escaped.contains("&lt;script&gt;"))

        // 4. Bonjour mDNS label sanitization ("Home Assistant" -> "home-assistant")
        #expect(BonjourDiscoveryService.sanitizeMDNSHostLabel("Home Assistant") == "home-assistant")
        #expect(BonjourDiscoveryService.sanitizeMDNSHostLabel("Chalet_Matemale (HA)") == "chalet-matemale-ha")

        // 5. HAKitSessionClient NSNull template result safety
        #expect(HAKitSessionClient.stringifyTemplateResult(NSNull()) == "")
        #expect(HAKitSessionClient.stringifyTemplateResult("21.5 °C") == "21.5 °C")
        #expect(HAKitSessionClient.stringifyTemplateResult(NSNumber(value: 42)) == "42")
        // NSNumber 0/1 must stay numbers, only real JSON booleans become true/false.
        #expect(HAKitSessionClient.stringifyTemplateResult(NSNumber(value: 0)) == "0")
        #expect(HAKitSessionClient.stringifyTemplateResult(NSNumber(value: 1)) == "1")
        #expect(HAKitSessionClient.stringifyTemplateResult(NSNumber(value: false)) == "false")
        #expect(HAKitSessionClient.stringifyTemplateResult(kCFBooleanTrue as Any) == "true")

        // Scenes and buttons show their action, never "Scening" or a last-run timestamp.
        #expect(HAEntitySnapshot(entityID: "scene.movie", state: "scening").formattedState == "Activate")
        #expect(HAEntitySnapshot(entityID: "scene.movie", state: "2026-12-12T08:00:00+00:00").formattedState == "Activate")
        #expect(HAEntitySnapshot(entityID: "scene.movie", state: "unknown").formattedState == "Activate")
        #expect(HAEntitySnapshot(entityID: "button.restart", state: "unknown").formattedState == "Press")
    }

    @Test("Expanded HA domains, dual-setpoint climate, Lovelace confirmations/targets, entity-filter conditions, token-safe icons, text scale, and Top Shelf Equatable")
    func expandedDomainsLovelaceAndTypography() throws {
        // 1. Expanded domains & jammed lock / dual-setpoint climate formatting
        #expect(HAEntityDomain(rawValue: "valve") == .valve)
        #expect(HAEntityDomain(rawValue: "lawn_mower") == .lawnMower)
        #expect(HAEntityDomain(rawValue: "siren") == .siren)
        #expect(HAEntityDomain(rawValue: "water_heater") == .waterHeater)

        let jammedLock = HAEntitySnapshot(entityID: "lock.front_door", state: "jammed")
        #expect(jammedLock.formattedState == "Jammed")

        let dualClimate = HAEntitySnapshot(
            entityID: "climate.upstairs",
            state: "heat_cool",
            attributes: [
                "current_temperature": .number(21.0),
                "target_temp_low": .number(19.5),
                "target_temp_high": .number(23.5),
                "temperature_unit": .string("°C"),
            ]
        )
        #expect(dualClimate.targetTemperatureLow == 19.5)
        #expect(dualClimate.targetTemperatureHigh == 23.5)
        #expect(dualClimate.secondaryStatus?.contains("19.5") == true)
        #expect(dualClimate.secondaryStatus?.contains("23.5") == true)

        // 2. Token-bounded icon matching ("card"/"carrot" must NOT match "car", "package-up" maps to HA update icon)
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:car") == "car.fill")
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:credit-card") != "car.fill")
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:package-up") == "arrow.down.circle.fill")
        #expect(HAIconResolver.symbolName(forRawIcon: "mdi:package") == "shippingbox.fill")

        // 3. LovelaceAction confirmation wrapper, assist action, and area/device service targets
        let confirmedAction = LovelaceAction(raw: [
            "action": .string("call-service"),
            "service": .string("lock.unlock"),
            "target": .object([
                "entity_id": .string("lock.front_door"),
                "area_id": .array([.string("entryway")]),
            ]),
            "confirmation": .object([
                "text": .string("Unlock the front door?"),
            ]),
        ])
        if case .confirmed(let inner, let prompt) = confirmedAction {
            #expect(prompt == "Unlock the front door?")
            if case .performAction(let service, let entityIDs, let areaIDs, _, _) = inner {
                #expect(service == "lock.unlock")
                #expect(entityIDs == ["lock.front_door"])
                #expect(areaIDs == ["entryway"])
            } else {
                Issue.record("Expected inner performAction")
            }
        } else {
            Issue.record("Expected .confirmed LovelaceAction wrapper")
        }

        #expect(LovelaceAction(raw: ["action": .string("assist"), "pipeline_id": .string("p1")]) == .assist(pipelineID: "p1", startListening: false))

        // 4. Separated LovelaceCardFeature cases & entity-filter per-candidate conditions
        #expect(LovelaceCardFeature.parse(from: ["type": .string("valve-open-close")]) == .valveOpenClose)
        #expect(LovelaceCardFeature.parse(from: ["type": .string("humidifier-modes")]) == .humidifierModes([]))
        #expect(LovelaceCardFeature.parse(from: ["type": .string("water-heater-operation-modes")]) == .waterHeaterOperationModes([]))
        #expect(LovelaceCardFeature.parse(from: ["type": .string("lock-open-door")]) == .lockOpenDoor)

        let filterCard = LovelaceCardConfig(
            json: [
                "type": .string("entity-filter"),
                "entities": .array([.string("light.a"), .string("light.b")]),
                "conditions": .array([
                    .object([
                        "condition": .string("state"),
                        "state": .string("on"),
                    ]),
                ]),
            ],
            idPrefix: "ef"
        )
        // Card itself stays visible even though per-row condition omits `entity:`
        #expect(filterCard.visibilityConditions.isEmpty)
        #expect(filterCard.entityFilterConditions.count == 1)
        let snapOn = HAEntitySnapshot(entityID: "light.a", state: "on")
        let snapOff = HAEntitySnapshot(entityID: "light.b", state: "off")
        #expect(filterCard.entityFilterConditions[0].isSatisfied(candidateEntity: snapOn, using: { _ in nil }))
        #expect(!filterCard.entityFilterConditions[0].isSatisfied(candidateEntity: snapOff, using: { _ in nil }))

        // 5. HATVTextScalePreset Codable & HATypography scale lock + HATVTopShelfSnapshot timestamp-insensitive Equatable
        let scaleData = try JSONEncoder().encode(HATVTextScalePreset.large)
        let decodedScale = try JSONDecoder().decode(HATVTextScalePreset.self, from: scaleData)
        #expect(decodedScale == .large)
        HATypography.setScalePreset(.extraLarge)
        #expect(abs(HATypography.currentScale - 1.30) < 0.001)
        HATypography.setScalePreset(.standard)
        #expect(abs(HATypography.currentScale - 1.00) < 0.001)

        let snap1 = HATVTopShelfSnapshot(
            locationName: "Home",
            dashboardTitle: "Matemale",
            lightsOnCount: 3,
            activeClimateCount: 1,
            activeMediaCount: 0,
            totalCamerasCount: 4,
            favoriteCameras: [],
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let snap2 = HATVTopShelfSnapshot(
            locationName: "Home",
            dashboardTitle: "Matemale",
            lightsOnCount: 3,
            activeClimateCount: 1,
            activeMediaCount: 0,
            totalCamerasCount: 4,
            favoriteCameras: [],
            updatedAt: Date(timeIntervalSince1970: 9_999)
        )
        #expect(snap1 == snap2)
    }

    @Test("button_card_templates deep merge, JavaScriptCore evaluation, HTML parsing, badge visibility & profile theme")
    func buttonCardTemplatesJSEvaluationAndThemes() {
        // 1. HAThemesCatalog prioritizes userSelectedTheme over defaultDarkTheme & defaultTheme
        let t1 = HAServerTheme(name: "Matemale Glass", primaryColor: "#03a9f4", lovelaceBackground: "center / cover no-repeat url('/local/bg.jpg')")
        let t2 = HAServerTheme(name: "Fallback Dark", primaryColor: "#ff9800")
        let catalog = HAThemesCatalog(defaultTheme: "default", defaultDarkTheme: "Fallback Dark", userSelectedTheme: "Matemale Glass", themes: [t1, t2])
        #expect(catalog.activeDefaultTheme?.name == "Matemale Glass")

        // 2. Badge visibility inherits badge.entityID when condition omits `entity:`
        let badge = LovelaceBadgeConfig.parse(
            from: .object([
                "type": .string("entity"),
                "entity": .string("sensor.batteries_faibles"),
                "visibility": .array([
                    .object([
                        "condition": .string("numeric_state"),
                        "above": .number(0),
                    ]),
                ]),
            ]),
            index: 0
        )
        #expect(badge != nil)
        let lowBattZero = HAEntitySnapshot(entityID: "sensor.batteries_faibles", state: "0")
        let lowBattTwo = HAEntitySnapshot(entityID: "sensor.batteries_faibles", state: "2")
        #expect(badge?.isVisible(using: { $0 == "sensor.batteries_faibles" ? lowBattZero : nil }) == false)
        #expect(badge?.isVisible(using: { $0 == "sensor.batteries_faibles" ? lowBattTwo : nil }) == true)

        // 3. Recursive button_card_templates deep-merge (`variables`, `custom_fields`, `styles`) + nested `custom_fields.*.card`
        let templates: HAJSONObject = [
            "chip": .object([
                "layout": .string("icon_name"),
                "show_state": .bool(false),
                "styles": .object([
                    "card": .array([.object(["border-radius": .string("12px")])]),
                ]),
            ]),
            "chip_lights": .object([
                "template": .string("chip"),
                "icon": .string("mdi:lightbulb-group"),
                "name": .string("[[[ const arr = variables.lights || []; const on = arr.filter(e => states[e] && states[e].state === 'on').length; return on ? on + ' allumée' : 'Éteintes'; ]]]"),
                "styles": .object([
                    "icon": .array([.object(["color": .string("#ffb300")])]),
                ]),
            ]),
            "room": .object([
                "show_state": .bool(false),
                "custom_fields": .object([
                    "temp": .string("[[[ const t = states[variables.temp]; return `<span style=\"font-size:26px;color:#43a047\">${t ? t.state : '–'}°</span>`; ]]]"),
                    "photo": .string("[[[ return `<div style=\"background:url('/api/image/serve/abc/512x512') center/cover\"></div>`; ]]]"),
                ]),
            ]),
        ]
        let ctx = LovelaceTemplateContext(buttonCardTemplates: templates)
        let roomCard = LovelaceCardConfig(
            json: [
                "type": .string("custom:button-card"),
                "template": .string("room"),
                "name": .string("Salon"),
                "variables": .object(["temp": .string("sensor.salon_temp")]),
                "custom_fields": .object([
                    "controls": .object([
                        "card": .object([
                            "type": .string("custom:button-card"),
                            "template": .string("chip_lights"),
                            "variables": .object([
                                "lights": .array([.string("light.salon_1"), .string("light.salon_2")]),
                            ]),
                        ]),
                    ]),
                ]),
            ],
            idPrefix: "room-salon",
            templateContext: ctx
        )
        #expect(roomCard.kind == .buttonCard)
        // Deep-merged custom_fields preserved `temp` & `photo` from `room` template alongside `controls`
        let mergedCF = roomCard.raw["custom_fields"]?.objectValue
        #expect(mergedCF?["temp"] != nil)
        #expect(mergedCF?["photo"] != nil)
        #expect(roomCard.customFieldCards["controls"] != nil)
        #expect(roomCard.customFieldCards["controls"]?.raw["layout"]?.stringValue == "icon_name")

        // 4. JavaScriptCore evaluation on Apple platforms + HTML parser on all platforms
        let entities: [String: HAEntitySnapshot] = [
            "sensor.salon_temp": HAEntitySnapshot(entityID: "sensor.salon_temp", state: "20.5"),
            "light.salon_1": HAEntitySnapshot(entityID: "light.salon_1", state: "on"),
            "light.salon_2": HAEntitySnapshot(entityID: "light.salon_2", state: "off"),
        ]
        #if canImport(JavaScriptCore)
        let roomEval = ButtonCardJSEvaluator.evaluateCard(roomCard, entities: entities, areas: [])
        #expect(roomEval.name == "Salon")
        #expect(roomEval.customFieldHTML.contains(where: { $0.key == "temp" && $0.html.contains("20.5°") }))
        if let controlsCard = roomCard.customFieldCards["controls"] {
            let chipEval = ButtonCardJSEvaluator.evaluateCard(controlsCard, entities: entities, areas: [])
            #expect(chipEval.name == "1 allumée")
            #expect(chipEval.icon == "mdi:lightbulb-group")
            #expect(chipEval.iconColor == "#ffb300")
        }
        #endif

        // HTML parser extracts photo banner, metric, people avatars, and colored chips
        let photoBlocks = ButtonCardHTMLParser.parse(fieldKey: "photo", html: "<div style=\"background:url('/api/image/serve/abc/512x512') center/cover\"></div>")
        #expect(photoBlocks == [.photoBanner(url: "/api/image/serve/abc/512x512")])

        let metricBlocks = ButtonCardHTMLParser.parse(fieldKey: "temp", html: "<span style=\"font-size:26px;color:#43a047\">20.5°</span><div><ha-icon icon=\"mdi:water-percent\"></ha-icon>48 %</div>")
        if case .metric(let value, let color, let sublines) = metricBlocks.first {
            #expect(value == "20.5°")
            #expect(color == "#43a047")
            #expect(sublines.first?.icon == "mdi:water-percent")
            #expect(sublines.first?.text == "48 %")
        } else {
            Issue.record("Expected metric block from temp HTML")
        }

        let chipBlocks = ButtonCardHTMLParser.parse(fieldKey: "status", html: "<span style=\"border-radius:12px;background:rgba(67,160,71,.18);color:white\"><ha-icon icon=\"mdi:door-closed\"></ha-icon>Fermé</span>")
        if case .chips(let chips) = chipBlocks.first {
            #expect(chips.count == 1)
            #expect(chips[0].icon == "mdi:door-closed")
            #expect(chips[0].text == "Fermé")
        } else {
            Issue.record("Expected chips block from status HTML")
        }

        // 5. Multi-column CSS grid weather forecast strip parsing
        let gridHTML = """
        <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:6px">
            <div><div>Lun</div><ha-icon icon="mdi:weather-sunny"></ha-icon><div>14° / 3°</div></div>
            <div><div>Mar</div><ha-icon icon="mdi:weather-rainy"></ha-icon><div>10° / 1°</div></div>
            <div><div>Mer</div><ha-icon icon="mdi:weather-cloudy"></ha-icon><div>11° / 2°</div></div>
        </div>
        """
        let gridBlocks = ButtonCardHTMLParser.parse(fieldKey: "days", html: gridHTML)
        if case .columns(let cols) = gridBlocks.first {
            #expect(cols.count == 3)
            #expect(cols[0].icon == "mdi:weather-sunny")
            #expect(cols[0].lines.first == "Lun")
            #expect(cols[1].icon == "mdi:weather-rainy")
        } else {
            Issue.record("Expected .columns block from CSS grid forecast HTML")
        }

        // 6. HSL/HSLA CSS color parsing for HACS themes
        #expect(HAEntityColor.resolveLovelaceColor("hsl(210, 80%, 50%)") != nil)
        #expect(HAEntityColor.resolveLovelaceColor("hsla(210, 80%, 50%, 0.6)") != nil)

        // 7. New custom card kinds & Ambient Top Shelf deep link
        #expect(LovelaceCardKind(rawType: "custom:ha-washdata-hero-card") == .washDataHero)
        #expect(LovelaceCardKind(rawType: "custom:hue-like-light-card") == .hueLikeLight)
        #expect(LovelaceCardKind(rawType: "custom:blitzortung-lightning-card") == .lightningCard)
        #expect(LovelaceCardKind(rawType: "custom:windy-card") == .weatherRadar)
        #expect(HATVDeepLink(url: HATVDeepLink.ambient.url) == .ambient)

        #if canImport(JavaScriptCore)
        // Verify revision-cached JSContext reuse returns consistent results across repeated evaluations
        let cached1 = ButtonCardJSEvaluator.evaluateCard(roomCard, entities: entities, areas: [], entitiesRevision: 42)
        let cached2 = ButtonCardJSEvaluator.evaluateCard(roomCard, entities: entities, areas: [], entitiesRevision: 42)
        #expect(cached1 == cached2)
        #endif
    }

    @Test("Button-card state blocks, user visibility, Bubble sub-buttons, Labels, and Top Shelf carousel")
    func comprehensiveOverhaulCapabilities() throws {
        // 1. custom:button-card `state:` conditional block matching
        let fanSnap = HAEntitySnapshot(entityID: "fan.living", state: "on")
        let stateCard = LovelaceCardConfig(
            json: [
                "type": .string("custom:button-card"),
                "entity": .string("fan.living"),
                "name": .string("Fan"),
                "icon": .string("mdi:fan-off"),
                "double_tap_action": .object(["action": .string("more-info")]),
                "state": .array([
                    .object([
                        "value": .string("on"),
                        "icon": .string("mdi:fan"),
                        "color": .string("#4CAF50"),
                        "spin": .bool(true),
                    ]),
                ]),
            ],
            idPrefix: "bc-state"
        )
        let stateEval = ButtonCardJSEvaluator.evaluateCard(
            stateCard,
            entities: ["fan.living": fanSnap],
            areas: [],
            entitiesRevision: 100
        )
        #expect(stateEval.icon == "mdi:fan")
        #expect(stateEval.iconColor == "#4CAF50")
        #expect(stateEval.spin == true)
        #expect(stateCard.doubleTapAction != nil)

        // 2. LovelaceVisibilityCondition `user` condition
        let userCond = LovelaceVisibilityCondition.parse(from: .object([
            "condition": .string("user"),
            "users": .array([.string("user-admin-1")]),
        ]))
        #expect(userCond != nil)
        #expect(userCond?.isSatisfied(using: { _ in nil }, currentUserID: "user-admin-1") == true)
        #expect(userCond?.isSatisfied(using: { _ in nil }, currentUserID: "user-guest-2") == false)

        // 3. Bubble Card `sub_button` & `slider`
        let bubbleCard = LovelaceCardConfig(
            json: [
                "type": .string("custom:bubble-card"),
                "card_type": .string("button"),
                "button_type": .string("slider"),
                "entity": .string("light.living"),
                "sub_button": .array([
                    .object([
                        "entity": .string("switch.lamp"),
                        "icon": .string("mdi:lamp"),
                        "show_state": .bool(true),
                    ]),
                ]),
            ],
            idPrefix: "bubble-1"
        )
        #expect(bubbleCard.bubbleIsSlider == true)
        #expect(bubbleCard.bubbleSubButtons.count == 1)
        #expect(bubbleCard.bubbleSubButtons[0].entityID == "switch.lamp")
        #expect(bubbleCard.bubbleSubButtons[0].showState == true)

        // 4. Top Shelf carousel style & thumbnailRevision equality
        let tsA = HATVTopShelfSnapshot(
            locationName: "Home",
            lightsOnCount: 2,
            activeClimateCount: 1,
            activeMediaCount: 0,
            totalCamerasCount: 3,
            favoriteCameras: [],
            displayStyle: .carousel,
            thumbnailRevision: 1
        )
        let tsB = HATVTopShelfSnapshot(
            locationName: "Home",
            lightsOnCount: 2,
            activeClimateCount: 1,
            activeMediaCount: 0,
            totalCamerasCount: 3,
            favoriteCameras: [],
            displayStyle: .carousel,
            thumbnailRevision: 2
        )
        #expect(tsA != tsB)
        let encoded = try JSONEncoder().encode(tsA)
        let decoded = try JSONDecoder().decode(HATVTopShelfSnapshot.self, from: encoded)
        #expect(decoded == tsA)
        #expect(decoded.displayStyle == .carousel)

        // 5. HAArea primary sensors & labels + HALabel decoding
        let areaJSON = #"{"area_id":"salon","name":"Salon","temperature_entity_id":"sensor.salon_temp","humidity_entity_id":"sensor.salon_hum","labels":["ground_floor"]}"#.data(using: .utf8)!
        let decodedArea = try JSONDecoder().decode(HAArea.self, from: areaJSON)
        #expect(decodedArea.temperatureEntityID == "sensor.salon_temp")
        #expect(decodedArea.humidityEntityID == "sensor.salon_hum")
        #expect(decodedArea.labels == ["ground_floor"])
    }

    @Test("v2.5 timer countdown formatting and new curated background presets")
    func v25TimersAndBackdrops() throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let finishes = now.addingTimeInterval(125) // 2m 05s
        let iso = ISO8601DateFormatter().string(from: finishes)

        let activeTimer = HAEntitySnapshot(
            entityID: "timer.pasta",
            state: "active",
            attributes: [
                "finishes_at": .string(iso),
                "duration": .string("0:10:00"),
            ]
        )
        #expect(activeTimer.timerRemainingSeconds(at: now) == 125)
        #expect(activeTimer.timerFormattedRemaining(at: now) == "02:05")

        let pausedTimer = HAEntitySnapshot(
            entityID: "timer.oven",
            state: "paused",
            attributes: [
                "remaining": .string("1:05:09"),
            ]
        )
        #expect(pausedTimer.timerRemainingSeconds(at: now) == 3909)
        #expect(pausedTimer.timerFormattedRemaining(at: now) == "1:05:09")

        let idleTimer = HAEntitySnapshot(entityID: "timer.idle", state: "idle")
        #expect(idleTimer.timerRemainingSeconds(at: now) == nil)
        #expect(idleTimer.timerFormattedRemaining(at: now) == nil)

        // New curated background presets round-trip cleanly
        for preset in [HATVBackgroundPreset.sunsetHorizon, .forestMist] {
            let data = try JSONEncoder().encode(preset)
            let decoded = try JSONDecoder().decode(HATVBackgroundPreset.self, from: data)
            #expect(decoded == preset)
            #expect(!preset.title.isEmpty)
        }
    }

    @Test("v2.6 dedicated HACS card kinds parse cleanly")
    func v26NewHacsCardKinds() {
        #expect(LovelaceCardKind(rawType: "custom:power-flow-card-plus") == .powerFlowPlus)
        #expect(LovelaceCardKind(rawType: "custom:energy-flow-card-plus") == .powerFlowPlus)
        #expect(LovelaceCardKind(rawType: "custom:mini-media-player") == .miniMediaPlayer)
        #expect(LovelaceCardKind(rawType: "custom:sonos-card") == .miniMediaPlayer)
        #expect(LovelaceCardKind(rawType: "custom:vacuum-card") == .vacuumCard)
        #expect(LovelaceCardKind(rawType: "custom:timer-bar-card") == .timerBar)
        #expect(LovelaceCardKind(rawType: "custom:auto-entities") == .autoEntities)
        #expect(LovelaceCardKind(rawType: "custom:battery-state-card") == .batteryState)
        #expect(LovelaceCardKind(rawType: "custom:trash-card") == .trashCard)
        #expect(LovelaceCardKind(rawType: "custom:sun-card") == .sunMoonCard)
        #expect(LovelaceCardKind(rawType: "custom:moon-card") == .sunMoonCard)
    }
}

