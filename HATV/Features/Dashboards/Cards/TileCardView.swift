import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `tile`, `button`, and `light` cards using the native tvOS entity tile.
struct TileCardView: View {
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
        } else {
            Button {
                Task {
                    await store.executeLovelaceAction(card.tapAction, fallbackEntityID: card.entityID)
                }
            } label: {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: HAIconResolver.symbolName(forRawIcon: card.icon))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.haAccent)
                    Spacer()
                    Text(card.title ?? card.entityID ?? "Action")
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
        TileCardView(
            card: LovelaceCardConfig(json: ["type": .string("tile"), "name": .string("Movie Time")], idPrefix: "tile"),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
