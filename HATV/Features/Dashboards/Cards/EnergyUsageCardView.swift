import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `energy-usage-graph` / `energy-distribution` cards using live `energy/get_prefs`
/// and hourly `recorder/statistics_during_period` kWh buckets.
struct EnergyUsageCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct EnergyBucket: Identifiable {
        let id: String
        let timestamp: Date
        let category: String
        let kWh: Double
        let color: Color
    }

    var body: some View {
        let prefs = store.energyPrefs
        let gridSeries = sumHourlyBuckets(
            ids: prefs?.gridConsumptionIDs ?? [],
            category: "Grid",
            color: .haPrimary
        )
        let solarSeries = sumHourlyBuckets(
            ids: prefs?.solarIDs ?? [],
            category: "Solar",
            color: .haActiveAmber
        )
        let returnSeries = sumHourlyBuckets(
            ids: prefs?.gridReturnIDs ?? [],
            category: "Returned",
            color: .haMediaPurple
        )

        let totalGrid = gridSeries.reduce(0) { $0 + max(0, $1.kWh) }
        let totalSolar = solarSeries.reduce(0) { $0 + max(0, $1.kWh) }
        let totalReturn = returnSeries.reduce(0) { $0 + max(0, $1.kWh) }
        let allBuckets = gridSeries + solarSeries + returnSeries

        HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.haActiveAmber)

                    Text(card.title ?? "Energy Usage")
                        .font(HATypography.cardTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    HStack(spacing: 10) {
                        summaryBadge(label: "Grid", value: totalGrid, tint: .haPrimary)
                        if !(prefs?.solarIDs.isEmpty ?? true) || totalSolar > 0 {
                            summaryBadge(label: "Solar", value: totalSolar, tint: .haActiveAmber)
                        }
                        if !(prefs?.gridReturnIDs.isEmpty ?? true) || totalReturn > 0 {
                            summaryBadge(label: "Return", value: totalReturn, tint: .haMediaPurple)
                        }
                    }
                }

                if !allBuckets.isEmpty {
                    Chart(allBuckets) { item in
                        BarMark(
                            x: .value("Hour", item.timestamp, unit: .hour),
                            y: .value("kWh", item.kWh)
                        )
                        .foregroundStyle(item.color)
                        .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel(format: .dateTime.hour())
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel()
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 150)
                } else {
                    fallbackEnergyEntitiesList
                }
            }
        }
        .task(id: card.hoursToShow) {
            await store.loadEnergyIfNeeded(hours: card.hoursToShow)
        }
    }

    @ViewBuilder
    private var fallbackEnergyEntitiesList: some View {
        let energyEntities = store.entities.values
            .filter { $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "") && !$0.isUnavailable }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
            .prefix(4)

        if energyEntities.isEmpty {
            Text("Configure Energy Dashboard sources in Home Assistant to display hourly kWh bars.")
                .font(HATypography.caption)
                .foregroundStyle(.secondary)
                .frame(minHeight: 72, alignment: .leading)
        } else {
            VStack(spacing: 6) {
                ForEach(Array(energyEntities)) { sensor in
                    Button {
                        store.moreInfoPresentation = .init(entityID: sensor.entityID)
                    } label: {
                        HStack {
                            Text(sensor.friendlyName)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(sensor.formattedState)
                                .font(HATypography.callout)
                                .foregroundStyle(.primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haActiveAmber, cornerRadius: 8))
                }
            }
        }
    }

    private func summaryBadge(label: String, value: Double, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text("\(label) \(value.formatted(.number.precision(.fractionLength(0...1)))) kWh")
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14), in: Capsule())
    }

    private func sumHourlyBuckets(ids: [String], category: String, color: Color) -> [EnergyBucket] {
        var totalsByHour: [Date: Double] = [:]
        let calendar = Calendar.current
        for id in ids {
            guard let points = store.energySeriesCache[id], points.count >= 2 else { continue }
            // Convert cumulative `sum` or hourly `change` into positive hourly deltas when monotonic
            let isMonotonic = zip(points, points.dropFirst()).allSatisfy { $1.value >= $0.value - 0.001 }
            if isMonotonic, let first = points.first, let last = points.last, last.value > first.value {
                for (prev, curr) in zip(points, points.dropFirst()) {
                    let delta = max(0, curr.value - prev.value)
                    let bucketDate = calendar.dateInterval(of: .hour, for: curr.timestamp)?.start ?? curr.timestamp
                    totalsByHour[bucketDate, default: 0] += delta
                }
            } else {
                for pt in points {
                    let bucketDate = calendar.dateInterval(of: .hour, for: pt.timestamp)?.start ?? pt.timestamp
                    totalsByHour[bucketDate, default: 0] += max(0, pt.value)
                }
            }
        }
        return totalsByHour.keys.sorted().map { date in
            let val = totalsByHour[date] ?? 0
            return EnergyBucket(
                id: "\(category)-\(date.timeIntervalSince1970)",
                timestamp: date,
                category: category,
                kWh: category == "Returned" ? -val : val,
                color: color
            )
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EnergyUsageCardView(
            card: LovelaceCardConfig(json: ["type": .string("energy-usage-graph")], idPrefix: "energy"),
            store: AppStore()
        )
        .frame(width: 560)
    }
}
