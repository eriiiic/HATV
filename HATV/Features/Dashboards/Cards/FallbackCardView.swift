import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Graceful native fallback for unrecognized `custom:*` (HACS) cards.
/// Automatically inspects `area`, `entity`, `entities`, `childCards`, and `tap_action`
/// so custom cards stay genuinely interactive and styled like native Home Assistant tiles.
struct FallbackCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if card.areaID != nil {
            AreaSummaryCardView(card: card, store: store)
        } else if !card.childCards.isEmpty {
            StackCardView(card: card, store: store)
        } else if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            HATVEntityTile(
                entity: entity,
                customTitle: card.title.flatMap { store.resolveTemplateText($0) ?? $0 },
                customSubtitle: card.subtitle.flatMap { store.resolveTemplateText($0) ?? $0 },
                customIcon: card.icon,
                customColor: HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity),
                vertical: card.vertical,
                onTap: {
                    Task {
                        await store.executeLovelaceAction(card.tapAction, fallbackEntityID: entity.entityID)
                    }
                },
                onLongPress: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                }
            )
        } else if !card.entities.isEmpty {
            EntitiesCardView(card: card, store: store)
        } else {
            let cleanName = formattedCardTitle
            Button {
                Task {
                    await store.executeLovelaceAction(card.tapAction, fallbackEntityID: card.entityID)
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color.haPrimary.opacity(0.18))
                        .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                        .overlay {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: card.icon, fallback: "square.grid.2x2.fill"))
                                .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                                .foregroundStyle(.haPrimary)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(cleanName)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let subtitle = card.subtitle ?? card.entityID {
                            Text(store.resolveTemplateText(subtitle) ?? subtitle)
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
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary))
        }
    }

    private var formattedCardTitle: String {
        if let title = card.title, !title.isEmpty {
            return store.resolveTemplateText(title) ?? title
        }
        return card.rawType
            .replacingOccurrences(of: "custom:", with: "")
            .replacingOccurrences(of: "-card", with: "")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        FallbackCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("custom:apexcharts-card"), "title": .string("Solar Production")],
                idPrefix: "f"
            ),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
