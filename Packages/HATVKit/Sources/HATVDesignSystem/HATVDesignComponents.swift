import HATVModels
import os
import SwiftUI

/// Calibrated Home Assistant typography tokens for tvOS (`1920×1080` logical canvas) with dynamic user Text Size scaling (`HATVTextScalePreset`).
/// Balances 10-foot living-room legibility with multi-column Home Assistant Lovelace & Mushroom card density.
public enum HATypography {
    private static let scaleLock = OSAllocatedUnfairLock(initialState: CGFloat(1.0))

    public static func setScalePreset(_ preset: HATVTextScalePreset) {
        scaleLock.withLock { $0 = CGFloat(preset.multiplier) }
    }

    public static var currentScale: CGFloat {
        scaleLock.withLock { $0 }
    }

    private static func scaled(_ base: CGFloat, weight: Font.Weight, design: Font.Design = .default) -> Font {
        Font.system(size: (base * currentScale).rounded(.toNearestOrAwayFromZero), weight: weight, design: design)
    }

    public static var pageTitle: Font { scaled(32, weight: .bold) }
    public static var dialogTitle: Font { scaled(24, weight: .semibold) }
    public static var sectionTitle: Font { scaled(22, weight: .semibold) }
    public static var sectionSubtitle: Font { scaled(17, weight: .medium) }
    public static var cardTitle: Font { scaled(20, weight: .semibold) }
    public static var tilePrimary: Font { scaled(18, weight: .medium) }
    public static var tileSecondary: Font { scaled(15, weight: .regular) }
    public static var body: Font { scaled(18, weight: .regular) }
    public static var bodyMedium: Font { scaled(18, weight: .medium) }
    public static var callout: Font { scaled(16.5, weight: .medium) }
    public static var caption: Font { scaled(15, weight: .medium) }
    public static var captionBold: Font { scaled(14, weight: .semibold) }
    public static var overline: Font { scaled(13, weight: .bold) }
    public static var entityValue: Font { scaled(30, weight: .bold, design: .rounded) }
    public static var bigState: Font { scaled(38, weight: .semibold, design: .rounded) }
    public static var dialValue: Font { scaled(44, weight: .bold, design: .rounded) }
    /// Dedicated 10-foot Apple TV chrome control typography (not used inside Lovelace dashboard cards).
    public static var controlPrimary: Font { scaled(22, weight: .semibold) }
    public static var controlSecondary: Font { scaled(19, weight: .semibold) }
    public static var toolbarBadge: Font { scaled(16, weight: .semibold) }
}

/// Home Assistant spacing, radii, and card dimensions calibrated to Apple tvOS 60pt safe-zone guidelines.
public enum HATVMetrics {
    public static let screenHorizontalPadding: CGFloat = 60
    public static let screenVerticalPadding: CGFloat = 36
    public static let sectionSpacing: CGFloat = 26
    public static let gridSpacing: CGFloat = 14
    public static let cardCornerRadius: CGFloat = 14
    public static let compactCornerRadius: CGFloat = 10
    public static let cardPadding: CGFloat = 16
    public static let haTileRowHeight: CGFloat = 66
    public static let haTileIconCircleSize: CGFloat = 42
    public static let haTileIconGlyphSize: CGFloat = 21
    public static let standardTileMinHeight: CGFloat = 132
    public static let largeCardMinHeight: CGFloat = 220
}

private struct HASectionSpanLayoutKey: LayoutValueKey {
    static let defaultValue: Int = 1
}

public extension View {
    func haSectionColumnSpan(_ span: Int) -> some View {
        layoutValue(key: HASectionSpanLayoutKey.self, value: max(1, span))
    }
}

/// Proportional multi-column row layout matching Home Assistant's `hui-sections-view` (`grid-column: span N`)
/// without `.layoutPriority` starvation or `GeometryReader` vertical collapse inside a `ScrollView`.
public struct HASectionRowLayout: Layout {
    public let totalColumns: Int
    public let spacing: CGFloat

