import Charts
import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native Home Assistant Energy Dashboard (`hui-energy-strategy`) for Apple TV:
/// - Period switcher (`Today`, `7 Days`, `30 Days`, `Year`) + 4-Card Hero KPI Strip
/// - Animated Liquid Glass Energy Distribution Flow (`Solar` → `Home` ← `Grid` + `Battery`)
/// - Self-Sufficiency & Self-Consumed Solar / Net Grid Circular Gauges
/// - Hourly/Daily/Monthly Stacked Energy Usage Chart with Peak badge & Average RuleMark
/// - Solar Production, Gas & Water Consumption, Live Power Consumers ("Drawing Right Now"),
///   Individual Devices Energy Ranking, and Sources Breakdown Table.
struct EnergyTabView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

    private struct LivePowerItem: Identifiable {
        let id: String
        let name: String
        let watts: Double
        let entityID: String
    }

    private struct EnergySourceRow: Identifiable {
        let id: String
        let category: String
        let name: String
        let symbol: String
        let tint: Color
        let valueText: String
        let entityID: String?
    }

    var body: some View {
        let hours = store.energyPeriodHours
        let prefs = store.energyPrefs
        let unitUnit: Calendar.Component = hours <= 48 ? .hour : (hours > 720 ? .month : .day)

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
        let liveConsumers = activeLivePowerConsumers
        let currency = Self.currencySymbol(
            costSensorUnit: prefs?.gridCostIDs.first.flatMap { store.entity(for: $0)?.unitOfMeasurement },
            configCurrency: store.instanceConfig?.currency
        )
        let netEnergyCost: Double? = {
            guard let prefs else { return nil }
            let directCost = sumRawResourceSeries(ids: prefs.gridCostIDs + prefs.gasCostIDs + prefs.waterCostIDs, hours: hours)
            let directComp = sumRawResourceSeries(ids: prefs.gridCompensationIDs, hours: hours)
            if !prefs.gridCostIDs.isEmpty || !prefs.gasCostIDs.isEmpty || !prefs.waterCostIDs.isEmpty {
                return max(0, directCost - directComp)
            }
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
        let hasSolar = !(prefs?.solarIDs.isEmpty ?? true) || solarProduced > 0
        let hasBattery = !(prefs?.batteryFromIDs.isEmpty ?? true) || !(prefs?.batteryToIDs.isEmpty ?? true)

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

                        if store.isLoadingEnergy {
                            ProgressView()
                                .scaleEffect(0.75)
                        }

                        Spacer()

                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                ForEach([(24, "Today"), (168, "7 Days"), (720, "30 Days"), (8760, "Year")], id: \.0) { option in
                                    Button(option.1) {
                                        store.energyPeriodHours = option.0
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: hours == option.0, tint: .haPrimary, minHeight: 58))
                                }

                                Button {
                                    Task {
                                        await store.loadEnergyIfNeeded(hours: hours, force: true)
                                    }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 58))
                                .accessibilityLabel("Refresh Energy Statistics")
                            }
                        }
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
                        // Row 0: 4-Card Hero KPI Summary Strip
                        energyKPIStrip(
                            liveWatts: liveWatts,
                            activePowerCount: liveConsumers.count,
                            homeKWh: totalHomeConsumed,
                            gridIn: gridImported,
                            gridOut: gridReturned,
                            solarKWh: solarProduced,
                            selfSufficiencyPct: selfSufficiencyPct,
                            hasSolarOrBattery: hasSolar || hasBattery,
                            netEnergyCost: netEnergyCost,
                            currency: currency,
                            co2LowCarbonPct: co2LowCarbonPct,
                            hours: hours
                        )
                        .focusSection()

                        // Row 1: Animated Energy Distribution Flow + Self-Sufficiency Gauges
                        HStack(alignment: .top, spacing: 16) {
                            energyDistributionFlowCard(
                                gridIn: gridImported,
                                gridOut: gridReturned,
                                solar: solarProduced,
                                home: totalHomeConsumed,
                                batteryOut: batteryOut,
                                batteryIn: batteryIn,
                                liveWatts: liveWatts,
                                hasSolar: hasSolar,
                                hasBattery: hasBattery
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

                        // Row 4: Live Power Consumers + Individual Devices Energy Ranking
                        if !liveConsumers.isEmpty {
                            HStack(alignment: .top, spacing: 16) {
                                livePowerConsumersCard(consumers: liveConsumers)
                                    .frame(maxWidth: .infinity)
                                devicesRankingSection(hours: hours, totalHomeKWh: totalHomeConsumed)
                                    .frame(maxWidth: .infinity)
                            }
                            .focusSection()
                        } else {
                            devicesRankingSection(hours: hours, totalHomeKWh: totalHomeConsumed)
                                .focusSection()
                        }

                        // Row 5: Energy Sources Breakdown Table (`hui-energy-sources-table`)
                        let sourceRows = buildEnergySourceRows(prefs: prefs, hours: hours)
                        if !sourceRows.isEmpty {
                            sourcesBreakdownSection(rows: sourceRows)
                                .focusSection()
                        }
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

    // MARK: - 0. Hero KPI Summary Strip

    private func energyKPIStrip(
        liveWatts: Double?,
        activePowerCount: Int,
        homeKWh: Double,
        gridIn: Double,
        gridOut: Double,
        solarKWh: Double,
        selfSufficiencyPct: Double,
        hasSolarOrBattery: Bool,
        netEnergyCost: Double?,
        currency: String,
        co2LowCarbonPct: Int?,
        hours: Int
    ) -> some View {
        let daysDivisor: Double = hours <= 24 ? 1 : (hours <= 168 ? 7 : (hours <= 720 ? 30 : 365))
        let dailyAvg = homeKWh / max(1, daysDivisor)

        return HStack(spacing: 14) {
            kpiCard(
                title: "LIVE POWER",
                value: liveWatts.map(formatWattsCompact) ?? "—",
                subtitle: activePowerCount > 0 ? "\(activePowerCount) device\(activePowerCount == 1 ? "" : "s") drawing" : "No live watt meter",
                symbol: "bolt.fill",
                tint: .haActiveAmber
            )

            kpiCard(
                title: "HOME CONSUMED",
                value: "\(formatKWh(homeKWh)) kWh",
                subtitle: hours > 24 ? "Avg \(formatKWh(dailyAvg)) kWh / day" : "Since midnight",
                symbol: "house.fill",
                tint: .haAccent
            )

            kpiCard(
                title: hasSolarOrBattery ? "SELF-SUFFICIENCY" : "NET GRID",
                value: hasSolarOrBattery ? "\(Int(selfSufficiencyPct.rounded()))%" : "\(formatKWh(gridIn - gridOut)) kWh",
                subtitle: solarKWh > 0.01 ? "Solar: \(formatKWh(solarKWh)) kWh" : "Imported: \(formatKWh(gridIn)) kWh",
                symbol: hasSolarOrBattery ? "sun.max.fill" : "bolt.horizontal.circle.fill",
                tint: hasSolarOrBattery ? .haSuccess : .haPrimary
            )

            kpiCard(
                title: netEnergyCost != nil ? "EST. COST" : (co2LowCarbonPct != nil ? "LOW-CARBON" : "GRID RETURNED"),
                value: {
                    if let cost = netEnergyCost {
                        return "\(cost.formatted(.number.precision(.fractionLength(2)))) \(currency)"
                    }
                    if let pct = co2LowCarbonPct {
                        return "\(pct)%"
                    }
                    return "\(formatKWh(gridOut)) kWh"
                }(),
                subtitle: {
                    if let pct = co2LowCarbonPct, netEnergyCost != nil {
                        return "\(pct)% Low-CO₂ grid mix"
                    }
                    return netEnergyCost != nil ? periodSubtitle(hours: hours) : "Exported to grid"
                }(),
                symbol: netEnergyCost != nil ? "banknote.fill" : (co2LowCarbonPct != nil ? "leaf.fill" : "arrow.up.right.circle.fill"),
                tint: co2LowCarbonPct != nil ? .haSuccess : .haMediaPurple
            )
        }
    }

    private func kpiCard(
        title: String,
        value: String,
        subtitle: String,
        symbol: String,
        tint: Color
    ) -> some View {
        HACardSurface(tint: tint, cornerRadius: 18, padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(tint)
                    Text(title)
                        .font(HATypography.overline)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                Text(value)
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(subtitle)
                    .font(HATypography.caption)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .haFocusableReadingSurface(cornerRadius: 18)
    }

    // MARK: - 1. Animated Home Assistant Energy Distribution Flow (`hui-energy-distribution-card`)

    private func energyDistributionFlowCard(
        gridIn: Double,
        gridOut: Double,
        solar: Double,
        home: Double,
        batteryOut: Double,
        batteryIn: Double,
        liveWatts: Double?,
        hasSolar: Bool,
        hasBattery: Bool
    ) -> some View {
        HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Energy Distribution Flow", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(HATypography.cardTitle)
                    Spacer()
                    if let liveWatts {
                        HATVStatusPill(title: formatWatts(liveWatts), symbolName: "bolt.fill", tint: .haActiveAmber)
                    }
                }

                ZStack {
                    // Animated directional flow conduits behind nodes (paused when Reduce Motion is enabled or all flows are zero)
                    let hasActiveFlow = gridIn > 0.01 || gridOut > 0.01 || solar > 0.01 || batteryOut > 0.01 || batteryIn > 0.01
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !hasActiveFlow)) { timeline in
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.0) / 2.0
                        Canvas { context, size in
                            let cx = size.width / 2
                            let midY = size.height / 2
                            let leftX = max(90, cx - 185)
                            let rightX = min(size.width - 90, cx + 185)
                            let topY: CGFloat = 62
                            let botY: CGFloat = size.height - 62

                            func drawFlow(from start: CGPoint, to end: CGPoint, color: Color, active: Bool) {
                                var path = Path()
                                path.move(to: start)
                                let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
                                path.addQuadCurve(to: end, control: mid)
                                context.stroke(
                                    path,
                                    with: .color(color.opacity(active ? 0.45 : 0.14)),
                                    style: StrokeStyle(lineWidth: active ? 4 : 2, lineCap: .round, dash: active ? [] : [5, 5])
                                )
                                guard active else { return }
                                // Two animated glowing energy pulses moving along the conduit
                                for offset in [0.0, 0.5] {
                                    let t = CGFloat((phase + offset).truncatingRemainder(dividingBy: 1.0))
                                    let px = start.x + (end.x - start.x) * t
                                    let py = start.y + (end.y - start.y) * t
                                    let dotRect = CGRect(x: px - 5, y: py - 5, width: 10, height: 10)
                                    context.fill(Path(ellipseIn: dotRect), with: .color(color))
                                }
                            }

                            // Grid -> Home
                            drawFlow(from: CGPoint(x: leftX + 46, y: midY), to: CGPoint(x: rightX - 46, y: midY), color: .haPrimary, active: gridIn > 0.01)
                            // Home -> Grid (return)
                            if gridOut > 0.01 {
                                drawFlow(from: CGPoint(x: rightX - 46, y: midY + 14), to: CGPoint(x: leftX + 46, y: midY + 14), color: .haMediaPurple, active: true)
                            }
                            // Solar -> Home & Solar -> Grid
                            if hasSolar {
                                drawFlow(from: CGPoint(x: cx + 22, y: topY + 38), to: CGPoint(x: rightX - 24, y: midY - 38), color: .haActiveAmber, active: solar > 0.01)
                                if gridOut > 0.01 {
                                    drawFlow(from: CGPoint(x: cx - 22, y: topY + 38), to: CGPoint(x: leftX + 24, y: midY - 38), color: .haMediaPurple, active: true)
                                }
                            }
                            // Battery <-> Home
                            if hasBattery {
                                drawFlow(from: CGPoint(x: cx + 20, y: botY - 38), to: CGPoint(x: rightX - 24, y: midY + 38), color: .haSuccess, active: batteryOut > 0.01 || batteryIn > 0.01)
                            }
                        }
                    }
                    .allowsHitTesting(false)

                    VStack(spacing: 18) {
                        if hasSolar {
                            flowNode(
                                title: "Solar",
                                symbol: "sun.max.fill",
                                primaryValue: "\(formatKWh(solar)) kWh",
                                subtitle: "Produced",
                                tint: .haActiveAmber
                            )
                        }

                        HStack(spacing: 120) {
                            flowNode(
                                title: "Grid",
                                symbol: "bolt.horizontal.circle.fill",
                                primaryValue: "\(formatKWh(gridIn)) kWh",
                                subtitle: gridOut > 0.01 ? "← \(formatKWh(gridOut)) kWh out" : "Imported",
                                tint: .haPrimary
                            )

                            flowNode(
                                title: "Home",
                                symbol: "house.fill",
                                primaryValue: "\(formatKWh(home)) kWh",
                                subtitle: liveWatts.map(formatWattsCompact) ?? "Consumed",
                                tint: .haAccent
                            )
                        }

                        if hasBattery {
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
                    .padding(.vertical, 10)
                }
                .frame(minHeight: (hasSolar || hasBattery) ? 280 : 170)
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
                    .fill(
                        RadialGradient(
                            colors: [tint.opacity(0.32), tint.opacity(0.08)],
                            center: .center,
                            startRadius: 8,
                            endRadius: 50
                        )
                    )
                    .frame(width: 94, height: 94)
                Circle()
                    .strokeBorder(tint.opacity(0.85), lineWidth: 2.5)
                    .frame(width: 94, height: 94)
                VStack(spacing: 3) {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(primaryValue)
                        .font(HATypography.captionBold.monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .padding(.horizontal, 8)
            }
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(HATypography.overline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(minWidth: 152)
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
                        valueText: solar > 0.01 ? "\(Int(solarConsumedPct.rounded()))%" : "\(formatKWh(netGrid)) kWh",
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
        var positiveBucketTotals: [Double] = []
        for date in allDates {
            let gVal = gridBuckets[date] ?? 0
            let sVal = solarBuckets[date] ?? 0
            let rVal = returnBuckets[date] ?? 0
            // Match Home Assistant `hui-energy-usage-graph-card`: stack Grid + Self-Consumed Solar positively, Returned negatively
            let selfConsumedSolar = max(0, sVal - rVal)
            let totalPos = gVal + selfConsumedSolar
            if totalPos > 0 {
                positiveBucketTotals.append(totalPos)
            }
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

        let peakKWh = positiveBucketTotals.max() ?? 0
        let avgKWh = positiveBucketTotals.isEmpty ? 0 : (positiveBucketTotals.reduce(0, +) / Double(positiveBucketTotals.count))
        let unitShort = bucketUnit == .hour ? "hr" : (bucketUnit == .month ? "mo" : "day")

        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Label("Energy Usage", systemImage: "chart.bar.fill")
                        .font(HATypography.cardTitle)

                    if peakKWh > 0.01 {
                        HATVStatusPill(
                            title: "Peak \(formatKWh(peakKWh)) kWh/\(unitShort)",
                            symbolName: "arrow.up.right",
                            tint: .haActiveAmber
                        )
                    }
                    if avgKWh > 0.01 {
                        HATVStatusPill(
                            title: "Avg \(formatKWh(avgKWh)) kWh/\(unitShort)",
                            symbolName: "minus",
                            tint: .haInfo
                        )
                    }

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
                    Chart {
                        ForEach(allBars) { bar in
                            BarMark(
                                x: .value("Time", bar.date, unit: bucketUnit),
                                y: .value("kWh", bar.value)
                            )
                            .foregroundStyle(bar.color.gradient)
                            .cornerRadius(4)
                        }
                        if avgKWh > 0.01 {
                            RuleMark(y: .value("Average", avgKWh))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            if bucketUnit == .hour {
                                AxisValueLabel(format: .dateTime.hour())
                                    .font(HATypography.overline)
                                    .foregroundStyle(.secondary)
                            } else if bucketUnit == .month {
                                AxisValueLabel(format: .dateTime.month(.abbreviated))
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
                    .frame(height: 230)
                } else {
                    Text("No recorder statistics returned yet for this period — see live power & individual energy sensors below.")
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
                        .foregroundStyle(tint.gradient)
                        .cornerRadius(4)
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

    // MARK: - 4A. Live Power Consumers ("Drawing Power Right Now")

    private func livePowerConsumersCard(consumers: [LivePowerItem]) -> some View {
        let maxWatts = max(1.0, consumers.first?.watts ?? 1.0)
        let totalActiveWatts = consumers.reduce(0.0) { $0 + $1.watts }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Drawing Power Right Now", systemImage: "bolt.circle.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text(formatWattsCompact(totalActiveWatts))
                        .font(HATypography.captionBold.monospacedDigit())
                        .foregroundStyle(Color.haActiveAmber)
                }

                VStack(spacing: 8) {
                    ForEach(consumers.prefix(10)) { item in
                        let sharePct = totalActiveWatts > 0 ? Int(((item.watts / totalActiveWatts) * 100).rounded()) : 0
                        Button {
                            store.moreInfoPresentation = .init(entityID: item.entityID)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(item.name)
                                        .font(HATypography.tilePrimary)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(formatWattsCompact(item.watts)) · \(sharePct)%")
                                        .font(HATypography.captionBold.monospacedDigit())
                                        .foregroundStyle(Color.haActiveAmber)
                                }

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.07))
                                        Capsule()
                                            .fill(LinearGradient(colors: [.haActiveAmber, .haClimateHeat], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(6, geo.size.width * CGFloat(min(1, item.watts / maxWatts))))
                                    }
                                }
                                .frame(height: 8)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haActiveAmber, cornerRadius: 10, fillOpacity: 0.01))
                    }
                }
            }
        }
    }

    // MARK: - 4B. Individual Devices Energy Ranking (`hui-energy-devices-graph-card`)

    @ViewBuilder
    private func devicesRankingSection(hours: Int, totalHomeKWh: Double) -> some View {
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
        let denom = max(totalHomeKWh, items.reduce(0.0) { $0 + $1.kWh })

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
                        ForEach(items.prefix(10)) { item in
                            let sharePct = denom > 0.01 ? Int(((item.kWh / denom) * 100).rounded()) : 0
                            if let entityID = item.entityID {
                                Button {
                                    store.moreInfoPresentation = .init(entityID: entityID)
                                } label: {
                                    deviceRankingRowContent(item: item, maxVal: maxVal, sharePct: sharePct)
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
                                deviceRankingRowContent(item: item, maxVal: maxVal, sharePct: sharePct)
                                    .haFocusableReadingSurface(cornerRadius: 10)
                            }
                        }
                    }
                }
            }
        }
    }

    private func deviceRankingRowContent(item: DeviceUsageItem, maxVal: Double, sharePct: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(item.name)
                    .font(HATypography.tilePrimary)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Spacer()
                Text("\(formatKWh(item.kWh)) kWh\(sharePct > 0 ? " · \(sharePct)%" : "")")
                    .font(HATypography.captionBold.monospacedDigit())
                    .foregroundStyle(Color.haPrimary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: [.haPrimary, .haAccent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * CGFloat(min(1, item.kWh / maxVal))))
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 5. Energy Sources Breakdown Table (`hui-energy-sources-table`)

    private func sourcesBreakdownSection(rows: [EnergySourceRow]) -> some View {
        let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Configured Energy Sources", systemImage: "list.bullet.rectangle.portrait.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    Text("\(rows.count) source\(rows.count == 1 ? "" : "s")")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(rows) { row in
                        let rowBody = HStack(spacing: 12) {
                            Circle()
                                .fill(row.tint.opacity(0.20))
                                .frame(width: 36, height: 36)
                                .overlay {
                                    Image(systemName: row.symbol)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(row.tint)
                                }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name)
                                    .font(HATypography.tilePrimary)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(row.category)
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                            }

                            Spacer(minLength: 6)

                            Text(row.valueText)
                                .font(HATypography.callout.monospacedDigit())
                                .foregroundStyle(row.tint)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)

                        if let eid = row.entityID {
                            Button {
                                store.moreInfoPresentation = .init(entityID: eid)
                            } label: {
                                rowBody
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: row.tint, cornerRadius: 12, fillOpacity: 0.04))
                        } else {
                            rowBody
                                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .haFocusableReadingSurface(cornerRadius: 12)
                        }
                    }
                }
            }
        }
    }

    private func buildEnergySourceRows(prefs: HAEnergyPrefs?, hours: Int) -> [EnergySourceRow] {
        guard let prefs else { return [] }
        var rows: [EnergySourceRow] = []

        func appendRows(ids: [String], category: String, symbol: String, tint: Color, normalizeToKWh: Bool, fallbackUnit: String) {
            for id in ids {
                let val = normalizeToKWh ? sumKWhSeries(ids: [id], hours: hours) : sumRawResourceSeries(ids: [id], hours: hours)
                let unit = normalizeToKWh ? "kWh" : resourceUnit(for: id, fallback: fallbackUnit)
                let entity = store.entity(for: id)
                rows.append(EnergySourceRow(
                    id: "\(category)-\(id)",
                    category: category,
                    name: entity?.friendlyName ?? id,
                    symbol: symbol,
                    tint: tint,
                    valueText: "\(formatKWh(val)) \(unit)",
                    entityID: entity != nil ? id : nil
                ))
            }
        }

        appendRows(ids: prefs.gridConsumptionIDs, category: "Grid Import", symbol: "bolt.horizontal.circle.fill", tint: .haPrimary, normalizeToKWh: true, fallbackUnit: "kWh")
        appendRows(ids: prefs.gridReturnIDs, category: "Grid Export", symbol: "arrow.up.right.circle.fill", tint: .haMediaPurple, normalizeToKWh: true, fallbackUnit: "kWh")
        appendRows(ids: prefs.solarIDs, category: "Solar Production", symbol: "sun.max.fill", tint: .haActiveAmber, normalizeToKWh: true, fallbackUnit: "kWh")
        appendRows(ids: prefs.batteryFromIDs, category: "Battery Discharge", symbol: "battery.100percent.bolt", tint: .haSuccess, normalizeToKWh: true, fallbackUnit: "kWh")
        appendRows(ids: prefs.batteryToIDs, category: "Battery Charge", symbol: "battery.75percent", tint: .haAccent, normalizeToKWh: true, fallbackUnit: "kWh")
        appendRows(ids: prefs.gasIDs, category: "Gas", symbol: "flame.fill", tint: .haClimateHeat, normalizeToKWh: false, fallbackUnit: "m³")
        appendRows(ids: prefs.waterIDs, category: "Water", symbol: "drop.fill", tint: .haInfo, normalizeToKWh: false, fallbackUnit: "L")

        return rows
    }

    // MARK: - Math Helpers

    private var activeLivePowerConsumers: [LivePowerItem] {
        store.entities.values
            .filter {
                $0.domain == .sensor
                    && $0.deviceClass == "power"
                    && !$0.isUnavailable
                    && store.isPrimaryVisibleEntity($0.entityID)
            }
            .compactMap { snap -> LivePowerItem? in
                guard let raw = snap.numericState else { return nil }
                let watts = raw * AppStore.powerToWattsMultiplier(unit: snap.unitOfMeasurement)
                guard watts >= 1.0 else { return nil }
                let lower = (snap.entityID + " " + snap.friendlyName).lowercased()
                // Exclude whole-home aggregate meters from individual consumer breakdown
                if lower.contains("grid") || lower.contains("total_power") || lower.contains("home_power") || lower.contains("house_power") {
                    return nil
                }
                return LivePowerItem(id: snap.entityID, name: snap.friendlyName, watts: watts, entityID: snap.entityID)
            }
            .sorted { $0.watts > $1.watts }
    }

    /// A cost sensor's own unit wins (e.g. "EUR" or "€/kWh" → "€"); otherwise the HA config currency; "$" last.
    static func currencySymbol(costSensorUnit: String?, configCurrency: String?) -> String {
        let code = costSensorUnit?
            .split(separator: "/").first
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? configCurrency
        guard let code, !code.isEmpty else { return "$" }
        guard code.count == 3, code.allSatisfy(\.isLetter) else { return code }
        let locale = Locale(identifier: Locale.identifier(fromComponents: [
            "language": Locale.current.language.languageCode?.identifier ?? "en",
            "currency": code.uppercased(),
        ]))
        return locale.currencySymbol ?? code.uppercased()
    }

    /// The live total. A whole-home or grid meter is used when it reads at least the sum of the
    /// individual consumers; a grid meter at 0 W (e.g. export-only or idle) no longer hides 187 W of devices.
    static func liveTotalWatts(wholeHomeMeterWatts: [Double], consumerWatts: [Double]) -> Double? {
        guard !wholeHomeMeterWatts.isEmpty || !consumerWatts.isEmpty else { return nil }
        let consumerSum = consumerWatts.reduce(0, +)
        let meterMax = wholeHomeMeterWatts.max() ?? 0
        return max(meterMax, consumerSum)
    }

    private var netLiveGridOrHomeWatts: Double? {
        let powerSensors = store.entities.values.filter {
            $0.domain == .sensor
                && $0.deviceClass == "power"
                && !$0.isUnavailable
                && $0.numericState != nil
                && store.isPrimaryVisibleEntity($0.entityID)
        }
        guard !powerSensors.isEmpty else { return nil }

        let wholeHomeCandidates = powerSensors.filter { sensor in
            let lower = (sensor.entityID + " " + sensor.friendlyName).lowercased()
            return lower.contains("grid") || lower.contains("total_power") || lower.contains("home_power") || lower.contains("house_power") || lower.contains("main_power")
        }
        let meterWatts = wholeHomeCandidates.compactMap { sensor in
            sensor.numericState.map { $0 * AppStore.powerToWattsMultiplier(unit: sensor.unitOfMeasurement) }
        }
        return Self.liveTotalWatts(
            wholeHomeMeterWatts: meterWatts,
            consumerWatts: activeLivePowerConsumers.map(\.watts)
        )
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
        case 720: return "Last 30 days"
        default: return "Last 12 months"
        }
    }

    private func formatKWh(_ val: Double) -> String {
        val.formatted(.number.precision(.fractionLength(0...1)))
    }

    private func formatWattsCompact(_ watts: Double) -> String {
        if abs(watts) >= 1000 {
            return "\((watts / 1000.0).formatted(.number.precision(.fractionLength(0...2)))) kW"
        }
        return "\(Int(watts.rounded())) W"
    }

    private func formatWatts(_ watts: Double) -> String {
        "\(formatWattsCompact(watts)) live"
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EnergyTabView(store: AppStore())
    }
}
