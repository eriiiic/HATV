import Charts
import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native Home Assistant Energy Dashboard (`hui-energy-strategy`) for Apple TV:
/// - Period switcher (`Today 24h`, `7 Days`, `30 Days`) + Live Instantaneous Power badge
/// - Home Assistant 4-Node Energy Distribution Flow (`Solar` → `Home` ← `Grid` + `Battery`)
/// - Self-Sufficiency & Grid Return Circular Gauges
/// - Hourly/Daily Stacked Energy Usage Bar Chart (`Grid` + `Solar` vs negative `Returned`)
/// - Solar Production, Gas & Water Consumption, and Per-Device Energy Ranking (`energy-devices-graph`).
struct EnergyTabView: View {
    @Bindable var store: AppStore

    private struct BucketBar: Identifiable {
        let id: String
        let date: Date
        let label: String
        let kWh: Double
        let color: Color
    }

    private struct DeviceUsageItem: Identifiable {
        let id: String
        let name: String
        let kWh: Double
        let entityID: String?
    }

    var body: some View {
        let hours = store.energyPeriodHours
        let prefs = store.energyPrefs
        let unitUnit: Calendar.Component = hours <= 48 ? .hour : .day

        let gridImported = sumSeries(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let gridReturned = sumSeries(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solarProduced = sumSeries(ids: prefs?.solarIDs ?? [], hours: hours)
        let batteryOut = sumSeries(ids: prefs?.batteryFromIDs ?? [], hours: hours)
        let batteryIn = sumSeries(ids: prefs?.batteryToIDs ?? [], hours: hours)
        let gasTotal = sumSeries(ids: prefs?.gasIDs ?? [], hours: hours)
        let waterTotal = sumSeries(ids: prefs?.waterIDs ?? [], hours: hours)

        let solarSelfConsumed = max(0, solarProduced - gridReturned)
        let totalHomeConsumed = max(0, gridImported + solarSelfConsumed + batteryOut - batteryIn)
        let selfSufficiencyPct: Double = totalHomeConsumed > 0.01
            ? min(100, max(0, ((solarSelfConsumed + batteryOut) / totalHomeConsumed) * 100.0))
            : 0
        let solarConsumedPct: Double = solarProduced > 0.01
            ? min(100, max(0, (solarSelfConsumed / solarProduced) * 100.0))
            : 0

        let liveWatts = totalLiveWatts

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Top Bar
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Energy")
                                .font(HATypography.pageTitle)
                            Text(periodSubtitle(hours: hours))
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let liveWatts {
                            HATVStatusPill(
                                title: formatWatts(liveWatts),
                                symbolName: "bolt.fill",
                                tint: .haActiveAmber
                            )
                        }

                        Spacer()

                        ForEach([(24, "Today (24h)"), (168, "7 Days"), (720, "30 Days")], id: \.0) { option in
                            Button(option.1) {
                                store.energyPeriodHours = option.0
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: hours == option.0, tint: .haPrimary))
                        }

                        Button {
                            Task {
                                await store.loadEnergyIfNeeded(hours: hours, force: true)
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Row 1: Energy Distribution Flow + Self-Sufficiency Gauges
                    HStack(alignment: .top, spacing: 16) {
                        energyDistributionFlowCard(
                            gridIn: gridImported,
                            gridOut: gridReturned,
                            solar: solarProduced,
                            home: totalHomeConsumed,
                            batteryOut: batteryOut,
                            batteryIn: batteryIn,
                            hasSolar: !(prefs?.solarIDs.isEmpty ?? true) || solarProduced > 0,
                            hasBattery: !(prefs?.batteryFromIDs.isEmpty ?? true) || !(prefs?.batteryToIDs.isEmpty ?? true)
                        )
                        .frame(maxWidth: .infinity)

                        energyGaugesColumn(
                            gridIn: gridImported,
                            gridOut: gridReturned,
                            solar: solarProduced,
                            home: totalHomeConsumed,
                            selfSufficiencyPct: selfSufficiencyPct,
                            solarConsumedPct: solarConsumedPct
                        )
                        .frame(width: 460)
                    }
                    .focusSection()

                    // Row 2: Main Electricity Usage Graph (`hui-energy-usage-graph-card`)
                    electricityUsageChart(hours: hours, bucketUnit: unitUnit)
                        .focusSection()

                    // Row 3: Solar + Gas + Water Breakdown (when configured)
                    let hasSolarGraph = !(prefs?.solarIDs.isEmpty ?? true)
                    let hasGas = !(prefs?.gasIDs.isEmpty ?? true)
                    let hasWater = !(prefs?.waterIDs.isEmpty ?? true)
                    if hasSolarGraph || hasGas || hasWater {
                        HStack(alignment: .top, spacing: 16) {
                            if hasSolarGraph {
                                singleResourceChartCard(
                                    title: "Solar Production",
                                    icon: "sun.max.fill",
                                    ids: prefs?.solarIDs ?? [],
                                    total: solarProduced,
                                    unit: "kWh",
                                    tint: .haActiveAmber,
                                    hours: hours,
                                    bucketUnit: unitUnit
                                )
                            }
                            if hasGas {
                                singleResourceChartCard(
                                    title: "Gas Consumption",
                                    icon: "flame.fill",
                                    ids: prefs?.gasIDs ?? [],
                                    total: gasTotal,
                                    unit: resourceUnit(for: prefs?.gasIDs.first, fallback: "m³"),
                                    tint: .haClimateHeat,
                                    hours: hours,
                                    bucketUnit: unitUnit
                                )
                            }
                            if hasWater {
                                singleResourceChartCard(
                                    title: "Water Consumption",
                                    icon: "drop.fill",
                                    ids: prefs?.waterIDs ?? [],
                                    total: waterTotal,
                                    unit: resourceUnit(for: prefs?.waterIDs.first, fallback: "L"),
                                    tint: .haInfo,
                                    hours: hours,
                                    bucketUnit: unitUnit
                                )
                            }
                        }
                        .focusSection()
                    }

                    // Row 4: Individual Devices Energy Ranking (`hui-energy-devices-graph-card`) & Live Power Sensors
                    devicesRankingSection(hours: hours)
                        .focusSection()
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .task(id: hours) {
                await store.loadEnergyIfNeeded(hours: hours)
            }
        }
    }

    // MARK: - 1. Home Assistant Energy Distribution Flow (`hui-energy-distribution-card`)

    private func energyDistributionFlowCard(
        gridIn: Double,
        gridOut: Double,
        solar: Double,
        home: Double,
        batteryOut: Double,
        batteryIn: Double,
        hasSolar: Bool,
        hasBattery: Bool
    ) -> some View {
        HACardSurface {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Energy Distribution", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(HATypography.cardTitle)
                    Spacer()
                    if store.isLoadingEnergy {
                        ProgressView()
                            .scaleEffect(0.7)
                    }
                }

                VStack(spacing: 14) {
                    if hasSolar {
                        flowNode(
                            title: "Solar",
                            symbol: "sun.max.fill",
                            primaryValue: "\(formatKWh(solar)) kWh",
                            subtitle: "Produced",
                            tint: .haActiveAmber
                        )

                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.left")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.haMediaPurple.opacity(gridOut > 0 ? 0.9 : 0.25))
                            Spacer().frame(width: 90)
                            Image(systemName: "arrow.down.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.haActiveAmber)
                        }
                    }

                    HStack(spacing: 18) {
                        flowNode(
                            title: "Grid",
                            symbol: "transmission.tower",
                            primaryValue: "\(formatKWh(gridIn)) kWh",
                            subtitle: gridOut > 0.01 ? "← \(formatKWh(gridOut)) kWh returned" : "Imported",
                            tint: .haPrimary
                        )

                        VStack(spacing: 4) {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.haPrimary)
                            if gridOut > 0.01 {
                                Image(systemName: "arrow.left")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.haMediaPurple)
                            }
                        }

                        flowNode(
                            title: "Home",
                            symbol: "house.fill",
                            primaryValue: "\(formatKWh(home)) kWh",
                            subtitle: "Consumed",
                            tint: .haAccent
                        )
                    }

                    if hasBattery {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.haSuccess)

                        flowNode(
                            title: "Battery",
                            symbol: "battery.100.bolt",
                            primaryValue: "\(formatKWh(batteryOut)) kWh",
                            subtitle: "Charged \(formatKWh(batteryIn)) kWh",
                            tint: .haSuccess
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
        }
    }

    private func flowNode(
        title: String,
        symbol: String,
        primaryValue: String,
        subtitle: String,
        tint: Color
    ) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                    .frame(width: 78, height: 78)
                Circle()
                    .strokeBorder(tint, lineWidth: 2.5)
                    .frame(width: 78, height: 78)
                VStack(spacing: 2) {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(primaryValue)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 4)
            }
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(HATypography.overline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(minWidth: 140)
    }

