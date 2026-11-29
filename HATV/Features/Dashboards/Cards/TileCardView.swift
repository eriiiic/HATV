import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `tile`, `button`, `light`, `humidifier`, `mushroom-*`, and `custom:button-card`
/// using authentic Home Assistant `hui-tile-card` proportions + inline `features` bar.
struct TileCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let resolvedTitle = store.resolveTemplateText(card.title) ?? card.title
        let resolvedSubtitle = store.resolveTemplateText(card.subtitle) ?? card.subtitle

        if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            let customColor = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            let isVertical = card.vertical || card.kind == .button || card.kind == .light

            HATVEntityTile(
                entity: entity,
                customTitle: resolvedTitle,
                customSubtitle: resolvedSubtitle,
                customIcon: card.icon,
                customColor: customColor,
                vertical: isVertical,
                hasFeatures: !card.features.isEmpty,
                onTap: {
                    Task {
                        if let tap = card.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                        } else if card.kind == .tile && !entity.domain.isToggleable {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } else {
                            await store.performPrimaryAction(for: entity)
                        }
                    }
                },
                onLongPress: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                features: {
                    if !card.features.isEmpty {
                        CardFeaturesBarView(features: card.features, entity: entity, store: store)
                    }
                }
            )
        } else {
            let tint = HAEntityColor.resolveLovelaceColor(card.color) ?? .haAccent
            Button {
                Task {
                    await store.executeLovelaceAction(card.tapAction, fallbackEntityID: card.entityID)
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(tint.opacity(0.18))
                        .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                        .overlay {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: card.icon))
                                .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                                .foregroundStyle(tint)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(resolvedTitle ?? card.entityID ?? "Action")
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let resolvedSubtitle, !resolvedSubtitle.isEmpty {
                            Text(resolvedSubtitle)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint))
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        TileCardView(
            card: LovelaceCardConfig(json: ["type": .string("tile"), "name": .string("Ceiling Light")], idPrefix: "tile"),
            store: AppStore()
        )
        .frame(width: 320)
    }
}
