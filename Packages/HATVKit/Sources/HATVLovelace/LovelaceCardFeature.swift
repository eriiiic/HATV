import Foundation
import HATVModels

/// Inline interactive controls attached to Lovelace cards (`hui-card-features` in Home Assistant).
public enum LovelaceCardFeature: Equatable, Hashable, Sendable, Identifiable {
    case toggle
    case button(actionName: String?)
    case lightBrightness
    case lightColorTemp
    case coverOpenClose
    case coverPosition
    case targetTemperature
    case climateHvacModes([String])
    case climatePresetModes([String])
    case fanSpeed
    case mediaPlayerPlayback
    case mediaPlayerVolumeButtons
    case alarmModes([String])
    case lockCommands
    case selectOptions([String])
    case numericInput
    case barGauge(min: Double, max: Double)
    case trendGraph(hours: Int)
    case unknown(String)

    public var id: String {
        switch self {
        case .toggle: return "toggle"
        case .button(let name): return "button-\(name ?? "default")"
        case .lightBrightness: return "light-brightness"
        case .lightColorTemp: return "light-color-temp"
        case .coverOpenClose: return "cover-open-close"
        case .coverPosition: return "cover-position"
        case .targetTemperature: return "target-temperature"
        case .climateHvacModes(let modes): return "climate-hvac-\(modes.joined(separator: ","))"
        case .climatePresetModes(let modes): return "climate-preset-\(modes.joined(separator: ","))"
        case .fanSpeed: return "fan-speed"
        case .mediaPlayerPlayback: return "media-playback"
        case .mediaPlayerVolumeButtons: return "media-volume"
        case .alarmModes(let modes): return "alarm-\(modes.joined(separator: ","))"
        case .lockCommands: return "lock-commands"
        case .selectOptions(let opts): return "select-\(opts.joined(separator: ","))"
        case .numericInput: return "numeric-input"
        case .barGauge(let min, let max): return "bar-\(min)-\(max)"
        case .trendGraph(let hours): return "trend-\(hours)"
        case .unknown(let raw): return "unknown-\(raw)"
        }
    }

    public static func parse(from raw: HAJSONObject) -> LovelaceCardFeature? {
        guard let type = raw["type"]?.stringValue?.lowercased(), !type.isEmpty else {
            return nil
        }

        switch type {
        case "toggle", "humidifier-toggle":
            return .toggle
        case "button":
            return .button(actionName: raw["action_name"]?.stringValue)
        case "light-brightness":
            return .lightBrightness
        case "light-color-temp":
            return .lightColorTemp
        case "cover-open-close", "valve-open-close":
            return .coverOpenClose
        case "cover-position", "valve-position":
            return .coverPosition
        case "target-temperature", "target-humidity":
            return .targetTemperature
        case "climate-hvac-modes":
            let modes = raw["hvac_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .climateHvacModes(modes)
        case "climate-preset-modes":
            let modes = raw["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .climatePresetModes(modes)
        case "fan-speed", "vacuum-fan-speed":
            return .fanSpeed
        case "media-player-playback":
            return .mediaPlayerPlayback
        case "media-player-volume-buttons", "media-player-volume-slider":
            return .mediaPlayerVolumeButtons
        case "alarm-modes":
            let modes = raw["modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .alarmModes(modes)
        case "lock-commands", "lock-open-door":
            return .lockCommands
        case "select-options":
            let options = raw["options"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .selectOptions(options)
        case "numeric-input", "counter-actions":
            return .numericInput
        case "bar-gauge":
            let minVal = raw["min"]?.doubleValue ?? 0
            let maxVal = raw["max"]?.doubleValue ?? 100
            return .barGauge(min: minVal, max: maxVal)
        case "trend-graph":
            let hours = max(1, raw["hours_to_show"]?.intValue ?? 24)
            return .trendGraph(hours: hours)
        default:
            return .unknown(type)
        }
    }

    /// Synthesizes equivalent inline card features from HACS Mushroom card flags (`show_brightness_control`, etc.).
    public static func synthesizeMushroomFeatures(kind: LovelaceCardKind, json: HAJSONObject) -> [LovelaceCardFeature] {
        var result: [LovelaceCardFeature] = []
        switch kind {
        case .mushroomLight:
            if json["show_brightness_control"]?.boolValue == true {
                result.append(.lightBrightness)
            }
            if json["show_color_temp_control"]?.boolValue == true {
                result.append(.lightColorTemp)
            }
        case .mushroomClimate:
            if json["show_temperature_control"]?.boolValue == true {
                result.append(.targetTemperature)
            }
            if let modes = json["hvac_modes"]?.arrayValue?.compactMap(\.stringValue), !modes.isEmpty {
                result.append(.climateHvacModes(modes))
            }
        case .mushroomCover:
            if json["show_buttons_control"]?.boolValue == true {
                result.append(.coverOpenClose)
            }
            if json["show_position_control"]?.boolValue == true {
                result.append(.coverPosition)
            }
        case .mushroomFan:
            if json["show_percentage_control"]?.boolValue == true {
                result.append(.fanSpeed)
            }
        case .mushroomMediaPlayer:
            if !(json["media_controls"]?.arrayValue?.isEmpty ?? true) {
                result.append(.mediaPlayerPlayback)
            }
            if !(json["volume_controls"]?.arrayValue?.isEmpty ?? true) {
                result.append(.mediaPlayerVolumeButtons)
            }
        default:
            break
        }
        return result
    }
}
