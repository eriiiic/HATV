import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders all native Home Assistant Lovelace `energy-*` cards (`energy-distribution`, `energy-usage-graph`,
/// `energy-solar-graph`, `energy-gas-graph`, `energy-water-graph`, `energy-devices-graph`, `energy-sources-table`,
/// `energy-*-gauge`, and `energy-date-selection`).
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
        let hours = store.energyPeriodHours
        Group {
            switch card.kind {
            case .energyDateSelection:
                dateSelectionStrip
            case .energyDistribution:
                distributionCard(hours: hours)
            case .energySolarGraph:
                singleSourceGraph(
                    title: card.title ?? "Solar Production",
                    icon: "sun.max.fill",
                    ids: store.energyPrefs?.solarIDs ?? [],
                    tint: .haActiveAmber,
                    hours: hours
                )
            case .energyGasGraph:
                singleSourceGraph(
                    title: card.title ?? "Gas Consumption",
                    icon: "flame.fill",
                    ids: store.energyPrefs?.gasIDs ?? [],
                    tint: .haClimateHeat,
                    hours: hours
                )
            case .energyWaterGraph:
                singleSourceGraph(
                    title: card.title ?? "Water Consumption",
                    icon: "drop.fill",
                    ids: store.energyPrefs?.waterIDs ?? [],
                    tint: .haInfo,
                    hours: hours
                )
            case .energyDevicesGraph, .energySourcesTable:
                devicesSummaryCard(hours: hours)
            case .energyGauge:
                selfSufficiencyGaugeCard(hours: hours)
            default:
                usageGraphCard(hours: hours)
            }
        }
        .task(id: hours) {
            await store.loadEnergyIfNeeded(hours: hours)
        }
    }

    private var dateSelectionStrip: some View {
        HStack(spacing: 8) {
            ForEach([(24, "Today (24h)"), (168, "7 Days"), (720, "30 Days")], id: \.0) { opt in
                Button(opt.1) {
                    store.energyPeriodHours = opt.0
                }
                .buttonStyle(HAPillButtonStyle(isSelected: store.energyPeriodHours == opt.0, tint: .haPrimary))
            }
            Spacer()
            Button("Full Energy Dashboard") {
                store.selectedTab = .energy
            }
            .buttonStyle(HAPillButtonStyle())
        }
        .focusSection()
    }

    private func distributionCard(hours: Int) -> some View {
        let prefs = store.energyPrefs
        let grid = sumTotal(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let returned = sumTotal(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solar = sumTotal(ids: prefs?.solarIDs ?? [], hours: hours)
        let home = max(0, grid + max(0, solar - returned))

        return Button {
            store.selectedTab = .energy
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(card.title ?? "Energy Distribution", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    summaryPill(label: "Grid", value: grid, tint: .haPrimary, icon: "bolt.fill")
                    if solar > 0 || !(prefs?.solarIDs.isEmpty ?? true) {
                        summaryPill(label: "Solar", value: solar, tint: .haActiveAmber, icon: "sun.max.fill")
                    }
                    summaryPill(label: "Home", value: home, tint: .haAccent, icon: "house.fill")
                    if returned > 0 {
                        summaryPill(label: "Return", value: returned, tint: .haMediaPurple, icon: "arrow.uturn.left")
                    }
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary))
    }

    private func selfSufficiencyGaugeCard(hours: Int) -> some View {
        let prefs = store.energyPrefs
        let grid = sumTotal(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let returned = sumTotal(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solar = sumTotal(ids: prefs?.solarIDs ?? [], hours: hours)
        let selfConsumed = max(0, solar - returned)
        let home = max(0.01, grid + selfConsumed)
        let pct = min(100, max(0, (selfConsumed / home) * 100.0))

        return Button {
            store.selectedTab = .energy
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * (pct / 100.0))
                        .stroke(Color.haSuccess, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    Text("\(Int(pct.rounded()))%")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                }
                .frame(width: 96, height: 96)

                Text(card.title ?? "Self-Sufficiency")
                    .font(HATypography.tilePrimary)
                    .lineLimit(1)
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haSuccess))
    }

    private func usageGraphCard(hours: Int) -> some View {
        let prefs = store.energyPrefs
        let bucketUnit: Calendar.Component = hours <= 48 ? .hour : .day
        let gridSeries = sumBuckets(ids: prefs?.gridConsumptionIDs ?? [], category: "Grid", color: .haPrimary, hours: hours, unit: bucketUnit)
        let solarSeries = sumBuckets(ids: prefs?.solarIDs ?? [], category: "Solar", color: .haActiveAmber, hours: hours, unit: bucketUnit)
        let returnSeries = sumBuckets(ids: prefs?.gridReturnIDs ?? [], category: "Returned", color: .haMediaPurple, hours: hours, unit: bucketUnit)

        let totalGrid = gridSeries.reduce(0) { $0 + max(0, $1.kWh) }
        let totalSolar = solarSeries.reduce(0) { $0 + max(0, $1.kWh) }
        let allBuckets = gridSeries + solarSeries + returnSeries

        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.haActiveAmber)

                    Text(card.title ?? "Energy Usage")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    summaryBadge(label: "Grid", value: totalGrid, tint: .haPrimary)
                    if !(prefs?.solarIDs.isEmpty ?? true) || totalSolar > 0 {
                        summaryBadge(label: "Solar", value: totalSolar, tint: .haActiveAmber)
                    }
                }

                if !allBuckets.isEmpty {
                    Chart(allBuckets) { item in
                        BarMark(
                            x: .value("Time", item.timestamp, unit: bucketUnit),
                            y: .value("kWh", item.kWh)
                        )
                        .foregroundStyle(item.color)
                        .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel(format: bucketUnit == .hour ? .dateTime.hour() : .dateTime.day().month(.abbreviated))
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 150)
                } else {
                    devicesSummaryCard(hours: hours)
                }
            }
        }
    }

    private func singleSourceGraph(
        title: String,
        icon: String,
        ids: [String],
        tint: Color,
        hours: Int
    ) -> some View {
        let bucketUnit: Calendar.Component = hours <= 48 ? .hour : .day
        let series = sumBuckets(ids: ids, category: title, color: tint, hours: hours, unit: bucketUnit)
        let total = series.reduce(0) { $0 + max(0, $1.kWh) }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(total.formatted(.number.precision(.fractionLength(0...1)))) kWh")
                        .font(HATypography.callout.monospacedDigit())
                        .foregroundStyle(tint)
                }

                if !series.isEmpty {
                    Chart(series) { item in
                        BarMark(
                            x: .value("Time", item.timestamp, unit: bucketUnit),
                            y: .value("Value", item.kWh)
                        )
                        .foregroundStyle(tint)
                        .cornerRadius(3)
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 120)
                }
            }
        }
    }

    private func devicesSummaryCard(hours: Int) -> some View {
        let configured = store.energyPrefs?.deviceConsumption ?? []
        let rows: [(id: String, name: String, text: String)] = if !configured.isEmpty {
            configured.prefix(6).map { dev in
                let val = sumTotal(ids: [dev.statConsumption], hours: hours)
                let name = dev.name ?? store.entity(for: dev.statConsumption)?.friendlyName ?? dev.statConsumption
                return (dev.statConsumption, name, "\(val.formatted(.number.precision(.fractionLength(0...1)))) kWh")
            }
        } else {
            store.entities.values
                .filter { $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "") && !$0.isUnavailable }
                .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
                .prefix(5)
                .map { ($0.entityID, $0.friendlyName, $0.formattedState) }
        }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(card.title ?? "Device Energy")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Button("Energy Tab") {
                        store.selectedTab = .energy
                    }
                    .buttonStyle(HAPillButtonStyle())
                }

                ForEach(rows, id: \.id) { row in
                    HStack {
                        Text(row.name)
                            .font(HATypography.tileSecondary)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Text(row.text)
                            .font(HATypography.captionBold.monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

    private func summaryPill(label: String, value: Double, tint: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(label)
                    .font(HATypography.overline)
                    .foregroundStyle(.secondary)
            }
            Text("\(value.formatted(.number.precision(.fractionLength(0...1)))) kWh")
                .font(HATypography.callout.monospacedDigit())
                .foregroundStyle(.primary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func summaryBadge(label: String, value: Double, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text("\(label) \(value.formatted(.number.precision(.fractionLength(0...1)))) kWh")
                .font(HATypography.captionBold)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14), in: Capsule())
    }

    private func sumTotal(ids: [String], hours: Int) -> Double {
        ids.reduce(0) { acc, id in
            let pts = store.energySeries(for: id, hours: hours)
            guard !pts.isEmpty else { return acc }
            let isCumulative = pts.count >= 2
                && zip(pts, pts.dropFirst()).allSatisfy { $1.value >= $0.value - 0.001 }
                && (pts.last?.value ?? 0) > (pts.first?.value ?? 0) * 1.5
                && (pts.first?.value ?? 0) > 50
            if isCumulative, let first = pts.first, let last = pts.last {
                return acc + max(0, last.value - first.value)
            }
            return acc + pts.reduce(0) { $0 + max(0, $1.value) }
        }
    }

    private func sumBuckets(
        ids: [String],
        category: String,
        color: Color,
        hours: Int,
        unit: Calendar.Component
    ) -> [EnergyBucket] {
        var totals: [Date: Double] = [:]
        let calendar = Calendar.current
        for id in ids {
            let points = store.energySeries(for: id, hours: hours)
            guard !points.isEmpty else { continue }
            let isCumulative = points.count >= 2
                && zip(points, points.dropFirst()).allSatisfy { $1.value >= $0.value - 0.001 }
                && (points.last?.value ?? 0) > (points.first?.value ?? 0) * 1.5
                && (points.first?.value ?? 0) > 50
            if isCumulative {
                for (prev, curr) in zip(points, points.dropFirst()) {
                    let b = calendar.dateInterval(of: unit, for: curr.timestamp)?.start ?? curr.timestamp
                    totals[b, default: 0] += max(0, curr.value - prev.value)
                }
            } else {
                for pt in points {
                    let b = calendar.dateInterval(of: unit, for: pt.timestamp)?.start ?? pt.timestamp
                    totals[b, default: 0] += max(0, pt.value)
                }
            }
        }
        return totals.keys.sorted().map { date in
            let val = totals[date] ?? 0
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
            card: LovelaceCardConfig(json: ["type": .string("energy-distribution")], idPrefix: "energy"),
            store: AppStore()
        )
        .frame(width: 560)
    }
}
