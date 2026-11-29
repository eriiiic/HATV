import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-glance-card` (`HAGlanceCard` in `home-assistant/iOS`).
struct GlanceCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let colCount = max(2, min(card.columns ?? min(max(card.entities.count, 2), 5), 5))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: colCount)

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                if let title = card.title, !title.isEmpty {
                    Text(title)
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(card.entities) { row in
                        let entity = store.entity(for: row.entityID)
                        let accent = entity.map(HAEntityColor.accent(for:)) ?? .secondary
                        let symbol = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                            ?? entity.map(HAIconResolver.symbolName(for:))
                            ?? "circle.fill"

                        Button {
                            Task {
                                if let tap = row.tapAction {
                                    await store.executeLovelaceAction(tap, fallbackEntityID: row.entityID)
                                } else {
                                    store.moreInfoPresentation = .init(entityID: row.entityID)
                                }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Text(row.name ?? entity?.friendlyName ?? row.entityID)
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Image(systemName: symbol)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                                    .frame(height: 28)

                                Text(entity?.formattedState ?? "—")
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 10, fillOpacity: 0.01))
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
            card: LovelaceCardConfig(json: ["type": .string("glance"), "title": .string("Capteurs")], idPrefix: "g"),
            store: AppStore()
        )
        .frame(width: 460)
    }
}
