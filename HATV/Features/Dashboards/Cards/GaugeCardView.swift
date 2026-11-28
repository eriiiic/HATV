import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `gauge` cards using native SwiftUI circular `Gauge`.
struct GaugeCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let minVal = card.minValue ?? 0
        let maxVal = max(minVal + 1, card.maxValue ?? 100)
        let current = min(max(entity?.numericState ?? minVal, minVal), maxVal)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent

        Button {
            if let entityID = card.entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
            VStack(spacing: 14) {
                Gauge(value: current, in: minVal...maxVal) {
                    Text(card.title ?? entity?.friendlyName ?? "Gauge")
                } currentValueLabel: {
                    Text(current.formatted(.number.precision(.fractionLength(0...1))))
                        .font(.headline.weight(.bold))
                }
                .gaugeStyle(.accessoryCircular)
                .tint(accent)
                .scaleEffect(1.4)
                .frame(height: 92)

                Text(card.title ?? entity?.friendlyName ?? "Gauge")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)

                if let unit = card.unit ?? entity?.unitOfMeasurement {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.standardTileMinHeight)
        }
        .buttonStyle(.card)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        GaugeCardView(
            card: LovelaceCardConfig(json: ["type": .string("gauge"), "name": .string("CPU")], idPrefix: "g"),
            store: AppStore()
        )
        .frame(width: 320)
    }
}
