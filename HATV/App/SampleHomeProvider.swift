import Foundation
import HATVLovelace
import HATVModels

/// Self-contained interactive Sample Home dataset so anyone (including App Store reviewers or new users
/// exploring before connecting Home Assistant) can experience HATV's full Apple TV UI with live controls.
enum SampleHomeProvider {
    static func makeInstanceConfig() -> HAInstanceConfig {
        HAInstanceConfig(
            locationName: "Alpine Sample Home",
            version: "2026.12.0",
            timeZone: TimeZone.current.identifier,
            unitSystem: HAUnitSystem(temperature: "°C", length: "km", pressure: "hPa", windSpeed: "km/h")
        )
    }

    static func makeFloors() -> [HAFloor] {
        [
            HAFloor(floorID: "ground", name: "Ground Floor", level: 0, icon: "mdi:home-floor-0"),
            HAFloor(floorID: "upper", name: "Upper Floor", level: 1, icon: "mdi:home-floor-1"),
            HAFloor(floorID: "exterior", name: "Outdoors", level: 2, icon: "mdi:pine-tree"),
        ]
    }

    static func makeLabels() -> [HALabel] {
        [
            HALabel(labelID: "living", name: "Living Spaces", color: "blue", icon: "mdi:sofa"),
            HALabel(labelID: "security", name: "Security", color: "amber", icon: "mdi:shield-home"),
            HALabel(labelID: "outdoor", name: "Outdoor", color: "green", icon: "mdi:tree"),
        ]
    }

    static func makeAreas() -> [HAArea] {
        [
            HAArea(areaID: "living_room", name: "Living Room", floorID: "ground", icon: "mdi:sofa", temperatureEntityID: "sensor.living_room_temperature", humidityEntityID: "sensor.living_room_humidity", labels: ["living"]),
            HAArea(areaID: "kitchen", name: "Kitchen", floorID: "ground", icon: "mdi:silverware-fork-knife", temperatureEntityID: "sensor.kitchen_temperature", labels: ["living"]),
            HAArea(areaID: "bedroom", name: "Master Bedroom", floorID: "upper", icon: "mdi:bed-king", temperatureEntityID: "sensor.bedroom_temperature", labels: ["living"]),
            HAArea(areaID: "garage", name: "Garage", floorID: "ground", icon: "mdi:garage", labels: ["security"]),
            HAArea(areaID: "garden", name: "Garden", floorID: "exterior", icon: "mdi:flower", labels: ["outdoor", "security"]),
        ]
    }

    static func makeEntityRegistry() -> [String: HAEntityRegistryEntry] {
        let pairs: [(String, String)] = [
            ("light.living_ceiling", "living_room"),
            ("light.living_lamp", "living_room"),
            ("light.kitchen_island", "kitchen"),
            ("light.bedroom_warm", "bedroom"),
            ("light.garden_path", "garden"),
            ("climate.living_room", "living_room"),
            ("media_player.apple_tv_living", "living_room"),
            ("cover.living_blinds", "living_room"),
            ("cover.garage_door", "garage"),
            ("lock.front_door", "living_room"),
            ("alarm_control_panel.home_alarm", "living_room"),
            ("timer.pasta_dinner", "kitchen"),
            ("fan.bedroom_fan", "bedroom"),
            ("sensor.living_room_temperature", "living_room"),
            ("sensor.living_room_humidity", "living_room"),
            ("sensor.kitchen_temperature", "kitchen"),
            ("sensor.bedroom_temperature", "bedroom"),
        ]
        var dict: [String: HAEntityRegistryEntry] = [:]
        for (eid, aid) in pairs {
            dict[eid] = HAEntityRegistryEntry(entityID: eid, areaID: aid)
        }
        return dict
    }

