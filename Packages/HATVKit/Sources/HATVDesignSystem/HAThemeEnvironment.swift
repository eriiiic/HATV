import HATVModels
import SwiftUI

/// Active theme configuration propagated through SwiftUI `EnvironmentValues`.
/// Supports **real Home Assistant server themes** (`frontend/get_themes`) alongside Apple TV presets,
/// including CSS gradient backgrounds and automatic dark-mode contrast protection for light-only HA themes.
public struct HAThemeConfiguration: Equatable, Sendable {
    public let backgroundPreset: HATVBackgroundPreset
    public let colorPreset: HATVColorThemePreset
    public let serverTheme: HAServerTheme?
    public let textScale: HATVTextScalePreset
    public let cardGlassOpacityOverride: Double?
    public let wallpaperDimming: Double
    /// Resolved card style (Settings › Appearance › Card Style). Light cards get dark text.
    public let lightCards: Bool
    /// The visible wallpaper is bright: text drawn straight on it gets a dark backdrop.
    public let brightWallpaper: Bool

    public init(
        backgroundPreset: HATVBackgroundPreset = .haDefault,
        colorPreset: HATVColorThemePreset = .haClassic,
        serverTheme: HAServerTheme? = nil,
        textScale: HATVTextScalePreset = .standard,
        cardGlassOpacityOverride: Double? = nil,
        wallpaperDimming: Double = 0.14,
        lightCards: Bool = false,
        brightWallpaper: Bool = false
    ) {
        self.backgroundPreset = backgroundPreset
        self.colorPreset = colorPreset
        self.serverTheme = serverTheme
        self.textScale = textScale
        self.cardGlassOpacityOverride = cardGlassOpacityOverride
        self.wallpaperDimming = wallpaperDimming
        self.lightCards = lightCards
        self.brightWallpaper = brightWallpaper
    }

    /// Color scheme for content drawn on a card, so `.primary` / `.secondary` text stays readable.
    public var cardColorScheme: ColorScheme { lightCards ? .light : .dark }

    /// Base color of card hairline borders: white on dark cards, black on light cards.
    public var cardBorderBaseColor: Color { lightCards ? .black : .white }

    public var primaryBackgroundColor: Color? {
        guard backgroundPreset == .haDefault else { return nil }
        guard let rawBG = serverTheme?.primaryBackgroundColor,
              let parsed = HAEntityColor.resolveLovelaceColor(rawBG) else {
            return nil
        }
        if let lum = HAEntityColor.relativeLuminance(of: rawBG), lum > 0.55 {
            return Color(red: 0.08, green: 0.085, blue: 0.095)
        }
        return parsed
    }

    public var lovelaceGradientColors: [Color]? {
        guard backgroundPreset == .haDefault else { return nil }
        return HAEntityColor.extractCSSGradientColors(from: serverTheme?.lovelaceBackground)
            ?? HAEntityColor.extractCSSGradientColors(from: serverTheme?.primaryBackgroundColor)
    }

    public var cardSurfaceColor: Color {
        if lightCards {
            if let rawCard = serverTheme?.cardBackgroundColor,
               let lum = HAEntityColor.relativeLuminance(of: rawCard), lum > 0.55,
               let parsed = HAEntityColor.resolveLovelaceColor(rawCard) {
                return parsed
            }
            return Color(red: 0.965, green: 0.965, blue: 0.972)
        }
        if let rawCard = serverTheme?.cardBackgroundColor,
           let parsed = HAEntityColor.resolveLovelaceColor(rawCard) {
            if let lum = HAEntityColor.relativeLuminance(of: rawCard), lum > 0.55 {
                return Color(red: 0.13, green: 0.135, blue: 0.148)
            }
            return parsed
        }

        switch colorPreset {
        case .haClassic, .unknown:
            return Color(red: 0.11, green: 0.11, blue: 0.115)
        case .mushroomSoft:
            return Color(red: 0.135, green: 0.145, blue: 0.175)
        case .liquidGlass:
            return Color(red: 0.12, green: 0.15, blue: 0.20)
        case .emeraldSolar:
            return Color(red: 0.09, green: 0.13, blue: 0.12)
        case .warmCopper:
            return Color(red: 0.14, green: 0.115, blue: 0.10)
        case .midnightViolet:
            return Color(red: 0.12, green: 0.105, blue: 0.165)
        }
    }

    public var cardFillOpacity: Double {
        if let override = cardGlassOpacityOverride {
            return min(max(override, 0.35), 1.0)
        }
        if serverTheme?.cardBackgroundColor?.lowercased().hasPrefix("rgba") == true {
            return 1.0
        }
        switch colorPreset {
        case .liquidGlass: return 0.72
        default: return 0.88
        }
    }

    public var cardBorderOpacity: Double {
        switch colorPreset {
        case .liquidGlass: return 0.20
        case .mushroomSoft: return 0.08
        default: return 0.11
        }
    }

    public var primaryAccent: Color {
        if let rawPrimary = serverTheme?.primaryColor ?? serverTheme?.accentColor,
           let parsed = HAEntityColor.resolveLovelaceColor(rawPrimary) {
            return parsed
        }

        switch colorPreset {
        case .haClassic, .unknown:
            return .haPrimary
        case .mushroomSoft:
            return Color(red: 0.36, green: 0.64, blue: 0.98)
        case .liquidGlass:
            return .haAccent
        case .emeraldSolar:
            return Color(red: 0.06, green: 0.73, blue: 0.51)
        case .warmCopper:
            return Color(red: 0.96, green: 0.62, blue: 0.04)
        case .midnightViolet:
            return Color(red: 0.55, green: 0.36, blue: 0.96)
        }
    }

    public var cardCornerRadius: CGFloat {
        if let radius = serverTheme?.cardBorderRadius, radius >= 0, radius <= 36 {
            return CGFloat(radius)
        }
        switch colorPreset {
        case .mushroomSoft: return 18
        case .liquidGlass: return 18
        default: return 14
        }
    }
}

private struct HAThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue = HAThemeConfiguration()
}

public extension EnvironmentValues {
    var haTheme: HAThemeConfiguration {
        get { self[HAThemeEnvironmentKey.self] }
        set { self[HAThemeEnvironmentKey.self] = newValue }
    }
}
