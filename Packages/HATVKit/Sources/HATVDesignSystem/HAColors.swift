import HATVModels
import SwiftUI

/// Home Assistant semantic & domain state colors aligned with `home-assistant/iOS` `HADesignSystem`
/// and adapted for tvOS 26 10-foot contrast over Liquid Glass.
public extension ShapeStyle where Self == Color {
    /// Home Assistant signature brand primary (`#009AC7`).
    static var haPrimary: Color { Color(red: 0.0, green: 154.0 / 255.0, blue: 199.0 / 255.0) }

    /// Home Assistant bright cyan accent (`#18BCF2`).
    static var haAccent: Color { Color(red: 24.0 / 255.0, green: 188.0 / 255.0, blue: 242.0 / 255.0) }

    /// Home Assistant `--info-color` (`#039BE5`).
    static var haInfo: Color { Color(red: 3.0 / 255.0, green: 155.0 / 255.0, blue: 229.0 / 255.0) }

    /// Home Assistant `--warning-color` (`#FFA600`).
    static var haWarning: Color { Color(red: 1.0, green: 166.0 / 255.0, blue: 0.0) }

    /// Home Assistant `--error-color` (`#DB4437`).
    static var haError: Color { Color(red: 219.0 / 255.0, green: 68.0 / 255.0, blue: 55.0 / 255.0) }

    /// Home Assistant `--success-color` (`#43A047`).
    static var haSuccess: Color { Color(red: 67.0 / 255.0, green: 160.0 / 255.0, blue: 71.0 / 255.0) }

    /// Home Assistant amber active state (`#FFC107` / warm light yellow).
    static var haActiveAmber: Color { Color(red: 1.0, green: 193.0 / 255.0, blue: 7.0 / 255.0) }

    /// Home Assistant climate heat orange (`#FF8100`).
    static var haClimateHeat: Color { Color(red: 1.0, green: 129.0 / 255.0, blue: 0.0) }

    /// Home Assistant climate cool blue (`#2B9AF9`).
    static var haClimateCool: Color { Color(red: 43.0 / 255.0, green: 154.0 / 255.0, blue: 249.0 / 255.0) }

    /// Home Assistant media purple (`#673AB7`).
    static var haMediaPurple: Color { Color(red: 138.0 / 255.0, green: 92.0 / 255.0, blue: 246.0 / 255.0) }

    /// Home Assistant inactive neutral icon tint.
    static var haInactive: Color { Color.secondary }
}

public enum HAEntityColor {
    /// Returns the Home Assistant semantic color for an entity based on its domain, state, and RGB attributes.
    public static func accent(for entity: HAEntitySnapshot) -> Color {
        if entity.isUnavailable {
            return .secondary
        }

        if entity.domain == .light, entity.isActive, let rgb = entity.rgbColor {
            return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
        }

        guard entity.isActive else {
            switch entity.domain {
            case .lock:
                return .haSuccess
            case .weather:
                return .haAccent
            case .camera:
                return .haPrimary
            case .sensor:
                return sensorColor(deviceClass: entity.deviceClass)
            default:
                return .secondary
            }
        }

        switch entity.domain {
        case .light, .switch, .inputBoolean:
            return .haActiveAmber
        case .climate, .waterHeater:
            switch entity.state.lowercased() {
            case "heat": return .haClimateHeat
            case "cool": return .haClimateCool
            case "dry": return .haWarning
            default: return .haClimateHeat
            }
        case .fan, .humidifier:
            return .haAccent
        case .mediaPlayer, .remote, .scene, .script:
            return .haMediaPurple
        case .cover:
            return .haInfo
        case .lock:
            return .haWarning
        case .alarmControlPanel:
            return entity.state.lowercased() == "triggered" ? .haError : .haSuccess
        case .binarySensor:
            switch entity.deviceClass?.lowercased() {
            case "smoke", "gas", "carbon_monoxide", "problem", "safety":
                return .haError
            case "moisture", "door", "window", "garage_door", "motion", "occupancy":
                return .haWarning
            default:
                return .haAccent
            }
        case .person, .deviceTracker:
            return .haSuccess
        case .camera:
            return .haPrimary
        case .weather:
            return .haAccent
        case .sensor:
            return sensorColor(deviceClass: entity.deviceClass)
        default:
            return .haPrimary
        }
    }

    private static func sensorColor(deviceClass: String?) -> Color {
        switch deviceClass?.lowercased() {
        case "temperature": return .haClimateHeat
        case "humidity", "water": return .haInfo
        case "power", "energy": return .haActiveAmber
        case "battery": return .haSuccess
        default: return .haPrimary
        }
    }
}
