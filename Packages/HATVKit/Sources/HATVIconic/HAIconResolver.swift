import Foundation
import HATVModels

/// Resolves Home Assistant `mdi:*` icons, entity domains, device classes, and weather states into SF Symbols.
public enum HAIconResolver {
    public static func symbolName(for entity: HAEntitySnapshot) -> String {
        if let rawIcon = entity.icon, let mapped = symbolName(forRawIcon: rawIcon) {
            return mapped
        }
        return domainSymbolName(
            domain: entity.domain,
            state: entity.state,
            deviceClass: entity.deviceClass,
            isActive: entity.isActive
        )
    }

    public static func symbolName(forRawIcon rawIcon: String?, fallback: String = "square.grid.2x2.fill") -> String {
        guard let rawIcon, let resolved = symbolName(forRawIcon: rawIcon) else {
            return fallback
        }
        return resolved
    }

    public static func symbolName(forRawIcon rawIcon: String) -> String? {
        let normalized = rawIcon
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "mdi:", with: "")
            .replacingOccurrences(of: "hass:", with: "")

        guard !normalized.isEmpty else { return nil }
        if let exact = mdiToSFSymbol[normalized] {
            return exact
        }

        let tokens = Set(normalized.split(separator: "-").map(String.init))
        let isOffVariant = tokens.contains("off") || tokens.contains("outline")

        // Token-safe MDI family heuristics (prevents "card" -> "car.fill" or "wheelchair" -> "desktopcomputer")
        if tokens.contains("lightbulb") || tokens.contains("lamp") || normalized.contains("ceiling-light") || tokens.contains("chandelier") {
            return isOffVariant ? "lightbulb" : "lightbulb.fill"
        }
        if tokens.contains("thermometer") || tokens.contains("thermostat") {
            return "thermometer.medium"
        }
        if tokens.contains("camera") || tokens.contains("cctv") || tokens.contains("webcam") {
            return isOffVariant ? "video.slash.fill" : "video.fill"
        }
        if tokens.contains("garage") {
            return tokens.contains("open") ? "door.garage.open" : "door.garage.closed"
        }
        if tokens.contains("door") {
            return tokens.contains("open") ? "door.left.hand.open" : "door.left.hand.closed"
        }
        if tokens.contains("window") {
            return tokens.contains("open") ? "window.vertical.open" : "window.vertical.closed"
        }
        if tokens.contains("blinds") || tokens.contains("curtains") || normalized.contains("roller-shade") || tokens.contains("shutter") {
            return tokens.contains("open") ? "blinds.horizontal.open" : "blinds.horizontal.closed"
        }
        if tokens.contains("valve") || tokens.contains("pipe") {
            return "spigot.fill"
        }
        if tokens.contains("lock") {
            return tokens.contains("open") || tokens.contains("unlocked") ? "lock.open.fill" : "lock.fill"
        }
        if tokens.contains("television") || tokens.contains("tv") {
            return isOffVariant ? "tv" : "tv.fill"
        }
        if tokens.contains("speaker") || tokens.contains("music") || tokens.contains("soundbar") {
            return "hifispeaker.fill"
        }
        if tokens.contains("fan") {
            return isOffVariant ? "fan" : "fan.fill"
        }
        if tokens.contains("battery") {
            if tokens.contains("charging") { return "battery.100percent.bolt" }
            if tokens.contains("low") || tokens.contains("alert") { return "battery.25percent" }
            return "battery.75percent"
        }
        if normalized.hasPrefix("weather-") || tokens.contains("weather") {
            return weatherSymbolName(for: normalized.replacingOccurrences(of: "weather-", with: ""))
        }
        if tokens.contains("sofa") || tokens.contains("couch") {
            return "sofa.fill"
        }
        if tokens.contains("bed") {
            return "bed.double.fill"
        }
        if tokens.contains("shower") || tokens.contains("bathtub") {
            return "shower.fill"
        }
        if tokens.contains("silverware") || tokens.contains("stove") || tokens.contains("fridge") || tokens.contains("kitchen") {
            return "fork.knife"
        }
        if tokens.contains("desk") || tokens.contains("office") || tokens.contains("monitor") || tokens.contains("laptop") {
            return "desktopcomputer"
        }
        if tokens.contains("chair") && !tokens.contains("wheelchair") {
            return "chair.lounge.fill"
        }
        if tokens.contains("car") || tokens.contains("automobile") {
            return "car.fill"
        }
        if tokens.contains("shield") || tokens.contains("security") {
            return isOffVariant ? "shield.slash.fill" : "shield.lefthalf.filled"
        }
        if tokens.contains("power") || tokens.contains("flash") || tokens.contains("lightning") {
            return "bolt.fill"
        }
        if tokens.contains("water") || tokens.contains("droplet") {
            return isOffVariant ? "drop" : "drop.fill"
        }
        if tokens.contains("fire") || tokens.contains("flame") {
            return "flame.fill"
        }
        if tokens.contains("update") || (tokens.contains("package") && tokens.contains("up")) {
            return "arrow.down.circle.fill"
        }
        if tokens.contains("package") {
            return tokens.contains("check") ? "checkmark.circle.fill" : "shippingbox.fill"
        }
        if tokens.contains("leaf") || tokens.contains("sprout") || tokens.contains("plant") {
            return "leaf.fill"
        }
        if tokens.contains("home") || tokens.contains("house") {
            return "house.fill"
        }