    public init(totalColumns: Int, spacing: CGFloat = 20) {
        self.totalColumns = max(1, totalColumns)
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let availableWidth = proposal.width ?? 1800
        let widths = columnWidths(availableWidth: availableWidth, subviews: subviews)
        var maxHeight: CGFloat = 0
        for (idx, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(ProposedViewSize(width: widths[idx], height: nil))
            maxHeight = max(maxHeight, size.height)
        }
        return CGSize(width: availableWidth, height: maxHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let widths = columnWidths(availableWidth: bounds.width, subviews: subviews)
        var x = bounds.minX
        for (idx, subview) in subviews.enumerated() {
            let w = widths[idx]
            let size = subview.sizeThatFits(ProposedViewSize(width: w, height: nil))
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: w, height: size.height)
            )
            x += w + spacing
        }
    }

    private func columnWidths(availableWidth: CGFloat, subviews: Subviews) -> [CGFloat] {
        let spans = subviews.map { max(1, $0[HASectionSpanLayoutKey.self]) }
        let spanSum = spans.reduce(0, +)
        let effectiveCols = max(spanSum, min(totalColumns, max(1, subviews.count)))
        let totalGaps = spacing * CGFloat(max(0, effectiveCols - 1))
        let unitWidth = max(120, (availableWidth - totalGaps) / CGFloat(effectiveCols))
        return spans.map { span in
            unitWidth * CGFloat(span) + spacing * CGFloat(max(0, span - 1))
        }
    }
}

/// Multi-row wrapping flex layout matching Home Assistant's `hui-view-badges` (`flex-wrap: wrap; justify-content: center; gap: 8px`)
/// and `mushroom-chips-card` alignment (`start` / `center` / `end`).
public struct HAFlowLayout: Layout {
    public let alignment: HorizontalAlignment
    public let horizontalSpacing: CGFloat
    public let verticalSpacing: CGFloat

    public init(
        alignment: HorizontalAlignment = .center,
        horizontalSpacing: CGFloat = 8,
        verticalSpacing: CGFloat = 8
    ) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = computeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        guard !rows.isEmpty else { return .zero }
        let totalHeight = rows.reduce(CGFloat.zero) { $0 + $1.height }
            + CGFloat(max(0, rows.count - 1)) * verticalSpacing
        let maxRowWidth = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? maxRowWidth, height: totalHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)
        var currentY = bounds.minY
        for row in rows {
            let startX: CGFloat = switch alignment {
            case .leading:
                bounds.minX
            case .trailing:
                bounds.maxX - row.width
            default:
                bounds.minX + max(0, (bounds.width - row.width) / 2.0)
            }
            var currentX = startX
            for item in row.items {
                let yOffset = currentY + (row.height - item.size.height) / 2.0
                item.subview.place(
                    at: CGPoint(x: currentX, y: yOffset),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                currentX += item.size.width + horizontalSpacing
            }
            currentY += row.height + verticalSpacing
        }
    }

    private struct RowItem {
        let subview: LayoutSubview
        let size: CGSize
    }

    private struct Row {
        var items: [RowItem] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let nextWidth = current.items.isEmpty ? size.width : (current.width + horizontalSpacing + size.width)
            if !current.items.isEmpty && nextWidth > maxWidth {
                rows.append(current)
                current = Row(items: [RowItem(subview: subview, size: size)], width: size.width, height: size.height)
            } else {
                current.items.append(RowItem(subview: subview, size: size))
                current.width = nextWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }
}

/// Theme-reactive Home Assistant background supporting:
/// - Home Assistant's `#111111` / server-theme `primary-background-color` + CSS gradient + authenticated wallpaper view (`haDefault`)
/// - OLED Pure Black, Liquid Cyan, Warm Chalet Amber, Northern Aurora, Alpine Dusk, and Graphite presets.
public struct HATVAmbientBackground<Wallpaper: View>: View {
    @Environment(\.haTheme) private var theme
    private let hasWallpaper: Bool
    private let wallpaperOpacity: Double
    private let wallpaper: Wallpaper

