import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Room card summarizing live lights, temperature, and entity count for an Area.
struct RoomTileView: View {
    let area: HAArea
    let entities: [HAEntitySnapshot]

    var body: some View {
        let lightsOn = entities.filter { $0.domain == .light && $0.isActive }.count
        let temperature = primaryTemperature
        let hasActiveDevices = lightsOn > 0 || entities.contains(where: { $0.domain == .mediaPlayer && $0.isActive })
        let symbol = HAIconResolver.symbolName(forRawIcon: area.icon, fallback: "house.fill")
        let tint: Color = lightsOn > 0 ? .haActiveAmber : .haAccent

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                ZStack {
                    Circle()
                        .fill(hasActiveDevices ? tint.opacity(0.24) : Color.white.opacity(0.10))
                        .frame(width: 60, height: 60)

                    Image(systemName: symbol)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(hasActiveDevices ? tint : .primary)
                        .symbolRenderingMode(.hierarchical)
                }

                Spacer()

                if let temperature {
                    Text(temperature)
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 10)

            VStack(alignment: .leading, spacing: 6) {
                Text(area.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 12) {
                    if lightsOn > 0 {
                        Label("\(lightsOn) on", systemImage: "lightbulb.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.haActiveAmber)
                    } else {
                        Text("\(entities.count) devices")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(HATVMetrics.cardPadding)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: hasActiveDevices
                    ? [tint.opacity(0.20), tint.opacity(0.06)]
                    : [Color.white.opacity(0.07), Color.white.opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var primaryTemperature: String? {
        if let climate = entities.first(where: { $0.domain == .climate && $0.currentTemperature != nil }),
           let temp = climate.currentTemperature {
            return "\(temp.formatted(.number.precision(.fractionLength(0...1))))\(climate.temperatureUnit)"
        }
        if let sensor = entities.first(where: { $0.domain == .sensor && $0.deviceClass == "temperature" && $0.numericState != nil }) {
            return sensor.formattedState
        }
        return nil
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        RoomTileView(
            area: HAArea(areaID: "living", name: "Living Room", icon: "mdi:sofa"),
            entities: []
        )
        .frame(width: 380)
    }
}
