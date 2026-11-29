import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Room card summarizing live lights, temperature, humidity, and entity count for an Area.
struct RoomTileView: View {
    let area: HAArea
    let entities: [HAEntitySnapshot]

    var body: some View {
        let lightsOn = entities.filter { $0.domain == .light && $0.isActive }.count
        let temperature = primaryTemperature
        let humidity = primaryHumidity
        let hasActiveDevices = lightsOn > 0 || entities.contains(where: { $0.domain == .mediaPlayer && $0.isActive })
        let symbol = HAIconResolver.symbolName(forRawIcon: area.icon, fallback: "house.fill")
        let tint: Color = lightsOn > 0 ? .haActiveAmber : .haPrimary

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Circle()
                    .fill(hasActiveDevices ? tint.opacity(0.22) : Color.white.opacity(0.08))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(hasActiveDevices ? tint : .secondary)
                            .symbolRenderingMode(.hierarchical)
                    }

                Spacer()

                HStack(spacing: 8) {
                    if let temperature {
                        Text(temperature)
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    if let humidity {
                        Text(humidity)
                            .font(HATypography.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(area.name)
                    .font(HATypography.cardTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if lightsOn > 0 {
                    Label("\(lightsOn) light\(lightsOn == 1 ? "" : "s") on", systemImage: "lightbulb.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(.haActiveAmber)
                } else {
                    Text("\(entities.count) devices")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(HATVMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var primaryTemperature: String? {
        if let climate = entities.first(where: { $0.domain == .climate && $0.currentTemperature != nil }),
           let temp = climate.currentTemperature {
            return "\(temp.formatted(.number.precision(.fractionLength(0...1)))) \(climate.temperatureUnit)"
        }
        if let sensor = entities.first(where: { $0.domain == .sensor && $0.deviceClass == "temperature" && $0.numericState != nil }) {
            return sensor.formattedState
        }
        return nil
    }

    private var primaryHumidity: String? {
        if let sensor = entities.first(where: { $0.domain == .sensor && $0.deviceClass == "humidity" && $0.numericState != nil }) {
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