    static func makeEntities() -> [String: HAEntitySnapshot] {
        let finishes = ISO8601DateFormatter().string(from: Date().addingTimeInterval(14 * 60 + 35))
        let list: [HAEntitySnapshot] = [
            HAEntitySnapshot(entityID: "light.living_ceiling", state: "on", attributes: [
                "friendly_name": .string("Living Ceiling"),
                "brightness": .number(198),
                "supported_color_modes": .array([.string("color_temp"), .string("brightness")]),
                "color_temp_kelvin": .number(3200),
            ]),
            HAEntitySnapshot(entityID: "light.living_lamp", state: "on", attributes: [
                "friendly_name": .string("Floor Lamp"),
                "brightness": .number(140),
                "rgb_color": .array([.number(255), .number(180), .number(95)]),
                "supported_color_modes": .array([.string("rgb")]),
            ]),
            HAEntitySnapshot(entityID: "light.kitchen_island", state: "off", attributes: [
                "friendly_name": .string("Kitchen Island"),
                "supported_color_modes": .array([.string("brightness")]),
            ]),
            HAEntitySnapshot(entityID: "light.bedroom_warm", state: "off", attributes: [
                "friendly_name": .string("Bedroom Lamp"),
                "supported_color_modes": .array([.string("brightness")]),
            ]),
            HAEntitySnapshot(entityID: "light.garden_path", state: "on", attributes: [
                "friendly_name": .string("Garden Path Lights"),
            ]),
            HAEntitySnapshot(entityID: "climate.living_room", state: "heat", attributes: [
                "friendly_name": .string("Living Thermostat"),
                "current_temperature": .number(21.4),
                "temperature": .number(22.0),
                "hvac_action": .string("heating"),
                "hvac_modes": .array([.string("off"), .string("heat"), .string("cool"), .string("auto")]),
                "min_temp": .number(15),
                "max_temp": .number(28),
            ]),
            HAEntitySnapshot(entityID: "weather.home", state: "partlycloudy", attributes: [
                "friendly_name": .string("Alpine Weather"),
                "temperature": .number(16.5),
                "temperature_unit": .string("°C"),
                "humidity": .number(54),
                "wind_speed": .number(12),
                "wind_speed_unit": .string("km/h"),
                "pressure": .number(1018),
                "pressure_unit": .string("hPa"),
            ]),
            HAEntitySnapshot(entityID: "media_player.apple_tv_living", state: "playing", attributes: [
                "friendly_name": .string("Living Room Apple TV"),
                "media_title": .string("The Lighthouse Keepers · S1 E3"),
                "media_artist": .string("Harbour Lights Studio"),
                "app_name": .string("TV"),
                "volume_level": .number(0.45),
            ]),
            HAEntitySnapshot(entityID: "cover.living_blinds", state: "open", attributes: [
                "friendly_name": .string("Living Room Blinds"),
                "current_position": .number(75),
                "device_class": .string("blind"),
            ]),
            HAEntitySnapshot(entityID: "cover.garage_door", state: "closed", attributes: [
                "friendly_name": .string("Garage Door"),
                "current_position": .number(0),
                "device_class": .string("garage"),
            ]),
            HAEntitySnapshot(entityID: "lock.front_door", state: "locked", attributes: [
                "friendly_name": .string("Front Door Lock"),
            ]),
            HAEntitySnapshot(entityID: "alarm_control_panel.home_alarm", state: "armed_home", attributes: [
                "friendly_name": .string("Home Security"),
                "code_format": .string("number"),
            ]),
            HAEntitySnapshot(entityID: "timer.pasta_dinner", state: "active", attributes: [
                "friendly_name": .string("Dinner Timer"),
                "duration": .string("0:15:00"),
                "remaining": .string("0:14:35"),
                "finishes_at": .string(finishes),
            ]),
            HAEntitySnapshot(entityID: "fan.bedroom_fan", state: "on", attributes: [
                "friendly_name": .string("Bedroom Fan"),
                "percentage": .number(40),
            ]),
            HAEntitySnapshot(entityID: "person.alex", state: "home", attributes: [
                "friendly_name": .string("Alex"),
            ]),
            HAEntitySnapshot(entityID: "person.sam", state: "home", attributes: [
                "friendly_name": .string("Sam"),
            ]),
            HAEntitySnapshot(entityID: "sensor.living_room_temperature", state: "21.4", attributes: [
                "friendly_name": .string("Living Room Temp"),
                "device_class": .string("temperature"),
                "unit_of_measurement": .string("°C"),
            ]),
            HAEntitySnapshot(entityID: "sensor.living_room_humidity", state: "46", attributes: [
                "friendly_name": .string("Living Room Humidity"),
                "device_class": .string("humidity"),
                "unit_of_measurement": .string("%"),
            ]),
            HAEntitySnapshot(entityID: "sensor.kitchen_temperature", state: "22.1", attributes: [
                "friendly_name": .string("Kitchen Temp"),
                "device_class": .string("temperature"),
                "unit_of_measurement": .string("°C"),
            ]),
            HAEntitySnapshot(entityID: "sensor.bedroom_temperature", state: "19.5", attributes: [
                "friendly_name": .string("Bedroom Temp"),
                "device_class": .string("temperature"),
                "unit_of_measurement": .string("°C"),
            ]),
            HAEntitySnapshot(entityID: "sensor.home_power", state: "1420", attributes: [
                "friendly_name": .string("Home Power"),
                "device_class": .string("power"),
                "unit_of_measurement": .string("W"),
            ]),
            HAEntitySnapshot(entityID: "sensor.solar_power", state: "3180", attributes: [
                "friendly_name": .string("Solar Generation"),
                "device_class": .string("power"),
                "unit_of_measurement": .string("W"),
            ]),
            HAEntitySnapshot(entityID: "sensor.grid_fossil_percentage", state: "18", attributes: [
                "friendly_name": .string("Grid Fossil Share"),
                "unit_of_measurement": .string("%"),
            ]),
            // Security Dashboard Demo Entities
            HAEntitySnapshot(entityID: "lock.back_patio", state: "locked", attributes: [
                "friendly_name": .string("Back Patio Lock"),
            ], lastChanged: Date().addingTimeInterval(-3600)),
            HAEntitySnapshot(entityID: "binary_sensor.kitchen_smoke", state: "off", attributes: [
                "friendly_name": .string("Kitchen Smoke Detector"),
                "device_class": .string("smoke"),
            ], lastChanged: Date().addingTimeInterval(-7200)),
            HAEntitySnapshot(entityID: "binary_sensor.utility_water_leak", state: "off", attributes: [
                "friendly_name": .string("Utility Room Water Leak"),
                "device_class": .string("moisture"),
            ], lastChanged: Date().addingTimeInterval(-5400)),
            HAEntitySnapshot(entityID: "binary_sensor.front_door_contact", state: "off", attributes: [
                "friendly_name": .string("Front Door Sensor"),
                "device_class": .string("door"),
            ], lastChanged: Date().addingTimeInterval(-1800)),
            HAEntitySnapshot(entityID: "binary_sensor.living_window", state: "on", attributes: [
                "friendly_name": .string("Living Room Window"),
                "device_class": .string("window"),
            ], lastChanged: Date().addingTimeInterval(-900)),
            HAEntitySnapshot(entityID: "binary_sensor.driveway_motion", state: "off", attributes: [
                "friendly_name": .string("Driveway Motion"),
                "device_class": .string("motion"),
            ], lastChanged: Date().addingTimeInterval(-420)),
            HAEntitySnapshot(entityID: "siren.indoor_siren", state: "off", attributes: [
                "friendly_name": .string("Indoor Security Siren"),
            ], lastChanged: Date().addingTimeInterval(-14400)),
            HAEntitySnapshot(entityID: "scene.goodnight_security", state: "scening", attributes: [
                "friendly_name": .string("Goodnight & Lock Up"),
            ]),
            HAEntitySnapshot(entityID: "scene.movie_night", state: "scening", attributes: [
                "friendly_name": .string("Movie Night"),
                "icon": .string("mdi:movie-open"),
            ]),
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.entityID, $0) })
    }

    static func makeDashboardConfig() -> LovelaceDashboardConfig {
        let json: HAJSONObject = [
            "title": .string("Sample Home"),
            "views": .array([
                .object([
                    "title": .string("Living Room"),
                    "path": .string("home"),
                    "icon": .string("mdi:home"),
                    "type": .string("sections"),
                    "max_columns": .number(3),
                    "sections": .array([
                        .object([
                            "type": .string("grid"),
                            "title": .string("Lighting & Ambience"),
                            "cards": .array([
                                .object(["type": .string("custom:bubble-card"), "card_type": .string("button"), "button_type": .string("slider"), "entity": .string("light.living_ceiling"), "name": .string("Living Ceiling")]),
                                .object(["type": .string("custom:bubble-card"), "card_type": .string("button"), "button_type": .string("slider"), "entity": .string("light.living_lamp"), "name": .string("Floor Lamp")]),
                                .object(["type": .string("tile"), "entity": .string("light.kitchen_island")]),
                                .object(["type": .string("tile"), "entity": .string("light.garden_path")]),
                            ]),
                        ]),
                        .object([
                            "type": .string("grid"),
                            "title": .string("Climate, Weather & Timer"),
                            "cards": .array([
                                .object(["type": .string("thermostat"), "entity": .string("climate.living_room")]),
                                .object(["type": .string("weather-forecast"), "entity": .string("weather.home")]),
                                .object(["type": .string("tile"), "entity": .string("timer.pasta_dinner")]),
                            ]),
                        ]),
                        .object([
                            "type": .string("grid"),
                            "title": .string("Scenes & Sensors"),
                            "cards": .array([
                                .object(["type": .string("button"), "entity": .string("scene.movie_night"), "name": .string("Movie Night"), "tap_action": .object(["action": .string("toggle")])]),
                                .object(["type": .string("button"), "entity": .string("scene.goodnight_security"), "name": .string("Goodnight"), "tap_action": .object(["action": .string("toggle")])]),
                                .object([
                                    "type": .string("entities"),
                                    "title": .string("Climate Sensors"),
                                    "entities": .array([
                                        .string("sensor.living_room_temperature"),
                                        .string("sensor.living_room_humidity"),
                                        .string("sensor.kitchen_temperature"),
                                        .string("sensor.bedroom_temperature"),
                                    ]),
                                ]),
                                .object([
                                    "type": .string("sensor"),
                                    "entity": .string("sensor.living_room_temperature"),
                                    "name": .string("Living Room"),
                                    "graph": .string("line"),
                                    "hours_to_show": .number(24),
                                ]),
                            ]),
                        ]),
                        .object([
                            "type": .string("grid"),
                            "title": .string("Security & Media"),
                            "cards": .array([
                                .object(["type": .string("media-control"), "entity": .string("media_player.apple_tv_living")]),
                                .object(["type": .string("tile"), "entity": .string("lock.front_door")]),
                                .object(["type": .string("tile"), "entity": .string("cover.garage_door")]),
                                .object(["type": .string("tile"), "entity": .string("alarm_control_panel.home_alarm")]),
                            ]),
                        ]),
                    ]),
                ]),
            ]),
        ]
        return LovelaceDashboardConfig(json: json)
    }

    /// Entities pinned to the Favorites row when Sample Home opens.
    static let favoriteEntityIDs = [
        "scene.movie_night",
        "light.living_ceiling",
        "climate.living_room",
        "lock.front_door",
    ]

    /// A smooth, deterministic day curve ending at the current reading, so graphs have something to draw offline.
    static func makeHistory(current: Double, hours: Int, now: Date = Date()) -> [HAHistoryPoint] {
        let steps = max(12, min(hours * 4, 96))
        let span = Double(max(1, hours)) * 3600
        let amplitude = max(0.6, abs(current) * 0.06)
        return (0...steps).map { i in
            let fraction = Double(i) / Double(steps)
            let phase = fraction * 2 * Double.pi
            // 0 at both ends, a broad hump mid-period plus a small ripple.
            let value = current + amplitude * (0.8 * (1 + sin(phase - .pi / 2)) + 0.2 * sin(phase * 3))
            return HAHistoryPoint(timestamp: now.addingTimeInterval(-span * (1 - fraction)), value: (value * 10).rounded() / 10)
        }
    }

    static func makeWeatherForecast() -> [HAWeatherForecastEntry] {
        let now = Date()
        return [
            HAWeatherForecastEntry(datetime: now, condition: "partlycloudy", temperature: 18, lowTemperature: 9),
            HAWeatherForecastEntry(datetime: now.addingTimeInterval(86_400), condition: "sunny", temperature: 21, lowTemperature: 10),
            HAWeatherForecastEntry(datetime: now.addingTimeInterval(86_400 * 2), condition: "rainy", temperature: 14, lowTemperature: 8),
            HAWeatherForecastEntry(datetime: now.addingTimeInterval(86_400 * 3), condition: "cloudy", temperature: 16, lowTemperature: 7),
            HAWeatherForecastEntry(datetime: now.addingTimeInterval(86_400 * 4), condition: "sunny", temperature: 20, lowTemperature: 9),
        ]
    }
}
