import HATVModels
import SwiftUI
import UIKit

/// Home Assistant semantic & domain state colors aligned with `home-assistant/iOS` `HADesignSystem`
/// and adapted for tvOS 26 10-foot contrast over Liquid Glass.
public extension ShapeStyle where Self == Color {
    /// Home Assistant signature brand primary (`#009AC7`).
    static var haPrimary: Color { .haAdaptive(dark: Color(red: 0.0, green: 154.0 / 255.0, blue: 199.0 / 255.0), light: Color(red: 0.0 / 255.0, green: 110.0 / 255.0, blue: 143.0 / 255.0)) }

    /// Home Assistant bright cyan accent (`#18BCF2`).
    static var haAccent: Color { .haAdaptive(dark: Color(red: 24.0 / 255.0, green: 188.0 / 255.0, blue: 242.0 / 255.0), light: Color(red: 10.0 / 255.0, green: 116.0 / 255.0, blue: 163.0 / 255.0)) }

    /// Home Assistant `--info-color` (`#039BE5`).
    static var haInfo: Color { .haAdaptive(dark: Color(red: 3.0 / 255.0, green: 155.0 / 255.0, blue: 229.0 / 255.0), light: Color(red: 2.0 / 255.0, green: 106.0 / 255.0, blue: 168.0 / 255.0)) }

    /// Home Assistant `--warning-color` (`#FFA600`).
    static var haWarning: Color { .haAdaptive(dark: Color(red: 1.0, green: 166.0 / 255.0, blue: 0.0), light: Color(red: 154.0 / 255.0, green: 88.0 / 255.0, blue: 0.0 / 255.0)) }

    /// Home Assistant `--error-color` (`#DB4437`).
    static var haError: Color { .haAdaptive(dark: Color(red: 219.0 / 255.0, green: 68.0 / 255.0, blue: 55.0 / 255.0), light: Color(red: 183.0 / 255.0, green: 36.0 / 255.0, blue: 36.0 / 255.0)) }

    /// Home Assistant `--success-color` (`#43A047`).
    static var haSuccess: Color { .haAdaptive(dark: Color(red: 67.0 / 255.0, green: 160.0 / 255.0, blue: 71.0 / 255.0), light: Color(red: 46.0 / 255.0, green: 125.0 / 255.0, blue: 50.0 / 255.0)) }

    /// Home Assistant amber active state (`#FFC107` / warm light yellow).
    static var haActiveAmber: Color { .haAdaptive(dark: Color(red: 1.0, green: 193.0 / 255.0, blue: 7.0 / 255.0), light: Color(red: 143.0 / 255.0, green: 94.0 / 255.0, blue: 0.0 / 255.0)) }

    /// Home Assistant climate heat orange (`#FF8100`).
    static var haClimateHeat: Color { .haAdaptive(dark: Color(red: 1.0, green: 129.0 / 255.0, blue: 0.0), light: Color(red: 173.0 / 255.0, green: 72.0 / 255.0, blue: 0.0 / 255.0)) }

    /// Home Assistant climate cool blue (`#2B9AF9`).
    static var haClimateCool: Color { .haAdaptive(dark: Color(red: 43.0 / 255.0, green: 154.0 / 255.0, blue: 249.0 / 255.0), light: Color(red: 21.0 / 255.0, green: 95.0 / 255.0, blue: 184.0 / 255.0)) }

    /// Home Assistant media purple (`#673AB7`).
    static var haMediaPurple: Color { .haAdaptive(dark: Color(red: 138.0 / 255.0, green: 92.0 / 255.0, blue: 246.0 / 255.0), light: Color(red: 99.0 / 255.0, green: 55.0 / 255.0, blue: 201.0 / 255.0)) }

    /// Home Assistant inactive neutral icon tint.
    static var haInactive: Color { Color.secondary }
}

public extension Color {
    /// A color that resolves against the environment's color scheme: the darker `light` variant keeps
    /// amber, orange and green text readable on Light cards (Settings › Appearance › Card Style).
    static func haAdaptive(dark: Color, light: Color) -> Color {
        let darkUI = UIColor(dark)
        let lightUI = UIColor(light)
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .light ? lightUI : darkUI
        })
    }
}

