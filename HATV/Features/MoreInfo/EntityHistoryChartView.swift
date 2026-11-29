import Charts
import HATVDesignSystem
import HATVModels
import SwiftUI

/// Renders Home Assistant's numeric line/area chart (`ha-chart-base`) with Min / Avg / Max stats,
/// OR Home Assistant's colored horizontal state-history bar (`ha-state-history-chart`) for binary/categorical entities.
struct EntityHistoryChartView: View {
    let entity: HAEntitySnapshot
    let hours: Int
    @Bindable var store: AppStore

    var body: some View {
        let key = "\(entity.entityID)#\(hours)"
        let samples = store.historyCache[key] ?? []
        let segments = store.stateSegmentsCache[key] ?? []
        let isLoading = store.loadingHistoryKeys.contains(key)
        let accent = HAEntityColor.accent(for: entity)
        let unit = entity.unitOfMeasurement ?? (entity.domain == .climate ? entity.temperatureUnit : "")

        HACardSurface(cornerRadius: 14, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    Label(
                        hours <= 24 ? "History · Last 24 Hours" : "History · Last 7 Days",
                        systemImage: "chart.xyaxis.line"
                    )
                    .font(HATypography.cardTitle)

                    Spacer()

                    if samples.count >= 2 {
                        let values = samples.map(\.value)
                        let minV = values.min() ?? 0
                        let maxV = values.max() ?? 0
                        let avgV = values.reduce(0, +) / Double(values.count)

                        HStack(spacing: 14) {
                            statBadge(label: "Min", value: formatValue(minV, unit: unit))
                            statBadge(label: "Avg", value: formatValue(avgV, unit: unit))
                            statBadge(label: "Max", value: formatValue(maxV, unit: unit))
                        }
                    }
                }

                if samples.count >= 2 {
                    let yDomain = chartYDomain(for: samples)
                    Chart(samples) { point in
                        AreaMark(
                            x: .value("Time", point.timestamp),
                            yStart: .value("Baseline", yDomain.lowerBound),
                            yEnd: .value("Value", point.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.34), accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Value", point.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    .chartYScale(domain: yDomain)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 6)) {
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel()
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { val in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.white.opacity(0.08))
                            AxisValueLabel {
                                if let d = val.as(Double.self) {
                                    Text(formatValue(d, unit: unit))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .frame(height: 220)
                } else if !segments.isEmpty {
                    categoricalTimeline(segments: segments)
                } else if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(.haAccent)
                        Text("Loading history…")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    Text("No state changes recorded in this period.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                }
            }
        }
        .task(id: key) {
            await store.loadHistoryIfNeeded(for: entity.entityID, hours: hours)
        }
    }

    private func categoricalTimeline(segments: [HAStateHistorySegment]) -> some View {
        let totalStart = segments.first?.start ?? Date().addingTimeInterval(-86_400)
        let totalEnd = segments.last?.end ?? Date()
        let totalDuration = max(1, totalEnd.timeIntervalSince(totalStart))
        let uniqueStates = Array(Set(segments.map(\.state))).sorted()

        return VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 1) {
                    ForEach(segments) { seg in
                        let ratio = max(0.004, seg.end.timeIntervalSince(seg.start) / totalDuration)
                        Rectangle()
                            .fill(segmentColor(for: seg.state))
                            .frame(width: max(2, geo.size.width * ratio))
                    }
                }
            }
            .frame(height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 14) {
                ForEach(uniqueStates.prefix(6), id: \.self) { state in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(segmentColor(for: state))
                            .frame(width: 9, height: 9)
                        Text(state.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func segmentColor(for rawState: String) -> Color {
        switch rawState.lowercased() {
        case "on", "open", "playing", "detected", "unlocked":
            return .haActiveAmber
        case "home", "locked", "armed_home", "armed_away":
            return .haSuccess
        case "heat", "heating":
            return .haClimateHeat
        case "cool", "cooling":
            return .haClimateCool
        case "unavailable", "unknown":
            return Color.white.opacity(0.12)
        default:
            return Color(red: 0.24, green: 0.31, blue: 0.40)
        }
    }

    private func statBadge(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label.uppercased())
                .font(HATypography.overline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(HATypography.captionBold)
                .foregroundStyle(.primary)
        }
    }

    private func formatValue(_ val: Double, unit: String) -> String {
        let num = val.formatted(.number.precision(.fractionLength(0...1)))
        return unit.isEmpty ? num : "\(num)\(unit.hasPrefix("°") ? "" : " ")\(unit)"
    }

    private func chartYDomain(for points: [HAHistoryPoint]) -> ClosedRange<Double> {
        let values = points.map(\.value)
        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        if abs(maxVal - minVal) < 0.01 {
            return (minVal - 1.0)...(maxVal + 1.0)
        }
        let pad = (maxVal - minVal) * 0.12
        return (minVal - pad)...(maxVal + pad)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntityHistoryChartView(
            entity: HAEntitySnapshot(entityID: "sensor.temp", state: "21.5", attributes: ["unit_of_measurement": .string("°C")]),
            hours: 24,
            store: AppStore()
        )
        .padding(32)
    }
}
