import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-glance-card` (`HAGlanceCard` in `home-assistant/iOS`)
/// honoring `show_name`, `show_state`, `show_icon`, and `state_color`.
struct GlanceCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let colCount = max(2, min(card.columns ?? min(max(card.entities.count, 2), 5), 5))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: colCount)
        let showName = card.raw["show_name"]?.boolValue ?? true
        let showIcon = card.raw["show_icon"]?.boolValue ?? true
        let showState = card.raw["show_state"]?.boolValue ?? true
        let useStateColor = card.raw["state_color"]?.boolValue ?? true

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                if let title = card.title, !title.isEmpty {
                    Text(store.resolveTemplateText(title) ?? title)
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
                                if let tap = row.tapAction ?? card.tapAction {
                                    await store.executeLovelaceAction(tap, fallbackEntityID: row.entityID)
                                } else {
                                    store.moreInfoPresentation = .init(entityID: row.entityID)
                                }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                if showName {
                                    Text(row.name ?? entity?.friendlyName ?? row.entityID)
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                        .lineLimit(1)
                                }

                                if showIcon {
                                    Image(systemName: symbol)
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle((entity?.isActive == true && useStateColor) ? accent : Color.secondary)
                                        .frame(height: 28)
                                }

                                if showState {
                                    Text(entity?.formattedState ?? "—")
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                }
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
        .focusSection()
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
