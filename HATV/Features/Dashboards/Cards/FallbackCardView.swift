import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Graceful native fallback for unrecognized `custom:*` (HACS) cards.
/// Automatically routes domain-specific custom cards (`weather.*`, `camera.*`, `climate.*`, `media_player.*`)
/// to their rich native views, or renders interactive Home Assistant tiles/stacks.
struct FallbackCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if card.raw["cameras"]?.arrayValue != nil {
            AdvancedCameraCardView(card: card, store: store)
        } else if card.areaID != nil {
            AreaSummaryCardView(card: card, store: store)
        } else if !card.childCards.isEmpty || !card.stateSwitchCards.isEmpty {
            StackCardView(card: card, store: store)
        } else if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            switch entity.domain {
            case .weather:
                WeatherForecastCardView(card: card, store: store)
            case .camera:
                CameraPreviewCardView(card: card, store: store)
            case .climate, .waterHeater:
                ThermostatCardView(card: card, store: store)
            case .mediaPlayer:
                MediaControlCardView(card: card, store: store)
            default:
                HATVEntityTile(
                    entity: entity,
                    customTitle: card.title.flatMap { store.displayTemplateText($0) },
                    customSubtitle: card.subtitle.flatMap { store.displayTemplateText($0) },
                    customIcon: card.icon,
                    customColor: HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity),
                    vertical: card.vertical,
                    hasFeatures: !card.features.isEmpty,
                    onTap: {
                        Task {
                            await store.executeLovelaceAction(card.tapAction, fallbackEntityID: entity.entityID)
                        }
                    },
                    onLongPress: {
                        Task {
                            await store.executeHoldAction(card.holdAction, fallbackEntityID: entity.entityID)
                        }
                    },
                    features: {
                        if !card.features.isEmpty {
                            CardFeaturesBarView(features: card.features, entity: entity, store: store)
                        }
                    }
                )
            }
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
                                .foregroundStyle(Color.haPrimary)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(cleanName)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        if let subtitle = card.subtitle ?? card.entityID,
                           let displaySubtitle = store.displayTemplateText(subtitle),
                           !displaySubtitle.isEmpty {
                            Text(displaySubtitle)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(Color.secondary)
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
            .onPlayPauseCommand {
                if card.holdAction != nil || card.entityID != nil {
                    Task {
                        await store.executeHoldAction(card.holdAction, fallbackEntityID: card.entityID)
                    }
                }
            }
            .contextMenu {
                if let holdAction = card.holdAction {
                    Button("Hold Action") {
                        Task {
                            await store.executeHoldAction(holdAction, fallbackEntityID: card.entityID)
                        }
                    }
                }
                if let entityID = card.entityID {
                    Button("More Info") {
                        store.moreInfoPresentation = .init(entityID: entityID)
                    }
                }
            }
        }
    }

    private var formattedCardTitle: String {
        if let title = store.displayTemplateText(card.title), !title.isEmpty {
            return title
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