    public init(
        hasWallpaper: Bool = false,
        wallpaperOpacity: Double = 1.0,
        @ViewBuilder wallpaper: () -> Wallpaper
    ) {
        self.hasWallpaper = hasWallpaper
        self.wallpaperOpacity = wallpaperOpacity
        self.wallpaper = wallpaper()
    }

    public var body: some View {
        ZStack {
            presetBackdrop
                .ignoresSafeArea()

            if theme.backgroundPreset == .haDefault, hasWallpaper {
                GeometryReader { proxy in
                    wallpaper
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .opacity(wallpaperOpacity)
                }
                .ignoresSafeArea()
                .overlay {
                    Color.black.opacity(theme.wallpaperDimming)
                        .ignoresSafeArea()
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var presetBackdrop: some View {
        switch theme.backgroundPreset {
        case .haDefault, .unknown:
            if let gradientColors = theme.lovelaceGradientColors {
                LinearGradient(
                    colors: gradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                theme.primaryBackgroundColor ?? Color(red: 17.0 / 255.0, green: 17.0 / 255.0, blue: 17.0 / 255.0)
            }

        case .oledBlack:
            Color.black

        case .midnightCyan:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.18, blue: 0.30),
                        Color(red: 0.04, green: 0.09, blue: 0.18),
                        Color(red: 0.02, green: 0.05, blue: 0.10),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 0.08, green: 0.56, blue: 0.82).opacity(0.38), .clear],
                    center: .topTrailing,
                    startRadius: 40,
                    endRadius: 960
                )
            }

        case .mountainHearth:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.28, green: 0.14, blue: 0.08),
                        Color(red: 0.15, green: 0.08, blue: 0.06),
                        Color(red: 0.06, green: 0.04, blue: 0.04),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.haClimateHeat.opacity(0.36), .clear],
                    center: .topLeading,
                    startRadius: 40,
                    endRadius: 920
                )
            }

        case .northernAurora:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.28, blue: 0.26),
                        Color(red: 0.07, green: 0.12, blue: 0.28),
                        Color(red: 0.04, green: 0.05, blue: 0.12),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.haSuccess.opacity(0.32), Color.haMediaPurple.opacity(0.24), .clear],
                    center: .top,
                    startRadius: 40,
                    endRadius: 980
                )
            }

        case .alpineTwilight:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.18, green: 0.13, blue: 0.36),
                        Color(red: 0.10, green: 0.10, blue: 0.24),
                        Color(red: 0.04, green: 0.05, blue: 0.10),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.haMediaPurple.opacity(0.36), .clear],
                    center: .topTrailing,
                    startRadius: 40,
                    endRadius: 920
                )
            }

        case .sunsetHorizon:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.34, green: 0.12, blue: 0.22),
                        Color(red: 0.20, green: 0.08, blue: 0.18),
                        Color(red: 0.05, green: 0.04, blue: 0.09),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 0.96, green: 0.45, blue: 0.24).opacity(0.36), .clear],
                    center: .topTrailing,
                    startRadius: 40,
                    endRadius: 960
                )
            }

        case .forestMist:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.22, blue: 0.16),
                        Color(red: 0.04, green: 0.12, blue: 0.11),
                        Color(red: 0.02, green: 0.05, blue: 0.06),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 0.24, green: 0.72, blue: 0.48).opacity(0.30), .clear],
                    center: .topLeading,
                    startRadius: 40,
                    endRadius: 920
                )
            }

        case .frostedGraphite:
            LinearGradient(
                colors: [
                    Color(red: 0.22, green: 0.24, blue: 0.28),
                    Color(red: 0.12, green: 0.13, blue: 0.16),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

public extension HATVAmbientBackground where Wallpaper == EmptyView {
    init() {
        self.init(hasWallpaper: false, wallpaper: { EmptyView() })
    }
}

/// Authentic Home Assistant `ha-card` container (`#1C1C1C` or active theme surface with crisp `1pt` divider border).
/// Intentionally avoids clipping outer child focus halos so nested tvOS focusable buttons glow cleanly.
public struct HACardSurface<Content: View>: View {
    @Environment(\.haTheme) private var theme
    private let tint: Color?
    private let cornerRadius: CGFloat?
    private let padding: CGFloat
    private let content: Content

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat? = nil,
        padding: CGFloat = HATVMetrics.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.tint = tint
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let resolvedRadius = cornerRadius ?? theme.cardCornerRadius
        let shape = RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
        let usesGlassBlur = theme.cardFillOpacity < 0.88
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    if usesGlassBlur {
                        shape.fill(.ultraThinMaterial)
                    }
                    shape.fill(theme.cardSurfaceColor.opacity(theme.cardFillOpacity))
                    if let tint {
                        shape.fill(
                            LinearGradient(
                                colors: [tint.opacity(0.14), tint.opacity(0.04)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            tint?.opacity(0.45) ?? theme.cardBorderBaseColor.opacity(max(theme.cardBorderOpacity, 0.20)),
                            tint?.opacity(0.16) ?? theme.cardBorderBaseColor.opacity(theme.cardBorderOpacity * 0.45),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: .black.opacity(0.24), radius: 12, y: 6)
            .environment(\.colorScheme, theme.cardColorScheme)
    }
}

/// Backwards-compatible Liquid Glass / HA card panel used across onboarding, dialogs, and overlays.
public struct HATVGlassPanel<Content: View>: View {
    private let tint: Color?
    private let cornerRadius: CGFloat?
    private let padding: CGFloat
    private let content: Content

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat? = nil,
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

/// Focus-aware tvOS 26 Liquid Glass button style that lifts smoothly with spring physics,
/// illuminates a specular focus rim in the entity's accent color, and casts a soft ambient glow.
public struct HAFocusableSurfaceButtonStyle: ButtonStyle {
    private let accent: Color?
    private let cornerRadius: CGFloat?
    private let fillOpacity: Double?

    public init(
        accent: Color? = nil,
        cornerRadius: CGFloat? = nil,
        fillOpacity: Double? = nil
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
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let accent: Color?
        let cornerRadius: CGFloat?
        let fillOpacity: Double?

        var body: some View {
            let resolvedAccent = accent ?? theme.primaryAccent
            let resolvedRadius = cornerRadius ?? theme.cardCornerRadius
            let resolvedFillOpacity = fillOpacity ?? theme.cardFillOpacity
            let usesGlassBlur = resolvedFillOpacity < 0.88 && resolvedFillOpacity > 0.05
            let shape = RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : (isFocused ? 1.03 : 1.0))

            configuration.label
                .background {
                    ZStack {
                        if usesGlassBlur {
                            shape.fill(.ultraThinMaterial)
                        }
                        shape.fill(theme.cardSurfaceColor.opacity(resolvedFillOpacity))
                        if isFocused {
                            shape.fill(
                                LinearGradient(
                                    colors: [resolvedAccent.opacity(0.22), resolvedAccent.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                }
                .clipShape(shape)
                .contentShape(shape)
                .overlay {
                    shape.strokeBorder(
                        isFocused
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [resolvedAccent, resolvedAccent.opacity(0.70)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [
                                        theme.cardBorderBaseColor.opacity(max(theme.cardBorderOpacity, 0.18)),
                                        theme.cardBorderBaseColor.opacity(theme.cardBorderOpacity * 0.45),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            ),
                        lineWidth: isFocused ? 2.5 : 1
                    )
                }
                .shadow(
                    color: isFocused ? resolvedAccent.opacity(0.36) : .black.opacity(0.24),
                    radius: isFocused ? 20 : 6,
                    y: isFocused ? 10 : 3
                )
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.78), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
                .environment(\.colorScheme, theme.cardColorScheme)
        }
    }
}

/// Compact Liquid Glass pill button style for inline card features, chips, toolbar pills, and settings controls.
public struct HAPillButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let tint: Color?
    private let cornerRadius: CGFloat

    public init(
        isSelected: Bool = false,
        tint: Color? = nil,
        cornerRadius: CGFloat = 12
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
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        @Environment(\.colorScheme) private var colorScheme
        let configuration: Configuration
        let isSelected: Bool
        let tint: Color?
        let cornerRadius: CGFloat

        var body: some View {
            let resolvedTint = tint ?? theme.primaryAccent
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.95 : (isFocused ? 1.05 : 1.0))

            configuration.label
                .font(HATypography.captionBold)
                // A pill never splits a word over two lines; it shrinks a little first.
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isFocused ? Color.white : (isSelected ? resolvedTint : Color.primary))
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial.opacity(0.65))
                        // On Light cards a white focus fill would hide the white label, so focus uses the tint.
                        shape.fill(
                            isFocused
                                ? (isSelected || colorScheme == .light ? resolvedTint.opacity(0.82) : Color.white.opacity(0.22))
                                : (isSelected ? resolvedTint.opacity(0.22) : Color.primary.opacity(0.08))
                        )
                    }
                }
                .overlay {
                    shape.strokeBorder(
                        isFocused
                            ? Color.white.opacity(0.92)
                            : (isSelected ? resolvedTint.opacity(0.55) : Color.primary.opacity(0.14)),
                        lineWidth: isFocused ? 2 : 1
                    )
                }
                .shadow(
                    color: isFocused ? (isSelected ? resolvedTint.opacity(0.40) : Color.black.opacity(0.35)) : .clear,
                    radius: isFocused ? 12 : 0,
                    y: isFocused ? 5 : 0
                )
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Primary 10-foot Apple TV Liquid Glass CTA button (68pt min height, prominent tinted capsule).
/// Intended for hero actions, MoreInfo primary buttons, Security CTAs, and modal confirmations (not Lovelace cards).
public struct HATVPrimaryGlassButtonStyle: ButtonStyle {
    private let tint: Color?
    private let minHeight: CGFloat

    public init(tint: Color? = nil, minHeight: CGFloat = 68) {
        self.tint = tint
        self.minHeight = minHeight
    }

    public func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, tint: tint, minHeight: minHeight)
    }

    private struct BodyView: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let tint: Color?
        let minHeight: CGFloat

        var body: some View {
            let resolvedTint = tint ?? theme.primaryAccent
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0))

            configuration.label
                .font(HATypography.controlPrimary)
                .foregroundStyle(Color.white)
                .padding(.horizontal, 28)
                .frame(minHeight: minHeight)
                .contentShape(Capsule())
                .glassEffect(.regular.tint(resolvedTint).interactive(), in: Capsule())
                .overlay {
                    if isFocused {
                        Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
                    }
                }
                .shadow(color: isFocused ? resolvedTint.opacity(0.45) : .clear, radius: 16, y: 6)
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
        }
    }
}

/// Standard 10-foot Apple TV Liquid Glass toolbar, menu, and segmented control button (60pt min height).
public struct HATVGlassControlButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let tint: Color?
    private let minHeight: CGFloat

    public init(isSelected: Bool = false, tint: Color? = nil, minHeight: CGFloat = 60) {
        self.isSelected = isSelected
        self.tint = tint
        self.minHeight = minHeight
    }

    public func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, isSelected: isSelected, tint: tint, minHeight: minHeight)
    }

    private struct BodyView: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let isSelected: Bool
        let tint: Color?
        let minHeight: CGFloat

        var body: some View {
            let resolvedTint = tint ?? theme.primaryAccent
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0))

            configuration.label
                .font(HATypography.controlSecondary)
                .foregroundStyle(isFocused ? Color.white : (isSelected ? Color.white : Color.primary))
                .padding(.horizontal, 22)
                .frame(minHeight: minHeight)
                .contentShape(Capsule())
                // Focus always gets the tinted glass: white text on clear glass vanished over bright wallpapers.
                .glassEffect(
                    isSelected || isFocused
                        ? .regular.tint(resolvedTint).interactive()
                        : .regular.interactive(),
                    in: Capsule()
                )
                .overlay {
                    if isFocused {
                        Capsule().strokeBorder(Color.white.opacity(0.88), lineWidth: 2)
                    }
                }
                .shadow(color: isFocused ? (isSelected ? resolvedTint.opacity(0.42) : Color.black.opacity(0.32)) : .clear, radius: 14, y: 5)
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Circular 10-foot Apple TV Liquid Glass icon button (64×64pt default) for Close, Mute, Options, Transport, and +/- Steppers.
public struct HATVGlassIconButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let tint: Color?
    private let size: CGFloat

    public init(isSelected: Bool = false, tint: Color? = nil, size: CGFloat = 64) {
        self.isSelected = isSelected
        self.tint = tint
        self.size = size
    }

    public func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, isSelected: isSelected, tint: tint, size: size)
    }

    private struct BodyView: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let isSelected: Bool
        let tint: Color?
        let size: CGFloat

        var body: some View {
            let resolvedTint = tint ?? theme.primaryAccent
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.94 : (isFocused ? 1.08 : 1.0))

            configuration.label
                .font(.system(size: (size * 0.38).rounded(), weight: .semibold))
                .foregroundStyle(isFocused ? Color.white : (isSelected ? Color.white : Color.primary))
                .frame(width: size, height: size)
                .contentShape(Circle())
                .glassEffect(
                    isSelected || isFocused
                        ? .regular.tint(resolvedTint).interactive()
                        : .regular.interactive(),
                    in: Circle()
                )
                .overlay {
                    if isFocused {
                        Circle().strokeBorder(Color.white.opacity(0.90), lineWidth: 2)
                    }
                }
                .shadow(color: isFocused ? (isSelected ? resolvedTint.opacity(0.45) : Color.black.opacity(0.35)) : .clear, radius: 14, y: 5)
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Floating native tvOS 26 Liquid Glass container for HUDs, camera overlays, and modal headers.
public struct HATVGlassBar<Content: View>: View {
    private let cornerRadius: CGFloat
    private let tint: Color?
    private let paddingHorizontal: CGFloat
    private let paddingVertical: CGFloat
    private let content: Content