public enum HAEntityColor {
    /// Returns the Home Assistant semantic color for an entity based on its domain, state, and RGB attributes.
    public static func accent(for entity: HAEntitySnapshot) -> Color {
        if entity.isUnavailable {
            return .secondary
        }

        if entity.domain == .light, entity.isActive, let rgb = entity.rgbColor {
            // Bulb colors are often pale (warm white); on Light cards use a deeper shade of the same hue.
            let lum = 0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b
            let factor = lum > 0.35 ? 0.35 / lum : 1.0
            return .haAdaptive(
                dark: Color(red: rgb.r, green: rgb.g, blue: rgb.b),
                light: Color(red: rgb.r * factor, green: rgb.g * factor, blue: rgb.b * factor)
            )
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
            case "heat_cool", "auto": return .haPrimary
            default: return .haClimateHeat
            }
        case .fan, .humidifier:
            return .haAccent
        case .mediaPlayer, .remote, .scene, .script:
            return .haMediaPurple
        case .cover, .valve:
            return .haInfo
        case .lock:
            return entity.state.lowercased() == "jammed" ? .haError : .haWarning
        case .siren, .plant:
            return .haError
        case .alarmControlPanel:
            return entity.state.lowercased() == "triggered" ? .haError : .haSuccess
        case .binarySensor:
            switch entity.deviceClass?.lowercased() {
            case "smoke", "gas", "carbon_monoxide", "problem", "safety", "tamper":
                return .haError
            case "moisture", "door", "window", "garage_door", "motion", "occupancy":
                return .haWarning
            default:
                return .haAccent
            }
        case .person, .deviceTracker, .lawnMower:
            return .haSuccess
        case .camera, .image:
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

    /// Resolves a Lovelace / Mushroom named color token (e.g. `"amber"`, `"deep-orange"`, `"primary"`, `"state"`)
    /// or `#RRGGBB` hex string to the matching Home Assistant frontend color.
    public static func resolveLovelaceColor(_ raw: String?, fallbackEntity: HAEntitySnapshot? = nil) -> Color? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let lower = raw.lowercased()
        if lower == "state" {
            return fallbackEntity.map(accent(for:))
        }
        if lower.hasPrefix("#") {
            return hexColor(lower)
        }
        if lower.hasPrefix("rgb") {
            return rgbFunctionColor(lower)
        }
        if lower.hasPrefix("hsl") {
            return hslFunctionColor(lower)
        }

        switch lower {
        case "primary": return .haPrimary
        case "accent": return .haAccent
        case "info": return .haInfo
        case "warning": return .haWarning
        case "error", "danger": return .haError
        case "success": return .haSuccess
        case "red": return Color(red: 0.96, green: 0.26, blue: 0.21)
        case "pink": return Color(red: 0.91, green: 0.12, blue: 0.39)
        case "purple": return Color(red: 0.61, green: 0.15, blue: 0.69)
        case "deep-purple", "deep_purple": return Color(red: 0.40, green: 0.23, blue: 0.72)
        case "indigo": return Color(red: 0.25, green: 0.32, blue: 0.71)
        case "blue": return Color(red: 0.13, green: 0.59, blue: 0.95)
        case "light-blue", "light_blue": return .haInfo
        case "cyan": return Color(red: 0.00, green: 0.74, blue: 0.83)
        case "teal": return Color(red: 0.00, green: 0.59, blue: 0.53)
        case "green": return Color(red: 0.30, green: 0.69, blue: 0.31)
        case "light-green", "light_green": return Color(red: 0.55, green: 0.76, blue: 0.29)
        case "lime": return Color(red: 0.80, green: 0.86, blue: 0.22)
        case "yellow": return Color(red: 1.00, green: 0.92, blue: 0.23)
        case "amber": return .haActiveAmber
        case "orange": return Color(red: 1.00, green: 0.60, blue: 0.00)
        case "deep-orange", "deep_orange": return Color(red: 1.00, green: 0.34, blue: 0.13)
        case "brown": return Color(red: 0.47, green: 0.33, blue: 0.28)
        case "grey", "gray", "blue-grey", "blue_grey", "disabled": return .secondary
        case "black": return .black
        case "white": return .white
        default: return nil
        }
    }

    private static func hexColor(_ hexString: String) -> Color? {
        let cleaned = String(hexString.dropFirst())
        switch cleaned.count {
        case 3:
            let expanded = cleaned.map { "\($0)\($0)" }.joined()
            guard let value = UInt64(expanded, radix: 16) else { return nil }
            return Color(
                red: Double((value >> 16) & 0xFF) / 255.0,
                green: Double((value >> 8) & 0xFF) / 255.0,
                blue: Double(value & 0xFF) / 255.0
            )
        case 6:
            guard let value = UInt64(cleaned, radix: 16) else { return nil }
            return Color(
                red: Double((value >> 16) & 0xFF) / 255.0,
                green: Double((value >> 8) & 0xFF) / 255.0,
                blue: Double(value & 0xFF) / 255.0
            )
        case 8:
            guard let value = UInt64(cleaned, radix: 16) else { return nil }
            return Color(
                red: Double((value >> 24) & 0xFF) / 255.0,
                green: Double((value >> 16) & 0xFF) / 255.0,
                blue: Double((value >> 8) & 0xFF) / 255.0,
                opacity: Double(value & 0xFF) / 255.0
            )
        default:
            return nil
        }
    }

