import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `gauge` cards (`hui-gauge-card`) with `severity` threshold coloring
/// (`green` / `yellow` / `red`), user Text Size scaling, and hold-action parity.
struct GaugeCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let minVal = card.minValue ?? 0
        let rawMax = card.maxValue ?? 100
        let maxVal = rawMax > minVal ? rawMax : (minVal + 1)
        let rawNumeric = entity?.numericState
        let clamped = min(max(rawNumeric ?? minVal, minVal), maxVal)
        let progress = (clamped - minVal) / (maxVal - minVal)
        let accent = resolvedSeverityColor(value: rawNumeric ?? minVal, entity: entity)
        let fractionDigits = (maxVal - minVal) <= 2.0 ? 2 : 1
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Gauge"
        let valueStr = rawNumeric?.formatted(.number.precision(.fractionLength(0...fractionDigits))) ?? "—"
        let unitStr = card.unit ?? entity?.unitOfMeasurement ?? ""

        Button {
            if let entityID = card.entityID {
                Task {
                    if let tap = card.tapAction {
                        await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                    } else {
                        store.moreInfoPresentation = .init(entityID: entityID)
                    }
                }
            }
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * progress)
                        .stroke(rawNumeric != nil ? accent : Color.secondary, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 1) {
                        Text(valueStr)
                            .font(HATypography.cardTitle.monospacedDigit())
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if !unitStr.isEmpty {
                            Text(unitStr)
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: 102, height: 102)

                Text(resolvedTitle)
                    .font(HATypography.tilePrimary)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        .accessibilityLabel("\(resolvedTitle): \(valueStr) \(unitStr)")
        .contextMenu {
            if let entityID = card.entityID {
                Button {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                } label: {
                    Label("More Info & Graph", systemImage: "chart.xyaxis.line")
                }
            }
        }
        .onPlayPauseCommand {
            if let entityID = card.entityID {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
            }
        }
    }

    private func resolvedSeverityColor(value: Double, entity: HAEntitySnapshot?) -> Color {
        if let sev = card.severity {
            var thresholds: [(Double, Color)] = []
            if let g = sev.green { thresholds.append((g, .haSuccess)) }
            if let y = sev.yellow { thresholds.append((y, .haWarning)) }
            if let r = sev.red { thresholds.append((r, .haError)) }
            thresholds.sort { $0.0 < $1.0 }
            if let match = thresholds.last(where: { value >= $0.0 }) {
                return match.1
            }
            if let first = thresholds.first {
                return first.1
            }
        }
        return HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        GaugeCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("gauge"),
                    "name": .string("Humidity"),
                    "severity": .object(["green": .number(30), "yellow": .number(60), "red": .number(80)]),
                ],
                idPrefix: "g"
            ),
            store: AppStore()
        )
        .frame(width: 280)
    }
}