    public init(
        cornerRadius: CGFloat = 28,
        tint: Color? = nil,
        paddingHorizontal: CGFloat = 20,
        paddingVertical: CGFloat = 12,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.paddingHorizontal = paddingHorizontal
        self.paddingVertical = paddingVertical
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(.horizontal, paddingHorizontal)
            .padding(.vertical, paddingVertical)
            .glassEffect(tint.map { .regular.tint($0) } ?? .regular, in: shape)
    }
}

/// Non-glass panel surface for regions that *host* Liquid Glass controls (alert banners, PiP cards,
/// status headers) or that sit on the scrolling content layer.
///
/// Glass cannot sample other glass, so a container around glass buttons must not itself be glass
/// (glass-on-glass renders muddy and inconsistent). Content-layer summaries should not be glass either.
/// This uses a system material plus a tint fill, which the glass controls on top can refract cleanly.
public struct HATVPanelSurfaceModifier: ViewModifier {
    private let cornerRadius: CGFloat
    private let tint: Color?

    public init(cornerRadius: CGFloat, tint: Color? = nil) {
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.regularMaterial)
                    // Darken so secondary text stays readable over bright wallpapers.
                    shape.fill(Color.black.opacity(0.45))
                    shape.fill(tint ?? Color.clear)
                }
            }
    }
}

