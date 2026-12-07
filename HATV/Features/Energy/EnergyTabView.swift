import Charts
import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native Home Assistant Energy Dashboard (`hui-energy-strategy`) for Apple TV:
/// - Period switcher (`Today`, `7 Days`, `30 Days`) + Live Instantaneous Power badge
/// - Home Assistant 4-Node Energy Distribution Flow (`Solar` → `Home` ← `Grid` + `Battery`)
/// - Self-Sufficiency & Self-Consumed Solar / Net Grid Circular Gauges
/// - Hourly/Daily Stacked Energy Usage Bar Chart (`Grid` + `Self-Consumed Solar` vs negative `Returned`)
/// - Solar Production, Gas & Water Consumption, and Per-Device Energy Ranking (`energy-devices-graph`).
struct EnergyTabView: View {
    @Bindable var store: AppStore

    private struct BucketBar: Identifiable {
        let id: String
        let date: Date
        let label: String
        let value: Double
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

        let gridImported = sumKWhSeries(ids: prefs?.gridConsumptionIDs ?? [], hours: hours)
        let gridReturned = sumKWhSeries(ids: prefs?.gridReturnIDs ?? [], hours: hours)
        let solarProduced = sumKWhSeries(ids: prefs?.solarIDs ?? [], hours: hours)
        let batteryOut = sumKWhSeries(ids: prefs?.batteryFromIDs ?? [], hours: hours)
        let batteryIn = sumKWhSeries(ids: prefs?.batteryToIDs ?? [], hours: hours)
        let gasTotal = sumRawResourceSeries(ids: prefs?.gasIDs ?? [], hours: hours)
        let waterTotal = sumRawResourceSeries(ids: prefs?.waterIDs ?? [], hours: hours)

        let solarSelfConsumed = max(0, solarProduced - gridReturned)
        let netBatteryContribution = max(0, solarSelfConsumed + batteryOut - batteryIn)
        let totalHomeConsumed = max(0, gridImported + netBatteryContribution)
        let selfSufficiencyPct: Double = totalHomeConsumed > 0.01
            ? min(100, max(0, (netBatteryContribution / totalHomeConsumed) * 100.0))
            : 0
        let solarConsumedPct: Double = solarProduced > 0.01
            ? min(100, max(0, (solarSelfConsumed / solarProduced) * 100.0))
            : 0

        let liveWatts = netLiveGridOrHomeWatts
        let netEnergyCost: Double? = {
            guard let prefs else { return nil }
            let directCost = sumRawResourceSeries(ids: prefs.gridCostIDs + prefs.gasCostIDs + prefs.waterCostIDs, hours: hours)
            let directComp = sumRawResourceSeries(ids: prefs.gridCompensationIDs, hours: hours)
            if !prefs.gridCostIDs.isEmpty || !prefs.gasCostIDs.isEmpty || !prefs.waterCostIDs.isEmpty {
                return max(0, directCost - directComp)
            }
            // Fallback to configured unit tariff price * imported kWh
            if let firstGrid = prefs.gridConsumptionIDs.first {
                let unitPrice: Double? = prefs.energyPriceEntityIDs[firstGrid].flatMap { store.entity(for: $0)?.numericState }
                    ?? prefs.staticEnergyPrices[firstGrid]
                if let unitPrice, unitPrice > 0, gridImported > 0 {
                    return gridImported * unitPrice
                }
            }
            return nil
        }()
        let co2LowCarbonPct: Int? = {
            if let id = prefs?.co2SignalEntityID, let val = store.entity(for: id)?.numericState {
                return Int(min(100, max(0, 100.0 - val)).rounded())
            }
            return nil
        }()
        let hasAnyEnergyConfig = !(prefs?.allStatisticIDs.isEmpty ?? true)
        let hasAnyEnergySensors = store.entities.values.contains {
            $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "") && !$0.isUnavailable
        }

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

                        if let netEnergyCost, netEnergyCost > 0.005 {
                            let currency = prefs?.gridCostIDs.first.flatMap { store.entity(for: $0)?.unitOfMeasurement } ?? "$"
                            HATVStatusPill(
                                title: "\(netEnergyCost.formatted(.number.precision(.fractionLength(2)))) \(currency)",
                                symbolName: "banknote.fill",
                                tint: .haPrimary
                            )
                        }