    // MARK: - 2. Gauges Column

    private func energyGaugesColumn(
        gridIn: Double,
        gridOut: Double,
        solar: Double,
        home: Double,
        selfSufficiencyPct: Double,
        solarConsumedPct: Double
    ) -> some View {
        VStack(spacing: 14) {
            HACardSurface {
                HStack(spacing: 18) {
                    miniArcGauge(
                        valueText: "\(Int(selfSufficiencyPct.rounded()))%",
                        progress: selfSufficiencyPct / 100.0,
                        tint: .haSuccess
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Self-Sufficiency")
                            .font(HATypography.cardTitle)
                        Text("Share of home electricity covered by solar & battery")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }

            HACardSurface {
                HStack(spacing: 18) {
                    let netGrid = gridIn - gridOut
                    let ratio = (gridIn + gridOut) > 0.01 ? (gridOut / (gridIn + gridOut)) : 0
                    miniArcGauge(
                        valueText: solar > 0.01 ? "\(Int(solarConsumedPct.rounded()))%" : "\(formatKWh(netGrid))",
                        progress: solar > 0.01 ? (solarConsumedPct / 100.0) : min(1, max(0, 1.0 - ratio)),
                        tint: solar > 0.01 ? .haActiveAmber : .haPrimary
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(solar > 0.01 ? "Self-Consumed Solar" : "Net Grid Balance")
                            .font(HATypography.cardTitle)
                        Text("Grid In: \(formatKWh(gridIn)) kWh · Returned: \(formatKWh(gridOut)) kWh")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func miniArcGauge(valueText: String, progress: Double, tint: Color) -> some View {
        ZStack {
            Circle()
                .trim(from: 0.15, to: 0.85)
                .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(90))
            Circle()
                .trim(from: 0.15, to: 0.15 + 0.70 * min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(90))
            Text(valueText)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
        }
        .frame(width: 82, height: 82)
    }

    // MARK: - 3. Electricity Usage Bar Chart (`hui-energy-usage-graph-card`)

    private func electricityUsageChart(hours: Int, bucketUnit: Calendar.Component) -> some View {
        let prefs = store.energyPrefs
        let gridBars = bucketSeries(
            ids: prefs?.gridConsumptionIDs ?? [],
            label: "Grid Imported",
            color: .haPrimary,
            hours: hours,
            unit: bucketUnit,
            negate: false
        )
        let solarBars = bucketSeries(
            ids: prefs?.solarIDs ?? [],
            label: "Solar",
            color: .haActiveAmber,
            hours: hours,
            unit: bucketUnit,
            negate: false
        )
        let returnBars = bucketSeries(
            ids: prefs?.gridReturnIDs ?? [],
            label: "Returned to Grid",
            color: .haMediaPurple,
            hours: hours,
            unit: bucketUnit,
            negate: true
        )
        let allBars = gridBars + solarBars + returnBars

        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Energy Usage", systemImage: "chart.bar.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    legendDot("Grid", color: .haPrimary)
                    if !solarBars.isEmpty {
                        legendDot("Solar", color: .haActiveAmber)
                    }
                    if !returnBars.isEmpty {
                        legendDot("Returned", color: .haMediaPurple)
                    }
                }

                if !allBars.isEmpty {
                    Chart(allBars) { bar in
                        BarMark(
                            x: .value("Time", bar.date, unit: bucketUnit),
                            y: .value("kWh", bar.kWh)
                        )
                        .foregroundStyle(bar.color)
                        .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            if bucketUnit == .hour {
                                AxisValueLabel(format: .dateTime.hour())
                                    .font(HATypography.overline)
                                    .foregroundStyle(.secondary)
                            } else {
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                                    .font(HATypography.overline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel()
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 210)
                } else {
                    Text("No recorder statistics returned yet for this period — see individual energy & power sensors below.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 80, alignment: .leading)
                }
            }
        }
    }

    private func singleResourceChartCard(
        title: String,
        icon: String,
        ids: [String],
        total: Double,
        unit: String,
        tint: Color,
        hours: Int,
        bucketUnit: Calendar.Component
    ) -> some View {
        let bars = bucketSeries(ids: ids, label: title, color: tint, hours: hours, unit: bucketUnit, negate: false)

        return HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(formatKWh(total)) \(unit)")
                        .font(HATypography.callout.monospacedDigit())
                        .foregroundStyle(tint)
                }

                if !bars.isEmpty {
                    Chart(bars) { bar in
                        BarMark(
                            x: .value("Time", bar.date, unit: bucketUnit),
                            y: .value(unit, bar.kWh)
                        )
                        .foregroundStyle(tint)
                        .cornerRadius(3)
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 130)
                } else {
                    Text("0 \(unit)")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 80)
                }
            }
        }
    }

    // MARK: - 4. Individual Devices Energy Ranking (`hui-energy-devices-graph-card`)

    @ViewBuilder
    private func devicesRankingSection(hours: Int) -> some View {
        let configured = store.energyPrefs?.deviceConsumption ?? []
        let items: [DeviceUsageItem] = {
            if !configured.isEmpty {
                return configured.map { dev in
                    let val = sumSeries(ids: [dev.statConsumption], hours: hours)
                    let friendly = dev.name ?? store.entity(for: dev.statConsumption)?.friendlyName ?? dev.statConsumption
                    return DeviceUsageItem(
                        id: dev.statConsumption,
                        name: friendly,
                        kWh: val,
                        entityID: store.entity(for: dev.statConsumption) != nil ? dev.statConsumption : nil
                    )
                }
                .sorted { $0.kWh > $1.kWh }
            }

            // Fallback: auto-discovered energy & power sensors in Home Assistant
            return store.entities.values
                .filter { $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "") && !$0.isUnavailable }
                .compactMap { snap -> DeviceUsageItem? in
                    let statSum = sumSeries(ids: [snap.entityID], hours: hours)
                    let val = statSum > 0 ? statSum : (snap.numericState ?? 0)
                    guard val >= 0 else { return nil }
                    return DeviceUsageItem(id: snap.entityID, name: snap.friendlyName, kWh: val, entityID: snap.entityID)
                }
                .sorted { $0.kWh > $1.kWh }
        }()

        let maxVal = max(0.01, items.first?.kWh ?? 1.0)

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Individual Devices & Energy Sensors", systemImage: "bolt.horizontal.circle.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(items.count) tracked")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }

                if items.isEmpty {
                    Text("Add energy or power sensors in Home Assistant Settings → Dashboards → Energy to rank per-device usage.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 8) {
                        ForEach(items.prefix(12)) { item in
                            let unitLabel = item.entityID.flatMap { store.entity(for: $0)?.unitOfMeasurement } ?? "kWh"
                            Button {
                                if let entityID = item.entityID {
                                    store.moreInfoPresentation = .init(entityID: entityID)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(item.name)
                                            .font(HATypography.tilePrimary)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(formatKWh(item.kWh)) \(unitLabel)")
                                            .font(HATypography.captionBold.monospacedDigit())
                                            .foregroundStyle(.haPrimary)
                                    }

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.07))
                                            Capsule()
                                                .fill(Color.haPrimary)
                                                .frame(width: max(6, geo.size.width * CGFloat(min(1, item.kWh / maxVal))))
                                        }
                                    }
                                    .frame(height: 8)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary, cornerRadius: 10, fillOpacity: 0.01))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Math Helpers

