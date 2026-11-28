import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `area` summary cards and navigates straight to that room in the Areas tab.
struct AreaSummaryCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let area = store.areas.first(where: { $0.areaID == card.areaID })
        let entities = area.map(store.entities(in:)) ?? []
        let lightsOn = entities.filter { $0.domain == .light && $0.isActive }.count
        let symbol = HAIconResolver.symbolName(forRawIcon: card.icon ?? area?.icon, fallback: "house.fill")

        Button {
            if let area {
                store.selectedAreaID = area.areaID
                store.selectedTab = .areas
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(lightsOn > 0 ? .haActiveAmber : .haAccent)
                    Spacer()
                    if lightsOn > 0 {
                        HATVStatusPill(title: "\(lightsOn) On", symbolName: "lightbulb.fill", tint: .haActiveAmber)
                    }
                }
                Spacer()
                Text(card.title ?? area?.name ?? card.areaID ?? "Area")
                    .font(.headline.weight(.bold))
                    .lineLimit(2)
                Text("\(entities.count) entities")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.standardTileMinHeight, alignment: .topLeading)
        }
        .buttonStyle(.card)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AreaSummaryCardView(
            card: LovelaceCardConfig(json: ["type": .string("area"), "area": .string("living_room")], idPrefix: "a"),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
