import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `glance` cards as a compact tvOS horizontal/grid cluster.
struct GlanceCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private let columns = [
        GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 16),
    ]

    var body: some View {
        HATVGlassPanel {
            VStack(alignment: .leading, spacing: 18) {
                if let title = card.title, !title.isEmpty {
                    Text(title)
                        .font(.title3.weight(.bold))
                }

                LazyVGrid(columns: columns, spacing: 16) {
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
                            VStack(spacing: 10) {
                                Image(systemName: symbol)
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)

                                Text(row.name ?? entity?.friendlyName ?? row.entityID)
                                    .font(.callout.weight(.semibold))
                                    .lineLimit(1)

                                Text(entity?.formattedState ?? "—")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                                    .lineLimit(1)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.card)
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        GlanceCardView(
            card: LovelaceCardConfig(json: ["type": .string("glance"), "title": .string("Quick Glance")], idPrefix: "g"),
            store: AppStore()
        )
    }
}
