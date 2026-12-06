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
    case coverTiltPosition
    case valveOpenClose
    case valvePosition
    case targetTemperature
    case targetHumidity
    case humidifierModes([String])
    case waterHeaterOperationModes([String])
    case climateHvacModes([String])
    case climatePresetModes([String])
    case climateFanModes([String])
    case fanSpeed
    case fanOscillate
    case fanDirection
    case fanPresetModes([String])
    case vacuumFanSpeed
    case mediaPlayerPlayback
    case mediaPlayerVolumeButtons
    case alarmModes([String])
    case lockCommands
    case lockOpenDoor
    case vacuumCommands([String])
    case lawnMowerCommands([String])
    case updateActions
    case selectOptions([String])
    case numericInput
    case counterActions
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
        case .coverTiltPosition: return "cover-tilt-position"
        case .valveOpenClose: return "valve-open-close"
        case .valvePosition: return "valve-position"
        case .targetTemperature: return "target-temperature"
        case .targetHumidity: return "target-humidity"
        case .humidifierModes(let modes): return "humidifier-modes-\(modes.joined(separator: ","))"
        case .waterHeaterOperationModes(let modes): return "water-heater-modes-\(modes.joined(separator: ","))"
        case .climateHvacModes(let modes): return "climate-hvac-\(modes.joined(separator: ","))"
        case .climatePresetModes(let modes): return "climate-preset-\(modes.joined(separator: ","))"
        case .climateFanModes(let modes): return "climate-fan-\(modes.joined(separator: ","))"
        case .fanSpeed: return "fan-speed"
        case .fanOscillate: return "fan-oscillate"
        case .fanDirection: return "fan-direction"
        case .fanPresetModes(let modes): return "fan-preset-\(modes.joined(separator: ","))"
        case .vacuumFanSpeed: return "vacuum-fan-speed"
        case .mediaPlayerPlayback: return "media-playback"
        case .mediaPlayerVolumeButtons: return "media-volume"
        case .alarmModes(let modes): return "alarm-\(modes.joined(separator: ","))"
        case .lockCommands: return "lock-commands"
        case .lockOpenDoor: return "lock-open-door"
        case .vacuumCommands(let cmds): return "vacuum-\(cmds.joined(separator: ","))"
        case .lawnMowerCommands(let cmds): return "lawn-mower-\(cmds.joined(separator: ","))"
        case .updateActions: return "update-actions"
        case .selectOptions(let opts): return "select-\(opts.joined(separator: ","))"
        case .numericInput: return "numeric-input"
        case .counterActions: return "counter-actions"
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
        case "water-heater-operation-modes":
            let modes = raw["operation_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .waterHeaterOperationModes(modes)
        case "button":
            return .button(actionName: raw["action_name"]?.stringValue)
        case "lawn-mower-commands":
            let cmds = raw["commands"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .lawnMowerCommands(cmds)
        case "light-brightness":
            return .lightBrightness
        case "light-color-temp":
            return .lightColorTemp
        case "cover-open-close":
            return .coverOpenClose
        case "cover-position":
            return .coverPosition
        case "cover-tilt-position", "cover-tilt":
            return .coverTiltPosition
        case "valve-open-close":
            return .valveOpenClose
        case "valve-position":
            return .valvePosition
        case "target-temperature":
            return .targetTemperature
        case "target-humidity":
            return .targetHumidity
        case "humidifier-modes":
            let modes = raw["modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .humidifierModes(modes)
        case "climate-hvac-modes":
            let modes = raw["hvac_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .climateHvacModes(modes)
        case "climate-preset-modes":
            let modes = raw["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .climatePresetModes(modes)
        case "climate-fan-modes":
            let modes = raw["fan_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .climateFanModes(modes)
        case "fan-speed":
            return .fanSpeed
        case "fan-oscillate":
            return .fanOscillate
        case "fan-direction":
            return .fanDirection
        case "fan-preset-modes":
            let modes = raw["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .fanPresetModes(modes)
        case "vacuum-fan-speed":
            return .vacuumFanSpeed
        case "media-player-playback":
            return .mediaPlayerPlayback
        case "media-player-volume-buttons", "media-player-volume-slider":
            return .mediaPlayerVolumeButtons
        case "alarm-modes":
            let modes = raw["modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .alarmModes(modes)
        case "lock-commands":
            return .lockCommands
        case "lock-open-door":
            return .lockOpenDoor
        case "vacuum-commands":
            let cmds = raw["commands"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .vacuumCommands(cmds)
        case "update-actions":
            return .updateActions
        case "select-options":
            let options = raw["options"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return .selectOptions(options)
        case "numeric-input":
            return .numericInput
        case "counter-actions":
            return .counterActions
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
            if json["show_temperature_control"]?.boolValue != false {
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
            if json["show_tilt_position_control"]?.boolValue == true {
                result.append(.coverTiltPosition)
            }
        case .mushroomFan:
            if json["show_percentage_control"]?.boolValue == true {
                result.append(.fanSpeed)
            }
            if json["show_oscillate_control"]?.boolValue == true {
                result.append(.fanOscillate)
            }
        case .mushroomHumidifier:
            if json["show_target_humidity_control"]?.boolValue != false {
                result.append(.targetHumidity)
            }
        case .mushroomMediaPlayer:
            if !(json["media_controls"]?.arrayValue?.isEmpty ?? true) {
                result.append(.mediaPlayerPlayback)
            }
            if !(json["volume_controls"]?.arrayValue?.isEmpty ?? true) {
                result.append(.mediaPlayerVolumeButtons)
            }
        case .mushroomLock:
            result.append(.lockCommands)
        case .mushroomAlarmPanel:
            let modes = json["states"]?.arrayValue?.compactMap(\.stringValue) ?? []
            result.append(.alarmModes(modes))
        case .mushroomNumber:
            result.append(.numericInput)
        case .mushroomSelect:
            result.append(.selectOptions([]))
        case .mushroomVacuum:
            let cmds = json["commands"]?.arrayValue?.compactMap(\.stringValue) ?? []
            result.append(.vacuumCommands(cmds))
        case .mushroomUpdate:
            if json["show_buttons_control"]?.boolValue == true {
                result.append(.updateActions)
            }
        default:
            break
        }
        return result
    }
}
