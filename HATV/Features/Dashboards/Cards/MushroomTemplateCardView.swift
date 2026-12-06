import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders HACS `custom:mushroom-template-card` using live Home Assistant WebSocket Jinja2 template rendering
/// (`primary`, `secondary`, `icon`, `icon_color`, `picture`, `badge_icon`, `badge_color`) and optional inline `features`.
struct MushroomTemplateCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private func evaluateTemplateField(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if AppStore.containsJinjaTemplate(raw) {
            return store.resolveTemplateText(raw)
        }
        return raw
    }

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let primaryText = resolveDisplay(card.primaryTemplate ?? card.title, fallback: entity?.friendlyName ?? "")
        let secondaryText: String = {
            if let explicitSecondary = card.secondaryTemplate ?? card.subtitle {
                return resolveDisplay(explicitSecondary, fallback: "")
            }
            return ""
        }()
        let rawIcon = evaluateTemplateField(card.icon)
        let symbol: String = rawIcon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "sparkles"
        let pictureSource = evaluateTemplateField(card.raw["picture"]?.stringValue)
        let rawColor = evaluateTemplateField(card.color)
        let accent = HAEntityColor.resolveLovelaceColor(rawColor, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
        let isActive = (rawColor != nil && rawColor?.lowercased() != "disabled" && rawColor?.lowercased() != "grey")
            || (entity?.isActive == true)

        let resolvedBadgeIcon = evaluateTemplateField(card.badgeIcon)
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : HAIconResolver.symbolName(forRawIcon: $0) }
        let rawBadgeColor = evaluateTemplateField(card.badgeColor)
        let badgeTint = HAEntityColor.resolveLovelaceColor(rawBadgeColor, fallbackEntity: entity) ?? .haWarning

        let mainButton = Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: entity?.entityID)
                } else if let entity {
                    await store.performPrimaryAction(for: entity)
                }
            }
        } label: {
            if card.vertical {
                VStack(spacing: 8) {
                    iconCircle(
                        symbol: symbol,
                        pictureSource: pictureSource,
                        accent: accent,
                        isActive: isActive,
                        badgeSymbol: resolvedBadgeIcon,
                        badgeTint: badgeTint
                    )
                    VStack(spacing: 2) {
                        if !primaryText.isEmpty {
                            Text(primaryText)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                        }
                        if !secondaryText.isEmpty {
                            Text(secondaryText)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 12) {
                    iconCircle(
                        symbol: symbol,
                        pictureSource: pictureSource,
                        accent: accent,
                        isActive: isActive,
                        badgeSymbol: resolvedBadgeIcon,
                        badgeTint: badgeTint
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        if !primaryText.isEmpty {
                            Text(primaryText)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                        }
                        if !secondaryText.isEmpty {
                            Text(secondaryText)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
            }
        }
        .contextMenu {
            if card.holdAction != nil || entity != nil {
                Button {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entity?.entityID) }
                } label: {
                    Label("More Info & Controls", systemImage: "slider.horizontal.3")
                }
            }
        }
        .onPlayPauseCommand {
            if card.holdAction != nil || entity != nil {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entity?.entityID) }
            }
        }

        if let entity, !card.features.isEmpty {
            HACardSurface(padding: 0) {
                VStack(spacing: 0) {
                    mainButton
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, fillOpacity: 0.01))
                    CardFeaturesBarView(features: card.features, entity: entity, store: store)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                }
            }
            .focusSection()
        } else {
            mainButton
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        }
    }

    private func iconCircle(
        symbol: String,
        pictureSource: String?,
        accent: Color,
        isActive: Bool,
        badgeSymbol: String?,
        badgeTint: Color
    ) -> some View {
        ZStack(alignment: .topTrailing) {
            if let pictureSource, !pictureSource.isEmpty {
                HAAuthenticatedImageView(source: pictureSource, store: store) {
                    Circle().fill(Color.white.opacity(0.08))
                }
                .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                .clipShape(Circle())
            } else {
                Circle()
                    .fill(isActive ? accent.opacity(0.20) : Color.white.opacity(0.08))
                    .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                            .foregroundStyle(isActive ? accent : Color.secondary)
                    }
            }

            if let badgeSymbol {
                Circle()
                    .fill(badgeTint)
                    .frame(width: 16, height: 16)
                    .overlay {
                        Image(systemName: badgeSymbol)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.white)
                    }
                    .offset(x: 3, y: -3)
            }
        }
    }

    private func resolveDisplay(_ templateOrPlain: String?, fallback: String?) -> String {
        guard let templateOrPlain, !templateOrPlain.isEmpty else {
            return fallback ?? ""
        }
        if let rendered = store.resolveTemplateText(templateOrPlain) {
            return rendered
        }
        return fallback ?? "…"
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MushroomTemplateCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:mushroom-template-card"),
                    "primary": .string("Chauffage Matemale"),
                    "secondary": .string("Confort · 20.5 °C"),
                    "icon": .string("mdi:radiator"),
                    "icon_color": .string("orange"),
                ],
                idPrefix: "mt"
            ),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
