import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `sensor` cards with a live value header and Swift Charts sparkline.
struct SensorChartCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entityID = card.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent
        let historyKey = entityID.map { "\($0)#\(card.hoursToShow)" }
        let samples = historyKey.flatMap { store.historyCache[$0] } ?? []

        Button {
            if let entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: entity.map(HAIconResolver.symbolName(for:)) ?? "chart.xyaxis.line")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(accent)
                    Text(card.title ?? entity?.friendlyName ?? "Sensor")
                        .font(.headline.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                }

                Text(entity?.formattedState ?? "—")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                if samples.count >= 2 {
                    Chart(samples) { point in
                        AreaMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Value", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.35), accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Value", point.value)
                        )
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 90)
                } else {
                    Text("Last \(card.hoursToShow)h trend")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 90, alignment: .bottomLeading)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.card)
        .task(id: entityID) {
            if let entityID {
                await store.loadHistoryIfNeeded(for: entityID, hours: card.hoursToShow)
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        SensorChartCardView(
            card: LovelaceCardConfig(json: ["type": .string("sensor"), "name": .string("Living Room Temp")], idPrefix: "s"),
            store: AppStore()
        )
        .frame(width: 480)
    }
}
