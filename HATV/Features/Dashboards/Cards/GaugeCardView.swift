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
        let progress = (current - minVal) / (maxVal - minVal)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent

        Button {
            if let entityID = card.entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * progress)
                        .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 2) {
                        Text(current.formatted(.number.precision(.fractionLength(0...1))))
                            .font(.title3.weight(.bold).monospacedDigit())
                        if let unit = card.unit ?? entity?.unitOfMeasurement {
                            Text(unit)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 96, height: 96)

                Text(card.title ?? entity?.friendlyName ?? "Gauge")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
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
