import Charts
import HATVDesignSystem
import HATVModels
import SwiftUI

/// 24-hour entity history chart rendered with native Swift Charts inside More Info sheets.
struct EntityHistoryChartView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let key = "\(entity.entityID)#24"
        let samples = store.historyCache[key] ?? []
        let accent = HAEntityColor.accent(for: entity)

        HATVGlassPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Last 24 Hours")
                        .font(.headline)
                    Spacer()
                    if let lastUpdated = entity.lastUpdated {
                        Text("Updated \(lastUpdated, style: .relative) ago")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if samples.count >= 2 {
                    Chart(samples) { point in
                        AreaMark(
                            x: .value("Time", point.timestamp),
                            y: .value("State", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.32), accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("State", point.value)
                        )
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    }
                    .frame(height: 220)
                } else {
                    Text("No numeric or binary history recorded in the past 24 hours.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 24)
                }
            }
        }
        .task(id: entity.entityID) {
            await store.loadHistoryIfNeeded(for: entity.entityID, hours: 24)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntityHistoryChartView(entity: HAEntitySnapshot(entityID: "sensor.temp", state: "21.5"), store: AppStore())
            .padding(40)
    }
}