public extension View {
    /// Page subtitles and captions drawn straight on the wallpaper: near-white with a soft shadow,
    /// so they stay readable on bright images where `.secondary` grey fades out.
    func haWallpaperCaption() -> some View {
        modifier(HATVWallpaperCaptionModifier())
    }

    /// Material + tint panel background for views that contain glass controls. See `HATVPanelSurfaceModifier`.
    func haPanelSurface(cornerRadius: CGFloat, tint: Color? = nil) -> some View {
        modifier(HATVPanelSurfaceModifier(cornerRadius: cornerRadius, tint: tint))
    }
}

/// Padded, non-glass counterpart of `HATVGlassBar` for static summaries on the content layer.
public struct HATVPanel<Content: View>: View {
    private let cornerRadius: CGFloat
    private let tint: Color?
    private let paddingHorizontal: CGFloat
    private let paddingVertical: CGFloat
    private let content: Content

    public init(
        cornerRadius: CGFloat = 28,
        tint: Color? = nil,
        paddingHorizontal: CGFloat = 20,
        paddingVertical: CGFloat = 12,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.paddingHorizontal = paddingHorizontal
        self.paddingVertical = paddingVertical
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, paddingHorizontal)
            .padding(.vertical, paddingVertical)
            .haPanelSurface(cornerRadius: cornerRadius, tint: tint)
    }
}