                        if let co2LowCarbonPct {
                            HATVStatusPill(
                                title: "\(co2LowCarbonPct)% Low-CO₂",
                                symbolName: "leaf.fill",
                                tint: .haSuccess
                            )
                        }

                        Spacer()

                        ForEach([(24, "Today"), (168, "7 Days"), (720, "30 Days")], id: \.0) { option in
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
                        .accessibilityLabel("Refresh Energy Statistics")
                    }
                    .padding(.top, 8)
                    .focusSection()

                    if !hasAnyEnergyConfig && !hasAnyEnergySensors && !store.isLoadingEnergy {
                        HATVEmptyStateView(
                            symbolName: "bolt.slash.fill",
                            title: "Energy Dashboard Not Configured",
                            message: "Configure Grid, Solar, Battery, Gas, Water, or Device energy sources in Home Assistant → Settings → Dashboards → Energy to view real-time distribution and usage charts.",
                            actionTitle: "Refresh",
                            action: {
                                Task { await store.loadEnergyIfNeeded(hours: hours, force: true) }
                            }
                        )
                    } else {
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
                            .haFocusableReadingSurface()

                            energyGaugesColumn(
                                gridIn: gridImported,
                                gridOut: gridReturned,
                                solar: solarProduced,
                                selfSufficiencyPct: selfSufficiencyPct,
                                solarConsumedPct: solarConsumedPct
                            )
                            .frame(width: 480)
                        }
                        .focusSection()

