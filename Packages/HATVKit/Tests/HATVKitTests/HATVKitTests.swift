import Foundation
@testable import HATVIconic
@testable import HATVLovelace
@testable import HATVModels
@testable import HATVNetworking
import Testing

@Suite("HATVKit Core Tests")
struct HATVKitTests {
    @Test("HAEntityDomain preserves unknown domains safely")
    func domainUnknownFallback() throws {
        let json = Data(#""future_ha_domain""#.utf8)
        let decoded = try JSONDecoder().decode(HAEntityDomain.self, from: json)
        #expect(decoded == .unknown("future_ha_domain"))
        #expect(decoded.rawValue == "future_ha_domain")
        #expect(HAEntityDomain(rawValue: "light").isToggleable)
        #expect(!HAEntityDomain(rawValue: "sensor").isToggleable)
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

    @Test("Lovelace parser handles sections, actions, visibility, and unknown cards")
    func lovelaceParsing() {
        let json: HAJSONObject = [
            "title": .string("Home"),
            "views": .array([
                .object([
                    "title": .string("Living"),
                    "path": .string("living"),
                    "type": .string("sections"),
                    "sections": .array([
                        .object([
                            "title": .string("Lights"),
                            "cards": .array([
                                .object([
                                    "type": .string("tile"),
                                    "entity": .string("light.sofa"),
                                    "tap_action": .object(["action": .string("toggle")]),
                                ]),
                                .object([
                                    "type": .string("custom:future-card"),
                                    "entity": .string("sensor.power"),
                                    "visibility": .array([
                                        .object([
                                            "entity": .string("input_boolean.show_power"),
                                            "state": .string("on"),
                                        ]),
                                    ]),
                                ]),
                            ]),
                        ]),
                    ]),
                ]),
            ]),
        ]

        let dashboard = LovelaceDashboardConfig(json: json)
        #expect(dashboard.views.count == 1)
        #expect(dashboard.views[0].sections.count == 1)
        let cards = dashboard.views[0].sections[0].cards
        #expect(cards.count == 2)
        #expect(cards[0].kind == .tile)
        #expect(cards[0].tapAction == .toggle(entityID: "light.sofa"))
        #expect(cards[1].kind == .custom("future-card"))

        let hidden = cards[1].isVisible { _ in
            HAEntitySnapshot(entityID: "input_boolean.show_power", state: "off")
        }
        let shown = cards[1].isVisible { _ in
            HAEntitySnapshot(entityID: "input_boolean.show_power", state: "on")
        }
        #expect(!hidden)
        #expect(shown)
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

    @Test("HATVDeepLink round-trips URLs cleanly")
    func deepLinkRoundTrip() {
        let links: [HATVDeepLink] = [
            .dashboards,
            .areas,
            .cameras,
            .assist,
            .camera(entityID: "camera.front_door"),
            .area(areaID: "living_room"),
        ]
        for link in links {
            #expect(HATVDeepLink(url: link.url) == link)
        }
    }

    @Test("History parser extracts numeric and binary entity samples")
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
    }
}
