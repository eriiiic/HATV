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
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(theme.cardSurfaceColor.opacity(theme.cardFillOpacity))
                    if let tint {
                        shape.fill(tint.opacity(0.08))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    tint?.opacity(0.30) ?? Color.white.opacity(theme.cardBorderOpacity),
                    lineWidth: 1
                )
            }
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

/// Focus-aware Home Assistant button style that highlights the card border in `--tile-color`
/// and applies a gentle 1.02× lift without inverting text colors or adding tvOS `.card` chrome bloat.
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
            let shape = RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.98 : (isFocused ? 1.02 : 1.0))

            configuration.label
                .background {
                    shape.fill(theme.cardSurfaceColor.opacity(resolvedFillOpacity))
                    if isFocused {
                        shape.fill(resolvedAccent.opacity(0.15))
                    }
                }
                .clipShape(shape)
                .contentShape(shape)
                .overlay {
                    shape.strokeBorder(
                        isFocused ? resolvedAccent : Color.white.opacity(theme.cardBorderOpacity),
                        lineWidth: isFocused ? 2.5 : 1
                    )
                }
                .shadow(
                    color: isFocused ? resolvedAccent.opacity(0.32) : .black.opacity(0.22),
                    radius: isFocused ? 14 : 4,
                    y: isFocused ? 6 : 2
                )
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isFocused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
        }
    }
}

/// Compact pill/button style for inline card features, chips, toolbar pills, and More-Info mode buttons.
public struct HAPillButtonStyle: ButtonStyle {
    private let isSelected: Bool
    private let tint: Color?
    private let cornerRadius: CGFloat

    public init(
        isSelected: Bool = false,
        tint: Color? = nil,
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
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let isSelected: Bool
        let tint: Color?
        let cornerRadius: CGFloat

        var body: some View {
            let resolvedTint = tint ?? theme.primaryAccent
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let scale: CGFloat = reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0))

            configuration.label
                .font(HATypography.captionBold)
                .foregroundStyle(isSelected ? resolvedTint : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background {
                    shape.fill(
                        isSelected
                            ? resolvedTint.opacity(0.24)
                            : (isFocused ? Color.white.opacity(0.16) : Color.white.opacity(0.07))
                    )
                }
                .overlay {
                    shape.strokeBorder(
                        isFocused
                            ? (isSelected ? resolvedTint : Color.white.opacity(0.85))
                            : (isSelected ? resolvedTint.opacity(0.55) : Color.white.opacity(0.08)),
                        lineWidth: isFocused ? 2 : 1
                    )
                }
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isFocused)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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
            Capsule().strokeBorder(Color.white.opacity(theme.cardBorderOpacity), lineWidth: 1)
        }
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