        return nil
    }

    public static func weatherSymbolName(for condition: String?) -> String {
        guard let raw = condition?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return "cloud.sun.fill"
        }
        switch raw {
        case "sunny", "clear", "clear-day", "ensoleillé", "ensoleille":
            return "sun.max.fill"
        case "clear-night", "nuit claire":
            return "moon.stars.fill"
        case "partlycloudy", "partly-cloudy", "éclaircies", "eclaircies", "peu nuageux":
            return "cloud.sun.fill"
        case "cloudy", "nuageux", "très nuageux", "tres nuageux", "couvert":
            return "cloud.fill"
        case "fog", "haze", "mist", "brouillard", "brume":
            return "cloud.fog.fill"
        case "pouring", "pluie forte", "averses":
            return "cloud.heavyrain.fill"
        case "rainy", "drizzle", "pluie", "pluie faible":
            return "cloud.rain.fill"
        case "lightning", "lightning-rainy", "orage", "orages":
            return "cloud.bolt.rain.fill"
        case "snowy", "neige", "averses de neige":
            return "cloud.snow.fill"
        case "snowy-rainy", "hail", "pluie et neige", "grêle", "grele", "verglas":
            return "cloud.sleet.fill"
        case "windy", "windy-variant", "vent", "venteux":
            return "wind"
        case "exceptional":
            return "exclamationmark.triangle.fill"
        default:
            if raw.contains("neige") || raw.contains("snow") { return "cloud.snow.fill" }
            if raw.contains("orage") || raw.contains("thunder") { return "cloud.bolt.rain.fill" }
            if raw.contains("pluie") || raw.contains("rain") || raw.contains("averse") { return "cloud.rain.fill" }
            if raw.contains("soleil") || raw.contains("sun") { return "sun.max.fill" }
            if raw.contains("nuage") || raw.contains("cloud") { return "cloud.sun.fill" }
            return "cloud.sun.fill"
        }
    }

    public static func domainSymbolName(
        domain: HAEntityDomain,
        state: String = "",
        deviceClass: String? = nil,
        isActive: Bool = false
    ) -> String {
        switch domain {
        case .alarmControlPanel:
            return isActive ? "shield.fill" : "shield.slash.fill"
        case .automation:
            return "gearshape.2.fill"
        case .binarySensor:
            return binarySensorSymbol(deviceClass: deviceClass, isActive: isActive)
        case .button, .inputButton, .event:
            return "button.programmable"
        case .calendar, .date:
            return "calendar"
        case .camera:
            return "video.fill"
        case .image:
            return "photo.fill"
        case .climate:
            switch state.lowercased() {
            case "heat": return "flame.fill"
            case "cool": return "snowflake"
            case "heat_cool", "auto": return "thermometer.and.liquid.waves"
            case "off": return "power"
            default: return "thermometer.medium"
            }
        case .counter:
            return "number.circle.fill"
        case .cover:
            switch deviceClass?.lowercased() {
            case "garage", "gate": return isActive ? "door.garage.open" : "door.garage.closed"
            case "curtain": return isActive ? "curtains.open" : "curtains.closed"
            case "blind", "shade", "shutter": return isActive ? "blinds.horizontal.open" : "blinds.horizontal.closed"
            default: return isActive ? "door.left.hand.open" : "door.left.hand.closed"
            }
        case .deviceTracker, .person:
            return isActive ? "person.fill.checkmark" : "person.fill"
        case .fan:
            return isActive ? "fan.fill" : "fan"
        case .humidifier:
            return "humidifier.and.droplets.fill"
        case .inputBoolean, .switch:
            return isActive ? "power.circle.fill" : "power.circle"
        case .inputNumber, .number:
            return "slider.horizontal.3"
        case .inputSelect, .select:
            return "list.bullet.circle.fill"
        case .lawnMower:
            return "leaf.arrow.triangle.circlepath"
        case .light:
            return isActive ? "lightbulb.fill" : "lightbulb"
        case .lock:
            if state.lowercased() == "jammed" {
                return "exclamationmark.lock.fill"
            }
            return isActive ? "lock.open.fill" : "lock.fill"
        case .mediaPlayer:
            return isActive ? "play.tv.fill" : "tv"
        case .plant:
            return "leaf.fill"
        case .remote:
            return "appletvremote.gen4.fill"
        case .scene:
            return "sparkles"
        case .script:
            return "play.rectangle.fill"
        case .sensor:
            return sensorSymbol(deviceClass: deviceClass)
        case .siren:
            return "light.beacon.max.fill"
        case .sun:
            return state.lowercased() == "above_horizon" ? "sun.max.fill" : "moon.fill"
        case .text:
            return "text.bubble.fill"
        case .time:
            return "clock.fill"
        case .timer:
            return "timer"
        case .todo:
            return "checklist"
        case .update:
            return "arrow.down.circle.fill"
        case .vacuum:
            return "fan.floor.fill"
        case .valve:
            return "spigot.fill"
        case .waterHeater:
            return "flame.fill"
        case .weather:
            return weatherSymbolName(for: state)
        case .zone:
            return "mappin.and.ellipse"
        case .unknown:
            return "square.grid.2x2.fill"
        }
    }

    private static func binarySensorSymbol(deviceClass: String?, isActive: Bool) -> String {
        switch deviceClass?.lowercased() {
        case "door": return isActive ? "door.left.hand.open" : "door.left.hand.closed"
        case "window": return isActive ? "window.vertical.open" : "window.vertical.closed"
        case "garage_door": return isActive ? "door.garage.open" : "door.garage.closed"
        case "motion", "occupancy", "presence": return isActive ? "figure.walk.motion" : "figure.stand"
        case "moisture": return isActive ? "drop.triangle.fill" : "drop.fill"
        case "smoke", "gas", "carbon_monoxide": return "smoke.fill"
        case "connectivity": return isActive ? "wifi" : "wifi.slash"
        case "battery": return isActive ? "battery.25percent" : "battery.100percent"
        case "plug", "power": return "powerplug.fill"
        case "lock": return isActive ? "lock.open.fill" : "lock.fill"
        case "sound": return "waveform"
        case "problem", "safety", "tamper": return "exclamationmark.triangle.fill"
        default: return isActive ? "circle.inset.filled" : "circle"
        }
    }

    private static func sensorSymbol(deviceClass: String?) -> String {
        switch deviceClass?.lowercased() {
        case "temperature": return "thermometer.medium"
        case "humidity": return "humidity.fill"
        case "power": return "bolt.fill"
        case "energy": return "bolt.circle.fill"
        case "battery": return "battery.75percent"
        case "illuminance": return "sun.max.fill"
        case "pressure", "atmospheric_pressure": return "barometer"
        case "wind_speed": return "wind"
        case "aqi", "pm25", "pm10", "carbon_dioxide": return "aqi.medium"
        case "gas": return "flame.fill"
        case "water": return "drop.fill"
        case "monetary": return "dollarsign.circle.fill"
        case "signal_strength": return "wifi"
        case "duration", "timestamp": return "clock.fill"
        default: return "gauge.with.dots.needle.50percent"
        }
    }

    private static let mdiToSFSymbol: [String: String] = [
        "view-dashboard": "square.grid.2x2.fill",
        "home": "house.fill",
        "home-assistant": "house.fill",
        "home-thermometer": "thermometer.medium",
        "home-automation": "house.and.flag.fill",
        "floor-plan": "rectangle.split.3x3",
        "sofa": "sofa.fill",
        "bed": "bed.double.fill",
        "bed-king": "bed.double.fill",
        "bathtub": "bathtub.fill",
        "shower": "shower.fill",
        "toilet": "toilet.fill",
        "silverware-fork-knife": "fork.knife",
        "fridge": "refrigerator.fill",
        "stove": "stove.fill",
        "washing-machine": "washer.fill",
        "tumble-dryer": "dryer.fill",
        "dishwasher": "dishwasher.fill",
        "desk": "desktopcomputer",
        "office-building": "building.2.fill",
        "garage": "door.garage.closed",
        "garage-open": "door.garage.open",
        "tree": "tree.fill",
        "flower": "camera.macro",
        "sprout": "leaf.fill",
        "pool": "figure.pool.swim",
        "stairs": "stairs",
        "lightbulb": "lightbulb.fill",
        "lightbulb-off": "lightbulb",
        "lightbulb-outline": "lightbulb",
        "lightbulb-group": "lightbulb.max.fill",
        "lamps": "lamp.table.fill",
        "floor-lamp": "lamp.floor.fill",
        "led-strip": "light.strip.2",
        "thermostat": "thermometer.medium",
        "air-conditioner": "air.conditioner.horizontal.fill",
        "radiator": "heater.vertical.fill",
        "fire": "flame.fill",
        "snowflake": "snowflake",
        "fan": "fan.fill",
        "fan-off": "fan",
        "television": "tv.fill",
        "television-off": "tv",
        "speaker": "hifispeaker.fill",
        "cast": "airplayvideo",
        "music": "music.note",
        "movie": "film.fill",
        "gamepad-variant": "gamecontroller.fill",
        "cctv": "video.fill",
        "video": "video.fill",
        "video-off": "video.slash.fill",
        "doorbell-video": "video.doorbell.fill",
        "lock": "lock.fill",
        "lock-open": "lock.open.fill",
        "lock-alert": "exclamationmark.lock.fill",
        "shield-home": "shield.lefthalf.filled",
        "shield-check": "checkmark.shield.fill",
        "shield-off": "shield.slash.fill",
        "alarm-light": "light.beacon.max.fill",
        "bullhorn": "megaphone.fill",
        "motion-sensor": "figure.walk.motion",
        "flash": "bolt.fill",
        "solar-power": "sun.max.trianglebadge.exclamationmark.fill",
        "solar-panel": "sun.max.fill",
        "transmission-tower": "bolt.horizontal.circle.fill",
        "battery": "battery.75percent",
        "ev-station": "ev.charger.fill",
        "water-percent": "humidity.fill",
        "pipe-valve": "spigot.fill",
        "valve": "spigot.fill",
        "weather-sunny": "sun.max.fill",
        "weather-night": "moon.stars.fill",
        "weather-partly-cloudy": "cloud.sun.fill",
        "weather-cloudy": "cloud.fill",
        "weather-rainy": "cloud.rain.fill",
        "weather-pouring": "cloud.heavyrain.fill",
        "weather-snowy": "cloud.snow.fill",
        "weather-windy": "wind",
        "robot-vacuum": "fan.floor.fill",
        "robot-mower": "leaf.arrow.triangle.circlepath",
        "package": "shippingbox.fill",
        "package-variant": "shippingbox.fill",
        "package-variant-closed": "shippingbox.fill",
        "package-up": "arrow.down.circle.fill",
        "package-check": "checkmark.circle.fill",
        "power": "power",
        "power-plug": "powerplug.fill",
        "power-plug-off": "powerplug",
        "script-text": "play.rectangle.fill",
        "palette": "paintpalette.fill",
        "auto-fix": "sparkles",
        "microphone": "mic.fill",
        "comment-processing": "bubble.left.and.bubble.right.fill",
        "cog": "gearshape.fill",
        "account": "person.fill",
        "account-check": "person.fill.checkmark",
        "bell": "bell.fill",
        "calendar": "calendar",
        "clock": "clock.fill",
        "chart-line": "chart.xyaxis.line",
        "gauge": "gauge.with.dots.needle.50percent",
        "alert": "exclamationmark.triangle.fill",
        "alert-circle": "exclamationmark.circle.fill",
        "check-circle": "checkmark.circle.fill",
        "information": "info.circle.fill",
        "wifi": "wifi",
        "wifi-off": "wifi.slash",
    ]
}
