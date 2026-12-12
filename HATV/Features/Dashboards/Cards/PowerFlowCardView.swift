import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:power-flow-card-plus`, `custom:energy-flow-card-plus`, and `custom:power-flow-card`
/// with live animated Canvas power/energy flow conduits between Solar, Grid, Battery, and Home.
struct PowerFlowCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isEnergyMode: Bool {
        card.rawType.lowercased().contains("energy-flow")
    }

    private func extractEntityID(from nodeKey: String, subKey: String? = nil) -> String? {
        guard let entitiesObj = card.raw["entities"]?.objectValue else { return nil }
        guard let node = entitiesObj[nodeKey] else { return nil }
        if let str = node.stringValue, !str.isEmpty { return str }
        if let obj = node.objectValue {
            if let subKey, let sub = obj[subKey]?.stringValue, !sub.isEmpty { return sub }
            if let direct = obj["entity"]?.stringValue, !direct.isEmpty { return direct }
            if let entityObj = obj["entity"]?.objectValue {
                if let subKey, let sub = entityObj[subKey]?.stringValue, !sub.isEmpty { return sub }
                if let consumption = entityObj["consumption"]?.stringValue, !consumption.isEmpty { return consumption }
            }
        }
        return nil
    }

    private func numericValue(for entityID: String?) -> Double? {
        guard let entityID, let snap = store.entity(for: entityID), let val = snap.numericState else { return nil }
        if isEnergyMode {
            let unit = (snap.unitOfMeasurement ?? "").lowercased()
            if unit == "wh" { return val / 1000.0 }
            if unit == "mwh" { return val * 1000.0 }
            return val
        } else {
            return val * AppStore.powerToWattsMultiplier(unit: snap.unitOfMeasurement)
        }
    }

    private func formatFlowValue(_ value: Double) -> String {
        if isEnergyMode {
            return "\(value.formatted(.number.precision(.fractionLength(0...1)))) kWh"
        }
        if abs(value) >= 1000 {
            return "\((value / 1000.0).formatted(.number.precision(.fractionLength(0...2)))) kW"
        }
        return "\(Int(value.rounded())) W"
    }

    var body: some View {
        let title = card.title.flatMap { store.displayTemplateText($0) }
            ?? card.title
            ?? (isEnergyMode ? "Energy Flow" : "Power Flow")

        let gridConsID = extractEntityID(from: "grid", subKey: "consumption")
        let gridProdID = extractEntityID(from: "grid", subKey: "production")
        let solarID = extractEntityID(from: "solar")
        let batteryID = extractEntityID(from: "battery")
        let batterySocID = extractEntityID(from: "battery", subKey: "state_of_charge")
        let homeID = extractEntityID(from: "home")

        let rawGrid = numericValue(for: gridConsID) ?? 0
        let gridIn = max(0, rawGrid)
        let gridOut = max(0, numericValue(for: gridProdID) ?? (rawGrid < 0 ? -rawGrid : 0))
        let solarVal = max(0, numericValue(for: solarID) ?? 0)
        let rawBat = numericValue(for: batteryID) ?? 0
        let batDischarge = max(0, rawBat)
        let batCharge = max(0, -rawBat)
        let homeVal = max(0, numericValue(for: homeID) ?? (gridIn + solarVal + batDischarge - gridOut - batCharge))
        let batterySoc = batterySocID.flatMap { store.entity(for: $0)?.numericState }

        let hasSolar = solarID != nil || solarVal > 0
        let hasBattery = batteryID != nil || batterySoc != nil
        // Only drive the 30 fps flow animation while energy is actually moving, and never under Reduce Motion.
        let hasActiveFlow = gridIn > 0.5 || gridOut > 0.5 || solarVal > 0.5 || batDischarge > 0.5 || batCharge > 0.5

        HACardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(title, systemImage: "bolt.horizontal.circle.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                    HATVStatusPill(
                        title: formatFlowValue(homeVal),
                        symbolName: "house.fill",
                        tint: .haAccent
                    )
                }

                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !hasActiveFlow)) { timeline in
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.0) / 2.0
                        Canvas { context, size in
                            let cx = size.width / 2
                            let midY = size.height / 2
                            let leftX = max(72, cx - 150)
                            let rightX = min(size.width - 72, cx + 150)
                            let topY: CGFloat = 52
                            let botY: CGFloat = size.height - 52

                            func drawConduit(from start: CGPoint, to end: CGPoint, color: Color, active: Bool) {
                                var path = Path()
                                path.move(to: start)
                                path.addLine(to: end)
                                context.stroke(
                                    path,
                                    with: .color(color.opacity(active ? 0.48 : 0.14)),
                                    style: StrokeStyle(lineWidth: active ? 3.5 : 2, lineCap: .round, dash: active ? [] : [5, 5])
                                )
                                guard active else { return }
                                for offset in [0.0, 0.5] {
                                    let t = CGFloat((phase + offset).truncatingRemainder(dividingBy: 1.0))
                                    let px = start.x + (end.x - start.x) * t
                                    let py = start.y + (end.y - start.y) * t
                                    context.fill(Path(ellipseIn: CGRect(x: px - 4.5, y: py - 4.5, width: 9, height: 9)), with: .color(color))
                                }
                            }

                            drawConduit(from: CGPoint(x: leftX + 40, y: midY), to: CGPoint(x: rightX - 40, y: midY), color: .haPrimary, active: gridIn > 0.5)
                            if gridOut > 0.5 {
                                drawConduit(from: CGPoint(x: rightX - 40, y: midY + 12), to: CGPoint(x: leftX + 40, y: midY + 12), color: .haMediaPurple, active: true)
                            }
                            if hasSolar {
                                drawConduit(from: CGPoint(x: cx + 18, y: topY + 32), to: CGPoint(x: rightX - 20, y: midY - 32), color: .haActiveAmber, active: solarVal > 0.5)
                            }
                            if hasBattery {
                                drawConduit(from: CGPoint(x: cx + 18, y: botY - 32), to: CGPoint(x: rightX - 20, y: midY + 32), color: .haSuccess, active: batDischarge > 0.5 || batCharge > 0.5)
                            }
                        }
                    }
                    .allowsHitTesting(false)

                    VStack(spacing: 14) {
                        if hasSolar {
                            flowNodeButton(title: "Solar", value: formatFlowValue(solarVal), symbol: "sun.max.fill", tint: .haActiveAmber, entityID: solarID)
                        }

                        HStack(spacing: 96) {
                            flowNodeButton(
                                title: "Grid",
                                value: gridOut > 0.5 && gridIn <= 0.5 ? "-\(formatFlowValue(gridOut))" : formatFlowValue(gridIn),
                                symbol: "bolt.horizontal.circle.fill",
                                tint: gridOut > gridIn ? .haMediaPurple : .haPrimary,
                                entityID: gridConsID ?? gridProdID
                            )
                            flowNodeButton(title: "Home", value: formatFlowValue(homeVal), symbol: "house.fill", tint: .haAccent, entityID: homeID)
                        }

                        if hasBattery {
                            let label = batterySoc.map { "Battery · \(Int($0.rounded()))%" } ?? "Battery"
                            flowNodeButton(title: label, value: formatFlowValue(batDischarge > 0 ? batDischarge : batCharge), symbol: "battery.100percent.bolt", tint: .haSuccess, entityID: batteryID ?? batterySocID)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .frame(minHeight: (hasSolar || hasBattery) ? 240 : 140)
            }
        }
        .focusSection()
    }

    @ViewBuilder
    private func flowNodeButton(title: String, value: String, symbol: String, tint: Color, entityID: String?) -> some View {
        let node = VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [tint.opacity(0.32), tint.opacity(0.08)], center: .center, startRadius: 6, endRadius: 42))
                    .frame(width: 82, height: 82)
                Circle()
                    .strokeBorder(tint.opacity(0.85), lineWidth: 2)
                    .frame(width: 82, height: 82)
                VStack(spacing: 2) {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(value)
                        .font(HATypography.overline.monospacedDigit())
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 6)
            }
            Text(title)
                .font(HATypography.captionBold)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
        }
        .padding(4)

        if let entityID {
            Button {
                store.moreInfoPresentation = .init(entityID: entityID)
            } label: {
                node
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint, cornerRadius: 16, fillOpacity: 0.01))
        } else {
            node
        }
    }
}