    private var totalLiveWatts: Double? {
        let powerSensors = store.entities.values.filter {
            $0.domain == .sensor && $0.deviceClass == "power" && !$0.isUnavailable && $0.numericState != nil
        }
        guard !powerSensors.isEmpty else { return nil }
        var watts = 0.0
        for s in powerSensors {
            guard let v = s.numericState else { continue }
            if s.unitOfMeasurement?.lowercased() == "kw" {
                watts += v * 1000.0
            } else {
                watts += v
            }
        }
        return watts
    }

    private func sumSeries(ids: [String], hours: Int) -> Double {
        var total = 0.0
        for id in ids {
            let pts = store.energySeries(for: id, hours: hours)
            guard !pts.isEmpty else { continue }
            let isMonotonicCumulative = pts.count >= 2
                && zip(pts, pts.dropFirst()).allSatisfy { $1.value >= $0.value - 0.001 }
                && (pts.last?.value ?? 0) > (pts.first?.value ?? 0) * 1.5
                && (pts.first?.value ?? 0) > 50
            if isMonotonicCumulative, let first = pts.first, let last = pts.last {
                total += max(0, last.value - first.value)
            } else {
                total += pts.reduce(0) { $0 + max(0, $1.value) }
            }
        }
        return total
    }

    private func bucketSeries(
        ids: [String],
        label: String,
        color: Color,
        hours: Int,
        unit: Calendar.Component,
        negate: Bool
    ) -> [BucketBar] {
        var buckets: [Date: Double] = [:]
        let cal = Calendar.current
        for id in ids {
            let pts = store.energySeries(for: id, hours: hours)
            guard !pts.isEmpty else { continue }
            let isMonotonicCumulative = pts.count >= 2
                && zip(pts, pts.dropFirst()).allSatisfy { $1.value >= $0.value - 0.001 }
                && (pts.last?.value ?? 0) > (pts.first?.value ?? 0) * 1.5
                && (pts.first?.value ?? 0) > 50
            if isMonotonicCumulative {
                for (prev, curr) in zip(pts, pts.dropFirst()) {
                    let keyDate = cal.dateInterval(of: unit, for: curr.timestamp)?.start ?? curr.timestamp
                    buckets[keyDate, default: 0] += max(0, curr.value - prev.value)
                }
            } else {
                for pt in pts {
                    let keyDate = cal.dateInterval(of: unit, for: pt.timestamp)?.start ?? pt.timestamp
                    buckets[keyDate, default: 0] += max(0, pt.value)
                }
            }
        }

        return buckets.keys.sorted().map { date in
            let raw = buckets[date] ?? 0
            return BucketBar(
                id: "\(label)-\(date.timeIntervalSince1970)",
                date: date,
                label: label,
                kWh: negate ? -raw : raw,
                color: color
            )
        }
    }

    private func resourceUnit(for id: String?, fallback: String) -> String {
        guard let id, let unit = store.entity(for: id)?.unitOfMeasurement, !unit.isEmpty else {
            return fallback
        }
        return unit
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
                .font(HATypography.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func periodSubtitle(hours: Int) -> String {
        switch hours {
        case 24: return "Today · Last 24 hours"
        case 168: return "Last 7 days"
        default: return "Last 30 days"
        }
    }

    private func formatKWh(_ val: Double) -> String {
        val.formatted(.number.precision(.fractionLength(0...1)))
    }

    private func formatWatts(_ watts: Double) -> String {
        if abs(watts) >= 1000 {
            return "\((watts / 1000.0).formatted(.number.precision(.fractionLength(0...2)))) kW live"
        }
        return "\(Int(watts.rounded())) W live"
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EnergyTabView(store: AppStore())
    }
}
