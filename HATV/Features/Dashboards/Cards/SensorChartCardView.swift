import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `sensor`, `history-graph`, `statistics-graph`, and `custom:mini-graph-card`
/// supporting single-sensor sparklines, long-term `recorder/statistics_during_period`, and multi-entity overlaid charts.
struct SensorChartCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private static let seriesPalette: [Color] = [
        .haPrimary,
        .haActiveAmber,
        .haSuccess,
        .haMediaPurple,
        .haClimateHeat,
        .haAccent,
    ]

    private var targetEntityIDs: [String] {
        var ids: [String] = []
        if let single = card.entityID, !single.isEmpty {
            ids.append(single)
        }
        for row in card.entities where !row.entityID.isEmpty && !ids.contains(row.entityID) {
            ids.append(row.entityID)
        }
        return ids
    }

    private var statPeriodOverride: String? {
        card.raw["period"]?.stringValue
    }

    private var statPreferChange: Bool {
        let statTypes: [String] = {
            if let s = card.raw["stat_types"]?.stringValue { return [s.lowercased()] }
            if let arr = card.raw["stat_types"]?.arrayValue { return arr.compactMap { $0.stringValue?.lowercased() } }
            return []
        }()
        return statTypes.contains("change") || statTypes.contains("sum")
    }

    private func seriesPoints(for entityID: String) -> [HAHistoryPoint] {
        if card.kind == .apexCharts, let forecastPts = attributeForecastPoints(for: entityID), forecastPts.count >= 2 {
            return forecastPts
        }
        if card.kind == .statisticsGraph {
            let statKey = "stat:\(entityID)#\(card.hoursToShow)#\(statPeriodOverride ?? "auto")#\(statPreferChange ? "chg" : "mean")"
            if let statPts = store.historyCache[statKey], !statPts.isEmpty {
                return statPts
            }
        }
        return store.historyCache["\(entityID)#\(card.hoursToShow)"] ?? []
    }

    /// Extracts time-series points from `attributes.hourly` or `attributes.forecast` on `custom:apexcharts-card`
    /// data_generator entities (e.g. `sensor.matemale_previsions`).
    private func attributeForecastPoints(for entityID: String) -> [HAHistoryPoint]? {
        guard let snap = store.entity(for: entityID) else { return nil }
        let arrayVal = snap.attributes["hourly"]?.arrayValue ?? snap.attributes["forecast"]?.arrayValue
        guard let items = arrayVal, !items.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        var points: [HAHistoryPoint] = []
        for item in items.prefix(72) {
            guard let obj = item.objectValue else { continue }
            let tempVal = obj["temp"]?.doubleValue
                ?? obj["temperature"]?.doubleValue
                ?? obj["value"]?.doubleValue
            guard let val = tempVal, val.isFinite else { continue }
            let date: Date? = {
                if let ts = obj["dt"]?.doubleValue ?? obj["timestamp"]?.doubleValue {
                    return Date(timeIntervalSince1970: ts > 10_000_000_000 ? ts / 1000.0 : ts)
                }
                if let rawDate = obj["datetime"]?.stringValue ?? obj["time"]?.stringValue ?? obj["dt"]?.stringValue {
                    return isoFrac.date(from: rawDate) ?? iso.date(from: rawDate)
                }
                return nil
            }()
            if let date {
                points.append(HAHistoryPoint(timestamp: date, value: val))
            }
        }
        return points.isEmpty ? nil : points
    }

    var body: some View {
        let ids = targetEntityIDs
        let isMultiEntityGraph = card.kind == .historyGraph || card.kind == .statisticsGraph || ids.count > 1

        if isMultiEntityGraph {
            multiSeriesCard(entityIDs: ids)
                .task(id: "\(card.kind)#\(ids.joined(separator: ","))#\(card.hoursToShow)") {
                    for id in ids {
                        if card.kind == .statisticsGraph {
                            await store.loadRecorderStatisticsIfNeeded(
                                for: id,
                                hours: card.hoursToShow,
                                period: statPeriodOverride,
                                preferChange: statPreferChange
                            )
                        } else {
                            await store.loadHistoryIfNeeded(for: id, hours: card.hoursToShow)
                        }
                    }
                }
        } else {
            singleSensorCard(entityID: ids.first)
                .task(id: "\(ids.first ?? "")#\(card.hoursToShow)") {
                    if let id = ids.first {
                        await store.loadHistoryIfNeeded(for: id, hours: card.hoursToShow)
                    }
                }
        }
    }

    @ViewBuilder
    private func singleSensorCard(entityID: String?) -> some View {
        let entity = entityID.flatMap(store.entity(for:))
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
        let samples = entityID.map(seriesPoints(for:)) ?? []
        let domain = safeYDomain(for: samples.map(\.value))
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Sensor"

        Button {
            if let entityID {
                Task {
                    if let tap = card.tapAction {
                        await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                    } else {
                        store.moreInfoPresentation = .init(entityID: entityID)
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: 34, height: 34)
                        .overlay {
                            Image(
                                systemName: card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                                    ?? entity.map(HAIconResolver.symbolName(for:))
                                    ?? "chart.xyaxis.line"
                            )
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accent)
                        }

                    Text(resolvedTitle)
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)
                }

                let headlineValue: String = {
                    if card.kind == .apexCharts, let first = samples.first, entity?.numericState == nil {
                        return "\(first.value.formatted(.number.precision(.fractionLength(0...1))))°"
                    }
                    return entity?.formattedState ?? "—"
                }()
                Text(headlineValue)
                    .font(HATypography.entityValue)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if samples.count >= 2 {
                    Chart(samples) { point in
                        AreaMark(
                            x: .value("Time", point.timestamp),
                            yStart: .value("Baseline", domain.lowerBound),
                            yEnd: .value("Value", point.value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.32), accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Value", point.value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    .chartYScale(domain: domain)
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 68)
                } else {
                    Text("\(card.hoursToShow)h history")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                        .frame(height: 68, alignment: .bottomLeading)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        .contextMenu {
            if let entityID {
                Button {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                } label: {
                    Label("More Info & History", systemImage: "chart.xyaxis.line")
                }
            }
        }
        .onPlayPauseCommand {
            if let entityID {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
            }
        }
    }

    @ViewBuilder
    private func multiSeriesCard(entityIDs: [String]) -> some View {
        let seriesItems: [(id: String, name: String, stateText: String, color: Color, points: [HAHistoryPoint])] =
            entityIDs.enumerated().map { idx, id in
                let snap = store.entity(for: id)
                let customRowName = card.entities.first(where: { $0.entityID == id })?.name
                let name = store.displayTemplateText(customRowName) ?? snap?.friendlyName ?? id
                let stateText = snap?.formattedState ?? "—"
                let color = Self.seriesPalette[idx % Self.seriesPalette.count]
                let pts = seriesPoints(for: id)
                return (id, name, stateText, color, pts)
            }

        let allValues = seriesItems.flatMap { $0.points.map(\.value) }
        let domain = safeYDomain(for: allValues)

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                if let title = store.displayTemplateText(card.title), !title.isEmpty {
                    Text(title)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                }

                // Individual focusable legend pills so every series can open its More-Info dialog
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 180), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(seriesItems, id: \.id) { series in
                        Button {
                            store.moreInfoPresentation = .init(entityID: series.id)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(series.color)
                                    .frame(width: 8, height: 8)
                                Text(series.name)
                                    .font(HATypography.caption)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(series.stateText)
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(HAPillButtonStyle(tint: series.color, cornerRadius: 8))
                    }
                }

                if seriesItems.contains(where: { $0.points.count >= 2 }) {
                    Chart {
                        ForEach(seriesItems, id: \.id) { series in
                            ForEach(series.points) { pt in
                                LineMark(
                                    x: .value("Time", pt.timestamp),
                                    y: .value("Value", pt.value),
                                    series: .value("Entity", series.id)
                                )
                                .interpolationMethod(.monotone)
                                .foregroundStyle(series.color)
                                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                            }
                        }
                    }
                    .chartYScale(domain: domain)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            if card.hoursToShow > 48 {
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                            } else {
                                AxisValueLabel(format: .dateTime.hour().minute())
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel()
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .frame(height: 150)
                } else {
                    categoricalMultiTimeline(entityIDs: entityIDs)
                }
            }
        }
        .focusSection()
    }

    @ViewBuilder
    private func categoricalMultiTimeline(entityIDs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(entityIDs.prefix(5), id: \.self) { id in
                let segments = store.stateSegmentsCache["\(id)#\(card.hoursToShow)"] ?? []
                if !segments.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.entity(for: id)?.friendlyName ?? id)
                            .font(HATypography.overline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        GeometryReader { geo in
                            let total = max(1, (segments.last?.end ?? .now).timeIntervalSince(segments.first?.start ?? .now))
                            HStack(spacing: 1) {
                                ForEach(segments) { seg in
                                    let ratio = max(0.01, seg.end.timeIntervalSince(seg.start) / total)
                                    Rectangle()
                                        .fill(segmentTint(seg.state))
                                        .frame(width: max(2, geo.size.width * ratio))
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .frame(height: 12)
                    }
                }
            }
        }
        .frame(minHeight: 56)
    }

    private func segmentTint(_ state: String) -> Color {
        switch state.lowercased() {
        case "on", "open", "home", "playing", "heating", "active", "detected":
            return .haActiveAmber
        case "unavailable", "unknown":
            return Color.white.opacity(0.08)
        default:
            return Color.haPrimary.opacity(0.40)
        }
    }

    private func safeYDomain(for values: [Double]) -> ClosedRange<Double> {
        guard let minVal = values.min(), let maxVal = values.max() else {
            return 0...1
        }
        let span = maxVal - minVal
        if span < 0.001 {
            let delta = max(0.5, abs(minVal) * 0.05)
            return (minVal - delta)...(maxVal + delta)
        }
        let pad = span * 0.12
        return (minVal - pad)...(maxVal + pad)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        SensorChartCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("sensor"), "name": .string("Température Salon")],
                idPrefix: "s"
            ),
            store: AppStore()
        )
        .frame(width: 440)
    }
}