/// Tactile Apple TV master-detail sidebar category button style (used in Settings and split-view menus).
public struct HATVSettingsSidebarButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let accent: Color

    public init(isSelected: Bool, accent: Color = .haPrimary) {
        self.isSelected = isSelected
        self.accent = accent
    }

    public func makeBody(configuration: Configuration) -> some View {
        SidebarRowBody(configuration: configuration, isSelected: isSelected, accent: accent)
    }

    private struct SidebarRowBody: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let configuration: Configuration
        let isSelected: Bool
        let accent: Color

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.98 : (isFocused ? 1.03 : 1.0))

            HStack(spacing: 0) {
                Capsule()
                    .fill(isFocused ? Color.white : (isSelected ? accent : Color.clear))
                    .frame(width: 4, height: isFocused ? 26 : (isSelected ? 22 : 0))
                    .shadow(color: (isFocused || isSelected) ? accent.opacity(0.75) : .clear, radius: 6)
                    .padding(.leading, 12)
                    .padding(.trailing, 10)
                    .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.80), value: isSelected)

                configuration.label
                    .padding(.trailing, 16)
                    .padding(.vertical, 15)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(shape)
            // Only the focused / selected row floats as glass; idle rows stay plain list content,
            // so a long sidebar isn't a stack of separate glass sampling regions.
            .glassEffect(
                (isFocused || isSelected)
                    ? .regular.tint(accent).interactive()
                    : .identity,
                in: shape
            )
            .overlay {
                if isFocused {
                    shape.strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
                }
            }
            .shadow(
                color: isFocused ? accent.opacity(0.32) : .clear,
                radius: isFocused ? 14 : 0,
                y: isFocused ? 5 : 0
            )
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.80), value: isFocused)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Reusable Apple TV Settings group card with an uppercase overline header and frosted glass surface.
public struct HATVSettingsGroup<Content: View>: View {
    private let title: String
    private let subtitle: String?
    private let content: Content

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(HATypography.overline)
                    .foregroundStyle(Color.secondary)
                    .tracking(0.8)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary.opacity(0.85))
                }
            }
            .padding(.horizontal, 6)

            HACardSurface(cornerRadius: 18, padding: 20) {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
            }
        }
    }
}

