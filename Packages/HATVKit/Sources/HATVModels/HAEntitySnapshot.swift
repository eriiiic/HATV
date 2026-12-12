import Foundation

/// Immutable, Sendable snapshot of a Home Assistant entity state and its common typed attributes.
public struct HAEntitySnapshot: Identifiable, Equatable, Hashable, Sendable {
    public let entityID: String
    public let domain: HAEntityDomain
    public let state: String
    public let attributes: HAJSONObject
    public let lastChanged: Date?
    public let lastUpdated: Date?

    public var id: String { entityID }

    public init(
        entityID: String,
        state: String,
        attributes: HAJSONObject = [:],
        lastChanged: Date? = nil,
        lastUpdated: Date? = nil
    ) {
        self.entityID = entityID
        let rawDomain = entityID.split(separator: ".", maxSplits: 1).first.map(String.init) ?? entityID
        self.domain = HAEntityDomain(rawValue: rawDomain)
        self.state = state
        self.attributes = attributes
        self.lastChanged = lastChanged
        self.lastUpdated = lastUpdated
    }

    public var friendlyName: String {
        if let name = attributes["friendly_name"]?.stringValue, !name.isEmpty {
            return name
        }
        return entityID
            .split(separator: ".", maxSplits: 1)
            .dropFirst()
            .joined(separator: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }

    public var icon: String? {
        attributes["icon"]?.stringValue
    }

    public var deviceClass: String? {
        attributes["device_class"]?.stringValue
    }

    public var unitOfMeasurement: String? {
        attributes["unit_of_measurement"]?.stringValue
    }

    public var numericState: Double? {
        if let direct = Double(state) {
            return direct
        }
        if state.contains(",") {
            return Double(state.replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    public var isUnavailable: Bool {
        let lower = state.lowercased()
        return lower == "unavailable" || lower == "unknown"
    }

    public var isActive: Bool {
        let lower = state.lowercased()
        switch domain {
        case .climate, .waterHeater:
            return lower != "off" && !isUnavailable
        case .lock:
            return lower == "unlocked" || lower == "unlocking" || lower == "open" || lower == "jammed"
        case .cover, .valve:
            return lower == "open" || lower == "opening"
        case .alarmControlPanel:
            return lower != "disarmed" && !isUnavailable
        case .mediaPlayer:
            return lower == "playing" || lower == "paused" || lower == "buffering" || lower == "on"
        case .person, .deviceTracker:
            return lower == "home"
        case .binarySensor:
            return lower == "on"
        case .plant:
            return lower == "problem"
        default:
            return [
                "on", "open", "playing", "home", "active", "cleaning", "mowing",
                "heating", "cooling", "above_horizon",
            ].contains(lower)
        }
    }

    public var formattedState: String {
        // Scenes and buttons are stateless: HA stores the last-run time (or "unknown" if never run),
        // so show the action instead of a timestamp or "Scening".
        switch domain {
        case .scene:
            return state.lowercased() == "unavailable" ? "Unavailable" : "Activate"
        case .button, .inputButton:
            return state.lowercased() == "unavailable" ? "Unavailable" : "Press"
        default:
            break
        }
        if isUnavailable {
            return state.capitalized
        }

        switch domain {
        case .light:
            if state.lowercased() == "on", let brightnessPercent {
                return "\(brightnessPercent)%"
            }
            return state.capitalized
        case .climate:
            if let current = currentTemperature {
                let unit = temperatureUnit
                return "\(current.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
            }
            if let target = targetTemperature {
                return "\(target.formatted(.number.precision(.fractionLength(0...1))))\(temperatureUnit)"
            }
            if let low = targetTemperatureLow, let high = targetTemperatureHigh {
                let lowStr = low.formatted(.number.precision(.fractionLength(0...1)))
                let highStr = high.formatted(.number.precision(.fractionLength(0...1)))
                return "\(lowStr)–\(highStr)\(temperatureUnit)"
            }
        case .weather:
            if let temp = weatherTemperature {
                return "\(temp.formatted(.number.precision(.fractionLength(0...1))))\(temperatureUnit)"
            }
        case .cover, .valve:
            if let pos = currentPosition, pos > 0 && pos < 100 {
                return "\(pos)%"
            }
        case .mediaPlayer:
            if let title = mediaTitle, !title.isEmpty {
                return title
            }
        case .binarySensor:
            return binarySensorDisplayState
        default:
            break
        }

        if let number = numericState, let unit = unitOfMeasurement, !unit.isEmpty {
            return "\(number.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
        }

        return state
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }

    public var secondaryStatus: String? {
        switch domain {
        case .climate:
            var parts: [String] = []
            if let hvacAction = attributes["hvac_action"]?.stringValue, !hvacAction.isEmpty {
                parts.append(hvacAction.replacingOccurrences(of: "_", with: " ").capitalized)
            } else {
                parts.append(state.replacingOccurrences(of: "_", with: " ").capitalized)
            }
            if let target = targetTemperature {
                parts.append("Target \(target.formatted(.number.precision(.fractionLength(0...1))))\(temperatureUnit)")
            } else if let low = targetTemperatureLow, let high = targetTemperatureHigh {
                let lowStr = low.formatted(.number.precision(.fractionLength(0...1)))
                let highStr = high.formatted(.number.precision(.fractionLength(0...1)))
                parts.append("Target \(lowStr)–\(highStr)\(temperatureUnit)")
            }
            return parts.joined(separator: " · ")
        case .weather:
            return Self.humanizedWeatherCondition(state)
        case .mediaPlayer:
            return mediaArtist ?? appName ?? state.capitalized
        case .camera:
            return (attributes["frontend_stream_type"]?.stringValue ?? state).uppercased()
        default:
            return nil
        }
    }

    public static func humanizedWeatherCondition(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        switch raw.lowercased() {
        case "clear-night": return "Clear Night"
        case "cloudy": return "Cloudy"
        case "exceptional": return "Exceptional"
        case "fog": return "Fog"
        case "hail": return "Hail"
        case "lightning": return "Lightning"
        case "lightning-rainy": return "Thunderstorms"
        case "partlycloudy": return "Partly Cloudy"
        case "pouring": return "Heavy Rain"
        case "rainy": return "Rain"
        case "snowy": return "Snow"
        case "snowy-rainy": return "Sleet"
        case "sunny": return "Sunny"
        case "windy": return "Windy"
        case "windy-variant": return "Windy & Cloudy"
        default:
            return raw
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
        }
    }

    private var binarySensorDisplayState: String {
        let on = state.lowercased() == "on"
        switch deviceClass?.lowercased() {
        case "door", "window", "garage_door", "opening":
            return on ? "Open" : "Closed"
        case "motion", "occupancy", "presence":
            return on ? "Detected" : "Clear"
        case "moisture":
            return on ? "Wet" : "Dry"
        case "smoke", "gas", "carbon_monoxide":
            return on ? "Detected" : "Clear"
        case "lock":
            return on ? "Unlocked" : "Locked"
        case "connectivity":
            return on ? "Connected" : "Disconnected"
        case "battery":
            return on ? "Low" : "Normal"
        case "plug", "power":
            return on ? "Plugged In" : "Unplugged"
        default:
            return on ? "On" : "Off"
        }
    }

    // MARK: - Light Attributes

    public var brightnessPercent: Int? {
        guard let raw = attributes["brightness"]?.doubleValue else { return nil }
        return min(max(Int((raw / 255.0 * 100.0).rounded()), 0), 100)
    }

    public var colorTempKelvin: Int? {
        attributes["color_temp_kelvin"]?.intValue
    }

    public var minColorTempKelvin: Int {
        attributes["min_color_temp_kelvin"]?.intValue ?? 2000
    }

    public var maxColorTempKelvin: Int {
        attributes["max_color_temp_kelvin"]?.intValue ?? 6500
    }

    public var rgbColor: (r: Double, g: Double, b: Double)? {
        guard let array = attributes["rgb_color"]?.arrayValue, array.count >= 3,
              let r = array[0].doubleValue,
              let g = array[1].doubleValue,
              let b = array[2].doubleValue else {
            return nil
        }
        return (r / 255.0, g / 255.0, b / 255.0)
    }

    public var supportedColorModes: [String] {
        attributes["supported_color_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    public var supportsBrightness: Bool {
        if supportedColorModes.contains(where: { $0 != "onoff" }) {
            return true
        }
        return attributes["brightness"] != nil
    }

    public var supportsColorTemp: Bool {
        supportedColorModes.contains("color_temp")
    }

    public var supportsRGBColor: Bool {
        supportedColorModes.contains(where: { ["hs", "rgb", "rgbw", "rgbww", "xy"].contains($0) })
    }

    // MARK: - Climate Attributes

    public var currentTemperature: Double? {
        attributes["current_temperature"]?.doubleValue
    }

    public var targetTemperature: Double? {
        attributes["temperature"]?.doubleValue
    }

    public var targetTemperatureLow: Double? {
        attributes["target_temp_low"]?.doubleValue
    }

    public var targetTemperatureHigh: Double? {
        attributes["target_temp_high"]?.doubleValue
    }

    public var minTemperature: Double {
        attributes["min_temp"]?.doubleValue ?? 10
    }

    public var maxTemperature: Double {
        attributes["max_temp"]?.doubleValue ?? 32
    }

    public var temperatureStep: Double {
        attributes["target_temp_step"]?.doubleValue ?? 0.5
    }

    public var temperatureUnit: String {
        attributes["temperature_unit"]?.stringValue ?? unitOfMeasurement ?? "°"
    }

    public var hvacModes: [String] {
        attributes["hvac_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    public var hvacAction: String? {
        attributes["hvac_action"]?.stringValue
    }

    public var humidity: Int? {
        attributes["current_humidity"]?.intValue ?? attributes["humidity"]?.intValue
    }

    // MARK: - Cover Attributes

    public var currentPosition: Int? {
        attributes["current_position"]?.intValue
    }

    // MARK: - Media Player Attributes

    public var mediaTitle: String? {
        attributes["media_title"]?.stringValue
    }

    public var mediaArtist: String? {
        attributes["media_artist"]?.stringValue ?? attributes["media_series_title"]?.stringValue
    }

    public var appName: String? {
        attributes["app_name"]?.stringValue
    }

    public var entityPicturePath: String? {
        attributes["entity_picture"]?.stringValue
    }

    public var volumePercent: Int? {
        guard let level = attributes["volume_level"]?.doubleValue else { return nil }
        return min(max(Int((level * 100.0).rounded()), 0), 100)
    }

    public var isVolumeMuted: Bool {
        attributes["is_volume_muted"]?.boolValue ?? false
    }

    public var source: String? {
        attributes["source"]?.stringValue
    }

    public var sourceList: [String] {
        attributes["source_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    // MARK: - Weather Attributes

    public var weatherTemperature: Double? {
        domain == .weather ? attributes["temperature"]?.doubleValue : nil
    }

    public var apparentTemperature: Double? {
        attributes["apparent_temperature"]?.doubleValue
    }

    public var dewPoint: Double? {
        attributes["dew_point"]?.doubleValue
    }

    public var uvIndex: Double? {
        attributes["uv_index"]?.doubleValue
    }

    public var visibility: Double? {
        attributes["visibility"]?.doubleValue
    }

    public var visibilityUnit: String? {
        attributes["visibility_unit"]?.stringValue
    }

    public var windSpeed: Double? {
        attributes["wind_speed"]?.doubleValue
    }

    public var windGustSpeed: Double? {
        attributes["wind_gust_speed"]?.doubleValue
    }

    public var windSpeedUnit: String? {
        attributes["wind_speed_unit"]?.stringValue
    }

    public var windBearing: Double? {
        attributes["wind_bearing"]?.doubleValue
    }

    public var windCardinalDirection: String? {
        if let str = attributes["wind_bearing"]?.stringValue, !str.isEmpty, Double(str) == nil {
            return str.uppercased()
        }
        guard let deg = windBearing else { return nil }
        return Self.cardinalDirection(forDegrees: deg)
    }

    public static func cardinalDirection(forDegrees degrees: Double) -> String {
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let normalized = ((degrees.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let idx = Int(((normalized + 22.5) / 45.0).rounded(.down)) % 8
        return directions[idx]
    }

    public var pressure: Double? {
        attributes["pressure"]?.doubleValue
    }

    public var pressureUnit: String? {
        attributes["pressure_unit"]?.stringValue
    }

    // MARK: - Timer Helpers

    public var timerFinishesAt: Date? {
        guard let raw = attributes["finishes_at"]?.stringValue, !raw.isEmpty else { return nil }
        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoWithFractional.date(from: raw) { return d }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }

    public var timerRemainingAttribute: String? {
        attributes["remaining"]?.stringValue
    }

    public var timerDurationAttribute: String? {
        attributes["duration"]?.stringValue
    }

    /// Computes live remaining seconds for an active `timer.*` entity, or parses `remaining` when paused.
    public func timerRemainingSeconds(at referenceDate: Date = .now) -> Int? {
        guard domain == .timer else { return nil }
        if state.lowercased() == "active", let finishesAt = timerFinishesAt {
            return max(0, Int(finishesAt.timeIntervalSince(referenceDate).rounded(.up)))
        }
        if let raw = timerRemainingAttribute ?? timerDurationAttribute {
            return Self.parseHMSDuration(raw)
        }
        return nil
    }

    public func timerFormattedRemaining(at referenceDate: Date = .now) -> String? {
        guard let secs = timerRemainingSeconds(at: referenceDate) else { return nil }
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private static func parseHMSDuration(_ raw: String) -> Int? {
        let parts = raw.split(separator: ":").compactMap { Int($0) }
        if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        } else if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        } else if parts.count == 1 {
            return parts[0]
        }
        return nil
    }
}