                        // Row 2: Main Electricity Usage Graph (`hui-energy-usage-graph-card`)
                        electricityUsageChart(hours: hours, bucketUnit: unitUnit)
                            .haFocusableReadingSurface()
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
                                        normalizeToKWh: true,
                                        tint: .haActiveAmber,
                                        hours: hours,
                                        bucketUnit: unitUnit
                                    )
                                    .haFocusableReadingSurface()
                                }
                                if hasGas {
                                    singleResourceChartCard(
                                        title: "Gas Consumption",
                                        icon: "flame.fill",
                                        ids: prefs?.gasIDs ?? [],
                                        total: gasTotal,
                                        unit: resourceUnit(for: prefs?.gasIDs.first, fallback: "m³"),
                                        normalizeToKWh: false,
                                        tint: .haClimateHeat,
                                        hours: hours,
                                        bucketUnit: unitUnit
                                    )
                                    .haFocusableReadingSurface()
                                }
                                if hasWater {
                                    singleResourceChartCard(
                                        title: "Water Consumption",
                                        icon: "drop.fill",
                                        ids: prefs?.waterIDs ?? [],
                                        total: waterTotal,
                                        unit: resourceUnit(for: prefs?.waterIDs.first, fallback: "L"),
                                        normalizeToKWh: false,
                                        tint: .haInfo,
                                        hours: hours,
                                        bucketUnit: unitUnit
                                    )
                                    .haFocusableReadingSurface()
                                }
                            }
                            .focusSection()
                        }

                        // Row 4: Individual Devices Energy Ranking (`hui-energy-devices-graph-card`)
                        devicesRankingSection(hours: hours)
                            .focusSection()
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .background {
                HATVAppBackgroundView(store: store)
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
                        .accessibilityHidden(true)
                    }

                    HStack(spacing: 18) {
                        flowNode(
                            title: "Grid",
                            symbol: "bolt.horizontal.circle.fill",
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
                        .accessibilityHidden(true)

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
                            .accessibilityHidden(true)

                        flowNode(
                            title: "Battery",
                            symbol: "battery.100percent.bolt",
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
                    .frame(width: 84, height: 84)
                Circle()
                    .strokeBorder(tint, lineWidth: 2.5)
                    .frame(width: 84, height: 84)
                VStack(spacing: 2) {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(primaryValue)
                        .font(HATypography.overline.monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 6)
            }
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(HATypography.overline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(minWidth: 148)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(primaryValue), \(subtitle)")
    }

    // MARK: - 2. Gauges Column

    private func energyGaugesColumn(
        gridIn: Double,
        gridOut: Double,
        solar: Double,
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
            .haFocusableReadingSurface()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Self-Sufficiency: \(Int(selfSufficiencyPct.rounded())) percent")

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
            .haFocusableReadingSurface()
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                solar > 0.01
                    ? "Self-Consumed Solar: \(Int(solarConsumedPct.rounded())) percent"
                    : "Net Grid Balance: \(formatKWh(gridIn - gridOut)) kilowatt hours"
            )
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
                .font(HATypography.callout.monospacedDigit())
                .foregroundStyle(.primary)
        }
        .frame(width: 86, height: 86)
    }

    // MARK: - 3. Electricity Usage Bar Chart (`hui-energy-usage-graph-card`)

    private func electricityUsageChart(hours: Int, bucketUnit: Calendar.Component) -> some View {
        let prefs = store.energyPrefs
        let gridBuckets = bucketDictionary(ids: prefs?.gridConsumptionIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)
        let solarBuckets = bucketDictionary(ids: prefs?.solarIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)
        let returnBuckets = bucketDictionary(ids: prefs?.gridReturnIDs ?? [], hours: hours, unit: bucketUnit, normalizeToKWh: true)

        let allDates = Set(gridBuckets.keys).union(solarBuckets.keys).union(returnBuckets.keys).sorted()
        var allBars: [BucketBar] = []
        for date in allDates {
            let gVal = gridBuckets[date] ?? 0
            let sVal = solarBuckets[date] ?? 0
            let rVal = returnBuckets[date] ?? 0
            // Match Home Assistant `hui-energy-usage-graph-card`: stack Grid + Self-Consumed Solar positively, Returned negatively
            let selfConsumedSolar = max(0, sVal - rVal)
            if gVal > 0 {
                allBars.append(BucketBar(id: "grid-\(date.timeIntervalSince1970)", date: date, label: "Grid", value: gVal, color: .haPrimary))
            }
            if selfConsumedSolar > 0 {
                allBars.append(BucketBar(id: "solar-\(date.timeIntervalSince1970)", date: date, label: "Self-Consumed Solar", value: selfConsumedSolar, color: .haActiveAmber))
            }
            if rVal > 0 {
                allBars.append(BucketBar(id: "ret-\(date.timeIntervalSince1970)", date: date, label: "Returned", value: -rVal, color: .haMediaPurple))
            }
        }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Energy Usage", systemImage: "chart.bar.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    legendDot("Grid", color: .haPrimary)
                    if !solarBuckets.isEmpty {
                        legendDot("Solar Used", color: .haActiveAmber)
                    }
                    if !returnBuckets.isEmpty {
                        legendDot("Returned", color: .haMediaPurple)
                    }
                }

                if !allBars.isEmpty {
                    Chart(allBars) { bar in
                        BarMark(
                            x: .value("Time", bar.date, unit: bucketUnit),
                            y: .value("kWh", bar.value)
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
                    Text("No recorder statistics returned yet for this period — see individual energy sensors below.")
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
        normalizeToKWh: Bool,
        tint: Color,
        hours: Int,
        bucketUnit: Calendar.Component
    ) -> some View {
        let dict = bucketDictionary(ids: ids, hours: hours, unit: bucketUnit, normalizeToKWh: normalizeToKWh)
        let bars = dict.keys.sorted().map { date in
            BucketBar(
                id: "\(title)-\(date.timeIntervalSince1970)",
                date: date,
                label: title,
                value: dict[date] ?? 0,
                color: tint
            )
        }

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
                            y: .value(unit, bar.value)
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
                    let val = sumKWhSeries(ids: [dev.statConsumption], hours: hours)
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

            // Fallback: auto-discovered `energy` sensors ONLY (never mix instantaneous Watts or lifetime odometer states)
            return store.entities.values
                .filter { $0.domain == .sensor && $0.deviceClass == "energy" && !$0.isUnavailable && store.isPrimaryVisibleEntity($0.entityID) }
                .compactMap { snap -> DeviceUsageItem? in
                    let statSum = sumKWhSeries(ids: [snap.entityID], hours: hours)
                    guard statSum > 0 else { return nil }
                    return DeviceUsageItem(id: snap.entityID, name: snap.friendlyName, kWh: statSum, entityID: snap.entityID)
                }
                .sorted { $0.kWh > $1.kWh }
        }()

        let maxVal = max(0.01, items.first?.kWh ?? 1.0)

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Individual Devices Energy", systemImage: "bolt.horizontal.circle.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(items.count) tracked")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }

                if items.isEmpty {
                    Text("Add per-device energy sensors in Home Assistant Settings → Dashboards → Energy to rank device consumption in kWh.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 8) {
                        ForEach(items.prefix(12)) { item in
                            if let entityID = item.entityID {
                                Button {
                                    store.moreInfoPresentation = .init(entityID: entityID)
                                } label: {
                                    deviceRankingRowContent(item: item, maxVal: maxVal)
                                }
                                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary, cornerRadius: 10, fillOpacity: 0.01))
                                .contextMenu {
                                    Button {
                                        store.moreInfoPresentation = .init(entityID: entityID)
                                    } label: {
                                        Label("More Info & History", systemImage: "chart.xyaxis.line")
                                    }
                                }
                            } else {
                                deviceRankingRowContent(item: item, maxVal: maxVal)
                                    .haFocusableReadingSurface(cornerRadius: 10)
                            }
                        }
                    }
                }
            }
        }
    }

    private func deviceRankingRowContent(item: DeviceUsageItem, maxVal: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(item.name)
                    .font(HATypography.tilePrimary)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Spacer()
                Text("\(formatKWh(item.kWh)) kWh")
                    .font(HATypography.captionBold.monospacedDigit())
                    .foregroundStyle(Color.haPrimary)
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

    // MARK: - Math Helpers

    /// Prefers main grid/home power sensor if identifiable, otherwise sums non-diagnostic device power sensors without double-counting whole-home meters.
    private var netLiveGridOrHomeWatts: Double? {
        let powerSensors = store.entities.values.filter {
            $0.domain == .sensor
                && $0.deviceClass == "power"
                && !$0.isUnavailable
                && $0.numericState != nil
                && store.isPrimaryVisibleEntity($0.entityID)
        }
        guard !powerSensors.isEmpty else { return nil }

        // If user has a whole-home / grid power meter, prefer it over summing both main + branch circuits
        let wholeHomeCandidates = powerSensors.filter { sensor in
            let lower = (sensor.entityID + " " + sensor.friendlyName).lowercased()
            return lower.contains("grid") || lower.contains("total_power") || lower.contains("home_power") || lower.contains("house_power") || lower.contains("main_power")
        }
        if let primaryMeter = wholeHomeCandidates.first, let val = primaryMeter.numericState {
            return val * AppStore.powerToWattsMultiplier(unit: primaryMeter.unitOfMeasurement)
        }

        return powerSensors.reduce(0.0) { acc, sensor in
            guard let val = sensor.numericState else { return acc }
            return acc + (val * AppStore.powerToWattsMultiplier(unit: sensor.unitOfMeasurement))
        }
    }

    private func sumKWhSeries(ids: [String], hours: Int) -> Double {
        ids.reduce(0.0) { total, id in
            let pts = store.normalizedEnergyKWhSeries(for: id, hours: hours)
            return total + pts.reduce(0.0) { $0 + max(0, $1.value) }
        }
    }

    private func sumRawResourceSeries(ids: [String], hours: Int) -> Double {
        ids.reduce(0.0) { total, id in
            let pts = store.energySeries(for: id, hours: hours)
            return total + pts.reduce(0.0) { $0 + max(0, $1.value) }
        }
    }

    private func bucketDictionary(
        ids: [String],
        hours: Int,
        unit: Calendar.Component,
        normalizeToKWh: Bool
    ) -> [Date: Double] {
        var buckets: [Date: Double] = [:]
        let cal = Calendar.current
        for id in ids {
            let pts = normalizeToKWh
                ? store.normalizedEnergyKWhSeries(for: id, hours: hours)
                : store.energySeries(for: id, hours: hours)
            for pt in pts {
                let keyDate = cal.dateInterval(of: unit, for: pt.timestamp)?.start ?? pt.timestamp
                buckets[keyDate, default: 0] += max(0, pt.value)
            }
        }
        return buckets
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
        case 24: return "Today · Since midnight"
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