/// Reusable Apple TV Settings row with optional colored icon badge, title/subtitle, and trailing controls.
public struct HATVSettingsRow<Control: View>: View {
    private let title: String
    private let subtitle: String?
    private let symbolName: String?
    private let tint: Color
    private let control: Control

    public init(
        title: String,
        subtitle: String? = nil,
        symbolName: String? = nil,
        tint: Color = .haPrimary,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.tint = tint
        self.control = control()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 16) {
            if let symbolName {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.18))
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: symbolName)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(tint)
                    }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(HATypography.cardTitle)
                    .foregroundStyle(Color.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                }
            }

            Spacer(minLength: 16)

            control
        }
    }
}

/// Home Assistant section header matching `hui-heading-card`.
public struct HATVSectionHeader: View {
    @Environment(\.haTheme) private var theme
    private let title: String
    private let subtitle: String?
    private let symbolName: String?
    private let isSubtitleStyle: Bool
    private let onWallpaper: Bool

    /// `onWallpaper`: the header sits straight on the wallpaper (not inside a card or sheet), so it
    /// gets a dark backdrop when the wallpaper is bright.
    public init(
        title: String,
        subtitle: String? = nil,
        symbolName: String? = nil,
        isSubtitleStyle: Bool = false,
        onWallpaper: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.isSubtitleStyle = isSubtitleStyle
        self.onWallpaper = onWallpaper
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: isSubtitleStyle ? 16 : 19, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }

