import SwiftUI

/// Calibrated Home Assistant typography tokens for tvOS (`1920×1080` logical canvas).
/// Avoids tvOS's oversized semantic text styles (where `.largeTitle` is 76pt and `.headline` is 38pt)
/// so cards, sections, and dialogs match Home Assistant's real proportions while remaining crisp from 10 feet.
public enum HATypography {
    public static let pageTitle = Font.system(size: 28, weight: .bold)
    public static let dialogTitle = Font.system(size: 21, weight: .semibold)
    public static let sectionTitle = Font.system(size: 19, weight: .semibold)
    public static let sectionSubtitle = Font.system(size: 15, weight: .medium)
    public static let cardTitle = Font.system(size: 17, weight: .semibold)
    public static let tilePrimary = Font.system(size: 16, weight: .medium)
    public static let tileSecondary = Font.system(size: 13, weight: .regular)
    public static let body = Font.system(size: 16, weight: .regular)
    public static let bodyMedium = Font.system(size: 16, weight: .medium)
    public static let callout = Font.system(size: 15, weight: .medium)
    public static let caption = Font.system(size: 13, weight: .medium)
    public static let captionBold = Font.system(size: 12, weight: .semibold)
    public static let overline = Font.system(size: 11, weight: .bold)
    public static let entityValue = Font.system(size: 28, weight: .bold, design: .rounded)
    public static let bigState = Font.system(size: 36, weight: .semibold, design: .rounded)
    public static let dialValue = Font.system(size: 42, weight: .bold, design: .rounded)
}

/// Home Assistant spacing, radii, and card dimensions matching `home-assistant/frontend` on a 1080p viewport.
public enum HATVMetrics {
    public static let screenHorizontalPadding: CGFloat = 44
    public static let screenVerticalPadding: CGFloat = 28
    public static let sectionSpacing: CGFloat = 24
    public static let gridSpacing: CGFloat = 12
    public static let cardCornerRadius: CGFloat = 14
    public static let compactCornerRadius: CGFloat = 10
    public static let cardPadding: CGFloat = 16
    public static let haTileRowHeight: CGFloat = 62
    public static let haTileIconCircleSize: CGFloat = 40
    public static let haTileIconGlyphSize: CGFloat = 20
    public static let standardTileMinHeight: CGFloat = 128
    public static let largeCardMinHeight: CGFloat = 220
}

/// Calm living-room ambient backdrop inspired by Home Assistant's dark theme (`#111111` / `#141923`).
public struct HATVAmbientBackground: View {
    public init() {}

    public var body: some View {
        ZStack {
            Color(red: 0.065, green: 0.072, blue: 0.090)

            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.12),
                    Color(red: 0.05, green: 0.06, blue: 0.08),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [Color.haPrimary.opacity(0.10), .clear],
                center: .topTrailing,
                startRadius: 60,
                endRadius: 820
            )
        }
        .ignoresSafeArea()
    }
}

/// Authentic Home Assistant `ha-card` container (`#1C1C1E` dark surface with crisp `1pt` divider border).
public struct HACardSurface<Content: View>: View {
    private let tint: Color?
    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let content: Content

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat = HATVMetrics.cardCornerRadius,
        padding: CGFloat = HATVMetrics.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.tint = tint
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(Color(red: 0.11, green: 0.115, blue: 0.13))
                    if let tint {
                        shape.fill(tint.opacity(0.08))
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    tint?.opacity(0.28) ?? Color.white.opacity(0.09),
                    lineWidth: 1
                )
            }
    }
}

/// Backwards-compatible Liquid Glass / HA card panel used across onboarding, dialogs, and overlays.
public struct HATVGlassPanel<Content: View>: View {
    private let tint: Color?
    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let content: Content

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat = HATVMetrics.cardCornerRadius,
        padding: CGFloat = HATVMetrics.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.tint = tint
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        HACardSurface(tint: tint, cornerRadius: cornerRadius, padding: padding) {
            content
        }
    }
}

/// Focus-aware Home Assistant button style that highlights the card border in `--tile-color`
/// and applies a gentle 1.02× lift without inverting text colors or adding tvOS `.card` chrome bloat.
public struct HAFocusableSurfaceButtonStyle: ButtonStyle {
    private let accent: Color
    private let cornerRadius: CGFloat
    private let fillOpacity: Double