    private static func rgbFunctionColor(_ raw: String) -> Color? {
        guard let open = raw.firstIndex(of: "("),
              let close = raw.lastIndex(of: ")"),
              open < close else {
            return nil
        }
        let inner = raw[raw.index(after: open)..<close]
            .replacingOccurrences(of: "/", with: ",")
        let parts = inner
            .split(whereSeparator: { $0 == "," || $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count >= 3,
              let r = Double(parts[0]),
              let g = Double(parts[1]),
              let b = Double(parts[2]) else {
            return nil
        }
        let alpha: Double = if parts.count >= 4 {
            if parts[3].hasSuffix("%"), let pct = Double(parts[3].dropLast()) {
                pct / 100.0
            } else {
                Double(parts[3]) ?? 1.0
            }
        } else {
            1.0
        }
        return Color(
            red: min(max(r / 255.0, 0), 1),
            green: min(max(g / 255.0, 0), 1),
            blue: min(max(b / 255.0, 0), 1),
            opacity: min(max(alpha, 0), 1)
        )
    }

    private static func hslFunctionColor(_ raw: String) -> Color? {
        guard let open = raw.firstIndex(of: "("),
              let close = raw.lastIndex(of: ")"),
              open < close else {
            return nil
        }
        let inner = raw[raw.index(after: open)..<close]
            .replacingOccurrences(of: "/", with: ",")
        let parts = inner
            .split(whereSeparator: { $0 == "," || $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count >= 3,
              let hDeg = Double(parts[0].replacingOccurrences(of: "deg", with: "")),
              let sPct = Double(parts[1].replacingOccurrences(of: "%", with: "")),
              let lPct = Double(parts[2].replacingOccurrences(of: "%", with: "")) else {
            return nil
        }
        let alpha: Double = if parts.count >= 4 {
            if parts[3].hasSuffix("%"), let pct = Double(parts[3].dropLast()) {
                pct / 100.0
            } else {
                Double(parts[3]) ?? 1.0
            }
        } else {
            1.0
        }
        let h = ((hDeg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 360.0
        let s = min(max(sPct / 100.0, 0), 1)
        let l = min(max(lPct / 100.0, 0), 1)
        let c = (1.0 - abs(2.0 * l - 1.0)) * s
        let x = c * (1.0 - abs((h * 6.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = l - c / 2.0
        let (r1, g1, b1): (Double, Double, Double) = switch h * 6.0 {
        case 0..<1: (c, x, 0)
        case 1..<2: (x, c, 0)
        case 2..<3: (0, c, x)
        case 3..<4: (0, x, c)
        case 4..<5: (x, 0, c)
        default: (c, 0, x)
        }
        return Color(
            red: min(max(r1 + m, 0), 1),
            green: min(max(g1 + m, 0), 1),
            blue: min(max(b1 + m, 0), 1),
            opacity: min(max(alpha, 0), 1)
        )
    }

    /// Estimates WCAG relative luminance (`0.0` black ... `1.0` white) for a CSS `#hex` or `rgb()/rgba()` color string.
    public static func relativeLuminance(of raw: String?) -> Double? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return nil
        }
        if raw == "white" { return 1.0 }
        if raw == "black" { return 0.0 }

        var rgb: (Double, Double, Double)?
        if raw.hasPrefix("#") {
            let cleaned = String(raw.dropFirst())
            if cleaned.count == 3 {
                let expanded = cleaned.map { "\($0)\($0)" }.joined()
                if let val = UInt64(expanded, radix: 16) {
                    rgb = (Double((val >> 16) & 0xFF) / 255.0, Double((val >> 8) & 0xFF) / 255.0, Double(val & 0xFF) / 255.0)
                }
            } else if cleaned.count == 6 || cleaned.count == 8 {
                let six = String(cleaned.prefix(6))
                if let val = UInt64(six, radix: 16) {
                    rgb = (Double((val >> 16) & 0xFF) / 255.0, Double((val >> 8) & 0xFF) / 255.0, Double(val & 0xFF) / 255.0)
                }
            }
        } else if raw.hasPrefix("rgb"),
                  let open = raw.firstIndex(of: "("),
                  let close = raw.lastIndex(of: ")"),
                  open < close {
            let inner = raw[raw.index(after: open)..<close].replacingOccurrences(of: "/", with: ",")
            let parts = inner
                .split(whereSeparator: { $0 == "," || $0.isWhitespace })
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if parts.count >= 3, let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]) {
                if parts.count >= 4, let alpha = Double(parts[3]), alpha < 0.25 {
                    return 0.08
                }
                rgb = (min(max(r / 255.0, 0), 1), min(max(g / 255.0, 0), 1), min(max(b / 255.0, 0), 1))
            }
        }

        guard let (r, g, b) = rgb else { return nil }
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Extracts CSS `linear-gradient(...)` or `radial-gradient(...)` color stops from Home Assistant theme `lovelace-background`.
    public static func extractCSSGradientColors(from raw: String?) -> [Color]? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.lowercased().contains("gradient(") else {
            return nil
        }
        guard let regex = try? NSRegularExpression(
            pattern: #"#[0-9a-fA-F]{3,8}\b|rgba?\([^)]+\)|hsla?\([^)]+\)"#,
            options: .caseInsensitive
        ) else {
            return nil
        }
        let ns = raw as NSString
        let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        let colors = matches.compactMap { match -> Color? in
            let token = ns.substring(with: match.range)
            return resolveLovelaceColor(token)
        }
        return colors.count >= 2 ? colors : nil
    }
}
