import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders all native Home Assistant Lovelace `energy-*` cards (`energy-distribution`, `energy-usage-graph`,
/// `energy-solar-graph`, `energy-gas-graph`, `energy-water-graph`, `energy-devices-graph`, `energy-sources-table`,
/// `energy-solar-consumed-gauge`, `energy-grid-neutrality-gauge`, `energy-self-sufficiency-gauge`,
/// `energy-carbon-consumed-gauge`, and `energy-date-selection`).
struct EnergyUsageCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct EnergyBucket: Identifiable {
        let id: String
        let timestamp: Date
        let category: String
        let value: Double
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
                    title: store.displayTemplateText(card.title) ?? "Solar Production",
                    icon: "sun.max.fill",
                    ids: store.energyPrefs?.solarIDs ?? [],
                    unit: "kWh",
                    normalizeToKWh: true,
                    tint: .haActiveAmber,
                    hours: hours
                )
            case .energyGasGraph:
                let gasIDs = store.energyPrefs?.gasIDs ?? []
                singleSourceGraph(
                    title: store.displayTemplateText(card.title) ?? "Gas Consumption",
                    icon: "flame.fill",
                    ids: gasIDs,
                    unit: resourceUnit(for: gasIDs.first, fallback: "m³"),
                    normalizeToKWh: false,
                    tint: .haClimateHeat,
                    hours: hours
                )
            case .energyWaterGraph:
                let waterIDs = store.energyPrefs?.waterIDs ?? []
                singleSourceGraph(
                    title: store.displayTemplateText(card.title) ?? "Water Consumption",
                    icon: "drop.fill",
                    ids: waterIDs,
                    unit: resourceUnit(for: waterIDs.first, fallback: "L"),
                    normalizeToKWh: false,
                    tint: .haInfo,
                    hours: hours
                )
            case .energyDevicesGraph, .energySourcesTable:
                devicesSummaryCard(hours: hours, embedded: false)
            case .energyGauge:
                energyGaugeCard(hours: hours)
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
            ForEach([(24, "Today"), (168, "7 Days"), (720, "30 Days")], id: \.0) { opt in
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
        let grid = sumKWh(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let returned = sumKWh(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solar = sumKWh(ids: prefs?.solarIDs ?? [], hours: hours)
        let batteryOut = sumKWh(ids: prefs?.batteryFromIDs ?? [], hours: hours)
        let batteryIn = sumKWh(ids: prefs?.batteryToIDs ?? [], hours: hours)
        let home = max(0, grid + max(0, max(0, solar - returned) + batteryOut - batteryIn))

        return Button {
            store.selectedTab = .energy
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(store.displayTemplateText(card.title) ?? "Energy Distribution", systemImage: "point.3.connected.trianglepath.dotted")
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

    private func energyGaugeCard(hours: Int) -> some View {
        let prefs = store.energyPrefs
        let rawType = card.rawType.lowercased()
        let grid = sumKWh(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let returned = sumKWh(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solar = sumKWh(ids: prefs?.solarIDs ?? [], hours: hours)
        let batteryOut = sumKWh(ids: prefs?.batteryFromIDs ?? [], hours: hours)
        let batteryIn = sumKWh(ids: prefs?.batteryToIDs ?? [], hours: hours)
        let selfConsumedSolar = max(0, solar - returned)
        let netSelf = max(0, selfConsumedSolar + batteryOut - batteryIn)
        let home = max(0.01, grid + netSelf)

        let (defaultTitle, valueLabel, progress, tint): (String, String, Double, Color) = {
            if rawType.contains("solar-consumed") {
                let pct = solar > 0.01 ? min(100, max(0, (selfConsumedSolar / solar) * 100.0)) : 0
                return ("Self-Consumed Solar", "\(Int(pct.rounded()))%", pct / 100.0, .haActiveAmber)
            }
            if rawType.contains("grid-neutrality") {
                let net = returned - grid
                let span = max(0.01, grid + returned)
                let norm = min(1, max(0, (net + span) / (2 * span)))
                let sign = net >= 0 ? "+" : ""
                return ("Grid Neutrality", "\(sign)\(net.formatted(.number.precision(.fractionLength(0...1))))", norm, net >= 0 ? .haSuccess : .haPrimary)
            }
            if rawType.contains("carbon") {
                let lowCarbonShare = min(100, max(0, (netSelf / home) * 100.0))
                return ("Low-Carbon Home Share", "\(Int(lowCarbonShare.rounded()))%", lowCarbonShare / 100.0, .haSuccess)
            }
            let pct = min(100, max(0, (netSelf / home) * 100.0))
            return ("Self-Sufficiency", "\(Int(pct.rounded()))%", pct / 100.0, .haSuccess)
        }()

        let resolvedTitle = store.displayTemplateText(card.title) ?? defaultTitle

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
                        .trim(from: 0.15, to: 0.15 + 0.70 * min(max(progress, 0), 1))
                        .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    Text(valueLabel)
                        .font(HATypography.cardTitle.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(width: 96, height: 96)

                Text(resolvedTitle)
                    .font(HATypography.tilePrimary)
                    .lineLimit(1)
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint))
        .accessibilityLabel("\(resolvedTitle): \(valueLabel)")
    }

    private func usageGraphCard(hours: Int) -> some View {
        let prefs = store.energyPrefs
        let bucketUnit: Calendar.Component = hours <= 48 ? .hour : .day
        let gridDict = bucketDictionary(ids: prefs?.gridConsumptionIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)
        let solarDict = bucketDictionary(ids: prefs?.solarIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)
        let returnDict = bucketDictionary(ids: prefs?.gridReturnIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)

        let totalGrid = gridDict.values.reduce(0, +)
        let totalSolar = solarDict.values.reduce(0, +)
        let allDates = Set(gridDict.keys).union(solarDict.keys).union(returnDict.keys).sorted()
        var allBuckets: [EnergyBucket] = []
        for date in allDates {
            let gVal = gridDict[date] ?? 0
            let sVal = solarDict[date] ?? 0
            let rVal = returnDict[date] ?? 0
            let selfSolar = max(0, sVal - rVal)
            if gVal > 0 {
                allBuckets.append(EnergyBucket(id: "g-\(date.timeIntervalSince1970)", timestamp: date, category: "Grid", value: gVal, color: .haPrimary))
            }
            if selfSolar > 0 {
                allBuckets.append(EnergyBucket(id: "s-\(date.timeIntervalSince1970)", timestamp: date, category: "Solar", value: selfSolar, color: .haActiveAmber))
            }
            if rVal > 0 {
                allBuckets.append(EnergyBucket(id: "r-\(date.timeIntervalSince1970)", timestamp: date, category: "Returned", value: -rVal, color: .haMediaPurple))
            }
        }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.haActiveAmber)

                    Text(store.displayTemplateText(card.title) ?? "Energy Usage")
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
                            y: .value("kWh", item.value)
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
                    devicesSummaryCard(hours: hours, embedded: true)
                }
            }
        }
        .haFocusableReadingSurface()
    }

    private func singleSourceGraph(
        title: String,
        icon: String,
        ids: [String],
        unit: String,
        normalizeToKWh: Bool,
        tint: Color,
        hours: Int
    ) -> some View {
        let bucketUnit: Calendar.Component = hours <= 48 ? .hour : .day
        let dict = bucketDictionary(ids: ids, hours: hours, unit: bucketUnit, normalizeToKWh: normalizeToKWh)
        let series = dict.keys.sorted().map { date in
            EnergyBucket(
                id: "\(title)-\(date.timeIntervalSince1970)",
                timestamp: date,
                category: title,
                value: dict[date] ?? 0,
                color: tint
            )
        }
        let total = dict.values.reduce(0, +)

        return HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(total.formatted(.number.precision(.fractionLength(0...1)))) \(unit)")
                        .font(HATypography.callout.monospacedDigit())
                        .foregroundStyle(tint)
                }

                if !series.isEmpty {
                    Chart(series) { item in
                        BarMark(
                            x: .value("Time", item.timestamp, unit: bucketUnit),
                            y: .value(unit, item.value)
                        )
                        .foregroundStyle(tint)
                        .cornerRadius(3)
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 120)
                }
            }
        }
        .haFocusableReadingSurface()
    }

    @ViewBuilder
    private func devicesSummaryCard(hours: Int, embedded: Bool) -> some View {
        let configured = store.energyPrefs?.deviceConsumption ?? []
        let rows: [(id: String, name: String, text: String)] = if !configured.isEmpty {
            configured.prefix(6).map { dev in
                let val = sumKWh(ids: [dev.statConsumption], hours: hours)
                let name = dev.name ?? store.entity(for: dev.statConsumption)?.friendlyName ?? dev.statConsumption
                return (dev.statConsumption, name, "\(val.formatted(.number.precision(.fractionLength(0...1)))) kWh")
            }
        } else {
            store.entities.values
                .filter { $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "") && !$0.isUnavailable && store.isPrimaryVisibleEntity($0.entityID) }
                .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
                .prefix(5)
                .map { ($0.entityID, $0.friendlyName, $0.formattedState) }
        }

        let inner = VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.displayTemplateText(card.title) ?? "Device Energy")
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

        if embedded {
            inner
        } else {
            HACardSurface {
                inner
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

    private func sumKWh(ids: [String], hours: Int) -> Double {
        ids.reduce(0) { acc, id in
            let pts = store.normalizedEnergyKWhSeries(for: id, hours: hours)
            return acc + pts.reduce(0) { $0 + max(0, $1.value) }
        }
    }

    private func bucketDictionary(
        ids: [String],
        hours: Int,
        unit: Calendar.Component,
        normalizeToKWh: Bool
    ) -> [Date: Double] {
        var totals: [Date: Double] = [:]
        let calendar = Calendar.current
        for id in ids {
            let points = normalizeToKWh
                ? store.normalizedEnergyKWhSeries(for: id, hours: hours)
                : store.energySeries(for: id, hours: hours)
            for pt in points {
                let b = calendar.dateInterval(of: unit, for: pt.timestamp)?.start ?? pt.timestamp
                totals[b, default: 0] += max(0, pt.value)
            }
        }
        return totals
    }

    private func resourceUnit(for id: String?, fallback: String) -> String {
        guard let id, let unit = store.entity(for: id)?.unitOfMeasurement, !unit.isEmpty else {
            return fallback
        }
        return unit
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
