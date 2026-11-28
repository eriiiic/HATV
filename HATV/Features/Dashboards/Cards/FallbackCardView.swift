import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Graceful native fallback for `custom:*` (HACS), `alarm-panel`, `logbook`, and future Lovelace cards.
/// Automatically inspects `entity` / `entities` / `tap_action` so custom cards stay genuinely interactive on Apple TV.
struct FallbackCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            HATVEntityTile(
                entity: entity,
                customTitle: card.title,
                customIcon: card.icon,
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
            Button {
                Task {
                    await store.executeLovelaceAction(card.tapAction, fallbackEntityID: nil)
                }
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: HAIconResolver.symbolName(forRawIcon: card.icon))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.haAccent)
                        Spacer()
                        Text(card.rawType.replacingOccurrences(of: "custom:", with: ""))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(card.title ?? card.rawType)
                        .font(.headline.weight(.semibold))
                        .lineLimit(2)
                }
                .padding(HATVMetrics.cardPadding)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.standardTileMinHeight, alignment: .topLeading)
            }
            .buttonStyle(.card)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        FallbackCardView(
            card: LovelaceCardConfig(json: ["type": .string("custom:mushroom-template-card"), "name": .string("Custom Card")], idPrefix: "f"),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
