import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `entities` list cards with interactive focus rows.
struct EntitiesCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        HATVGlassPanel {
            VStack(alignment: .leading, spacing: 16) {
                if let title = card.title, !title.isEmpty {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                }

                VStack(spacing: 10) {
                    ForEach(card.entities) { row in
                        let entity = store.entity(for: row.entityID)
                        let accent = entity.map(HAEntityColor.accent(for:)) ?? .secondary
                        let symbol = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                            ?? entity.map(HAIconResolver.symbolName(for:))
                            ?? "circle.fill"

                        Button {
                            Task {
                                await store.executeLovelaceAction(row.tapAction, fallbackEntityID: row.entityID)
                            }
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: symbol)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                                    .frame(width: 34)

                                Text(row.name ?? entity?.friendlyName ?? row.entityID)
                                    .font(.headline.weight(.medium))
                                    .lineLimit(1)

                                Spacer()

                                Text(entity?.formattedState ?? "Unknown")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.glass)
                        .contextMenu {
                            Button {
                                store.moreInfoPresentation = .init(entityID: row.entityID)
                            } label: {
                                Label("More Info", systemImage: "info.circle")
                            }
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntitiesCardView(
            card: LovelaceCardConfig(json: ["type": .string("entities"), "title": .string("Status")], idPrefix: "e"),
            store: AppStore()
        )
    }
}