    public init(
        accent: Color = .haPrimary,
        cornerRadius: CGFloat = HATVMetrics.cardCornerRadius,
        fillOpacity: Double = 1.0
    ) {
        self.accent = accent
        self.cornerRadius = cornerRadius
        self.fillOpacity = fillOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        FocusableSurfaceBody(
            configuration: configuration,
            accent: accent,
            cornerRadius: cornerRadius,
            fillOpacity: fillOpacity
        )
    }

    private struct FocusableSurfaceBody: View {
        @Environment(\.isFocused) private var isFocused
        let configuration: Configuration
        let accent: Color
        let cornerRadius: CGFloat
        let fillOpacity: Double

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            configuration.label
                .background {
                    shape.fill(
                        Color(red: 0.11, green: 0.115, blue: 0.13)
                            .opacity(fillOpacity)
                    )
                    if isFocused {
                        shape.fill(accent.opacity(0.14))
                    }
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        isFocused ? accent : Color.white.opacity(0.10),
                        lineWidth: isFocused ? 2.5 : 1
                    )
                }
                .shadow(
                    color: isFocused ? accent.opacity(0.32) : .black.opacity(0.22),
                    radius: isFocused ? 14 : 4,
                    y: isFocused ? 6 : 2
                )
                .scaleEffect(configuration.isPressed ? 0.98 : (isFocused ? 1.02 : 1.0))
                .animation(.easeOut(duration: 0.16), value: isFocused)
                .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
        }
    }
}

/// Compact pill/button style for inline card features, chips, toolbar pills, and More-Info mode buttons.
public struct HAPillButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let tint: Color
    private let cornerRadius: CGFloat

    public init(
        isSelected: Bool = false,
        tint: Color = .haPrimary,
        cornerRadius: CGFloat = 10
    ) {
        self.isSelected = isSelected
        self.tint = tint
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        PillBody(
            configuration: configuration,
            isSelected: isSelected,
            tint: tint,
            cornerRadius: cornerRadius
        )
    }

    private struct PillBody: View {
        @Environment(\.isFocused) private var isFocused
        let configuration: Configuration
        let isSelected: Bool
        let tint: Color
        let cornerRadius: CGFloat

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            configuration.label
                .font(HATypography.captionBold)
                .foregroundStyle(isSelected ? tint : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background {
                    shape.fill(
                        isSelected
                            ? tint.opacity(0.24)
                            : (isFocused ? Color.white.opacity(0.16) : Color.white.opacity(0.07))
                    )
                }
                .overlay {
                    shape.strokeBorder(
                        isFocused ? (isSelected ? tint : Color.white.opacity(0.85)) : (isSelected ? tint.opacity(0.55) : Color.white.opacity(0.08)),
                        lineWidth: isFocused ? 2 : 1
                    )
                }
                .scaleEffect(configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}

/// Home Assistant section header matching `hui-heading-card`.
public struct HATVSectionHeader: View {
    private let title: String
    private let subtitle: String?
    private let symbolName: String?
    private let isSubtitleStyle: Bool

    public init(
        title: String,
        subtitle: String? = nil,
        symbolName: String? = nil,
        isSubtitleStyle: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.isSubtitleStyle = isSubtitleStyle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 10) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: isSubtitleStyle ? 15 : 18, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text(title)
                    .font(isSubtitleStyle ? HATypography.sectionSubtitle : HATypography.sectionTitle)
                    .foregroundStyle(isSubtitleStyle ? .secondary : .primary)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 2)
    }
}

/// Compact Home Assistant badge / status pill (`hui-entity-badge` style).
public struct HATVStatusPill: View {
    private let title: String
    private let symbolName: String
    private let tint: Color

    public init(title: String, symbolName: String, tint: Color = .haAccent) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(red: 0.11, green: 0.115, blue: 0.13), in: Capsule())
        .overlay {
            Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
        }
    }
}

/// Reusable empty/placeholder state with calibrated Home Assistant typography.
public struct HATVEmptyStateView: View {
    private let symbolName: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        symbolName: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbolName = symbolName
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbolName)
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.haAccent)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 6) {
                Text(title)
                    .font(HATypography.dialogTitle)
                Text(message)
                    .font(HATypography.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 540)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding(32)
    }
}