                Text(title)
                    .font(isSubtitleStyle ? HATypography.sectionSubtitle : HATypography.sectionTitle)
                    .foregroundStyle(isSubtitleStyle ? Color.secondary : Color.primary)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            .modifier(HATVWallpaperBackdrop(isActive: onWallpaper && theme.brightWallpaper))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        // Headers sit straight on the wallpaper; a soft shadow keeps them readable on bright images.
        .shadow(color: .black.opacity(0.55), radius: 5, x: 0, y: 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Near-white caption with a shadow; on a bright wallpaper it also gets the dark capsule backdrop.
public struct HATVWallpaperCaptionModifier: ViewModifier {
    @Environment(\.haTheme) private var theme

    public init() {}

    public func body(content: Content) -> some View {
        content
            .foregroundStyle(Color.white.opacity(theme.brightWallpaper ? 1 : 0.88))
            .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 1)
            .modifier(HATVWallpaperBackdrop(isActive: theme.brightWallpaper))
    }
}

/// A dark capsule behind text drawn on a bright wallpaper, so white titles stay legible on beige or sky images.
public struct HATVWallpaperBackdrop: ViewModifier {
    let isActive: Bool

    public init(isActive: Bool) {
        self.isActive = isActive
    }

    public func body(content: Content) -> some View {
        if isActive {
            content
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.42), in: Capsule())
        } else {
            content
        }
    }
}

/// Compact Home Assistant badge / status pill (`hui-entity-badge` style).
public struct HATVStatusPill: View {
    @Environment(\.haTheme) private var theme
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
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(theme.cardSurfaceColor.opacity(theme.cardFillOpacity), in: Capsule())
        .overlay {
            Capsule().strokeBorder(theme.cardBorderBaseColor.opacity(theme.cardBorderOpacity), lineWidth: 1)
        }
        .environment(\.colorScheme, theme.cardColorScheme)
        .accessibilityElement(children: .combine)
    }
}

/// Makes non-interactive reading/chart surfaces focusable on tvOS so users can scroll to them
/// inside a `ScrollView` with the Siri Remote while displaying a subtle accent focus ring.
private struct HAFocusableReadingSurfaceModifier: ViewModifier {
    @FocusState private var isFocused: Bool
    @Environment(\.haTheme) private var theme
    let cornerRadius: CGFloat?

    func body(content: Content) -> some View {
        let radius = cornerRadius ?? theme.cardCornerRadius
        content
            .focusable(true)
            .focused($isFocused)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(theme.primaryAccent, lineWidth: 2.5)
                }
            }
    }
}

public extension View {
    func haFocusableReadingSurface(cornerRadius: CGFloat? = nil) -> some View {
        modifier(HAFocusableReadingSurfaceModifier(cornerRadius: cornerRadius))
    }
}

/// Reusable empty/placeholder state with calibrated Home Assistant typography.
public struct HATVEmptyStateView: View {
    @Environment(\.haTheme) private var theme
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
                .foregroundStyle(theme.primaryAccent)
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
                    .buttonStyle(HAPillButtonStyle(isSelected: true))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding(32)
    }
}
