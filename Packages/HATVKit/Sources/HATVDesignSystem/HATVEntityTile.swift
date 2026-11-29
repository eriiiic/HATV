import HATVIconic
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-tile-card` (`HATileCard` in `home-assistant/iOS` `HADesignSystem`):
/// - Horizontal row (`62pt` min height): `38pt` circular state-tinted icon on the left + 2-line primary/secondary info on the right (or centered vertical layout when `vertical == true`).
/// - Card background stays clean dark `#1C1C1E` while `--tile-color` lights up the icon badge and the tvOS focus border!
/// - Supports an optional `features` view slot rendered underneath inside the same `ha-card` without swallowing focus from child buttons.
public struct HATVEntityTile<Features: View>: View {
    private let entity: HAEntitySnapshot
    private let customTitle: String?
    private let customSubtitle: String?
    private let customIcon: String?
    private let customColor: Color?
    private let vertical: Bool
    private let onTap: () -> Void
    private let onLongPress: (() -> Void)?
    private let features: Features
    private let hasFeatures: Bool

    public init(
        entity: HAEntitySnapshot,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        customIcon: String? = nil,
        customColor: Color? = nil,
        vertical: Bool = false,
        hasFeatures: Bool = true,
        onTap: @escaping () -> Void,
        onLongPress: (() -> Void)? = nil,
        @ViewBuilder features: () -> Features
    ) {
        self.entity = entity
        self.customTitle = customTitle
        self.customSubtitle = customSubtitle
        self.customIcon = customIcon
        self.customColor = customColor
        self.vertical = vertical
        self.hasFeatures = hasFeatures
        self.onTap = onTap
        self.onLongPress = onLongPress
        self.features = features()
    }

    public var body: some View {
        let resolvedAccent = customColor ?? HAEntityColor.accent(for: entity)
        let iconActive = entity.isActive || (customColor != nil && !entity.isUnavailable)
        let iconTint: Color = iconActive ? resolvedAccent : .secondary
        let symbol = customIcon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? HAIconResolver.symbolName(for: entity)
        let secondaryLine = customSubtitle ?? defaultSecondaryText

        if hasFeatures {
            HACardSurface(cornerRadius: HATVMetrics.cardCornerRadius, padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Button(action: onTap) {
                        tileMainContent(symbol: symbol, iconTint: iconTint, iconActive: iconActive, secondary: secondaryLine)
                    }
                    .buttonStyle(
                        HAFocusableSurfaceButtonStyle(
                            accent: resolvedAccent,
                            cornerRadius: HATVMetrics.cardCornerRadius,
                            fillOpacity: 0.01
                        )
                    )
                    .contextMenu {
                        moreInfoMenuItem
                    }

                    features
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                        .padding(.top, 4)
                }
            }
        } else {
            Button(action: onTap) {
                tileMainContent(symbol: symbol, iconTint: iconTint, iconActive: iconActive, secondary: secondaryLine)
            }
            .buttonStyle(
                HAFocusableSurfaceButtonStyle(
                    accent: resolvedAccent,
                    cornerRadius: HATVMetrics.cardCornerRadius
                )
            )
            .contextMenu {
                moreInfoMenuItem
            }
        }
    }

    @ViewBuilder
    private func tileMainContent(
        symbol: String,
        iconTint: Color,
        iconActive: Bool,
        secondary: String
    ) -> some View {
        if vertical {
            VStack(spacing: 8) {
                iconBadge(symbol: symbol, tint: iconTint, isActive: iconActive)
                VStack(spacing: 2) {
                    Text(customTitle ?? entity.friendlyName)
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(secondary)
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 12) {
                iconBadge(symbol: symbol, tint: iconTint, isActive: iconActive)

                VStack(alignment: .leading, spacing: 2) {
                    Text(customTitle ?? entity.friendlyName)
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(secondary)
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: 4)

                if onLongPress != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .opacity(entity.domain.isToggleable ? 0 : 0.7)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
        }
    }

    private func iconBadge(symbol: String, tint: Color, isActive: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(isActive ? tint.opacity(0.20) : Color.white.opacity(0.08))
                .frame(
                    width: HATVMetrics.haTileIconCircleSize,
                    height: HATVMetrics.haTileIconCircleSize
                )
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                        .foregroundStyle(tint)
                        .symbolRenderingMode(.hierarchical)
                }

            if entity.isUnavailable {
                Circle()
                    .fill(Color.haWarning)
                    .frame(width: 14, height: 14)
                    .overlay {
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(.black)
                    }
                    .offset(x: 2, y: -2)
            }
        }
    }

    @ViewBuilder
    private var moreInfoMenuItem: some View {
        if let onLongPress {
            Button(action: onLongPress) {
                Label("More Info & Controls", systemImage: "slider.horizontal.3")
            }
        }
    }

    private var defaultSecondaryText: String {
        if let secondary = entity.secondaryStatus, !secondary.isEmpty, entity.domain == .climate {
            return "\(entity.formattedState) · \(secondary)"
        }
        return entity.formattedState
    }
}

public extension HATVEntityTile where Features == EmptyView {
    init(
        entity: HAEntitySnapshot,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        customIcon: String? = nil,
        customColor: Color? = nil,
        vertical: Bool = false,
        onTap: @escaping () -> Void,
        onLongPress: (() -> Void)? = nil
    ) {
        self.init(
            entity: entity,
            customTitle: customTitle,
            customSubtitle: customSubtitle,
            customIcon: customIcon,
            customColor: customColor,
            vertical: vertical,
            hasFeatures: false,
            onTap: onTap,
            onLongPress: onLongPress,
            features: { EmptyView() }
        )
    }
}
