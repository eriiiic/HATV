import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Room card summarizing live lights, temperature, humidity, and entity count for an Area.
struct RoomTileView: View {
    let area: HAArea
    let entities: [HAEntitySnapshot]

    static func activeAccent(for entities: [HAEntitySnapshot]) -> Color {
        if entities.contains(where: { $0.domain == .lock && $0.state.lowercased() == "unlocked" }) {
            return .haWarning
        }
        if entities.contains(where: { $0.domain == .light && $0.isActive }) {
            return .haActiveAmber
        }
        if let media = entities.first(where: { $0.domain == .mediaPlayer && $0.isActive }) {
            return HAEntityColor.accent(for: media)
        }
        if let climate = entities.first(where: { $0.domain == .climate && $0.isActive }) {
            return HAEntityColor.accent(for: climate)
        }
        if entities.contains(where: { [.fan, .humidifier, .cover, .vacuum].contains($0.domain) && $0.isActive }) {
            return .haAccent
        }
        return .haPrimary
    }

    static func resolveTemperature(for area: HAArea, in entities: [HAEntitySnapshot], lookup: ((String) -> HAEntitySnapshot?)? = nil) -> String? {
        if let primaryID = area.temperatureEntityID,
           let primary = lookup?(primaryID) ?? entities.first(where: { $0.entityID == primaryID }),
           !primary.isUnavailable {
            return primary.formattedState
        }
        if let climate = entities.first(where: { $0.domain == .climate && $0.currentTemperature != nil }),
           let temp = climate.currentTemperature {
            return "\(temp.formatted(.number.precision(.fractionLength(0...1)))) \(climate.temperatureUnit)"
        }
        if let sensor = entities.first(where: { $0.domain == .sensor && $0.deviceClass == "temperature" && $0.numericState != nil }) {
            return sensor.formattedState
        }
        return nil
    }

    static func resolveHumidity(for area: HAArea, in entities: [HAEntitySnapshot], lookup: ((String) -> HAEntitySnapshot?)? = nil) -> String? {
        if let primaryID = area.humidityEntityID,
           let primary = lookup?(primaryID) ?? entities.first(where: { $0.entityID == primaryID }),
           !primary.isUnavailable {
            return primary.formattedState
        }
        if let sensor = entities.first(where: { $0.domain == .sensor && $0.deviceClass == "humidity" && $0.numericState != nil }) {
            return sensor.formattedState
        }
        return nil
    }

    var body: some View {
        let lightsOn = entities.filter { $0.domain == .light && $0.isActive }.count
        let unlockedLocks = entities.filter { $0.domain == .lock && $0.state.lowercased() == "unlocked" }.count
        let activeMedia = entities.filter { $0.domain == .mediaPlayer && $0.isActive }.count
        let activeOther = entities.filter { [.fan, .humidifier, .cover, .vacuum, .climate].contains($0.domain) && $0.isActive }.count
        let hasActiveDevices = lightsOn > 0 || unlockedLocks > 0 || activeMedia > 0 || activeOther > 0
        let temperature = Self.resolveTemperature(for: area, in: entities)
        let humidity = Self.resolveHumidity(for: area, in: entities)
        let symbol = HAIconResolver.symbolName(forRawIcon: area.icon, fallback: "house.fill")
        let tint = Self.activeAccent(for: entities)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Circle()
                    .fill(hasActiveDevices ? tint.opacity(0.22) : Color.white.opacity(0.08))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(hasActiveDevices ? tint : Color.secondary)
                            .symbolRenderingMode(.hierarchical)
                    }

                Spacer()

                HStack(spacing: 8) {
                    if let temperature {
                        Text(temperature)
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(Color.primary)
                    }
                    if let humidity {
                        Text(humidity)
                            .font(HATypography.caption.monospacedDigit())
                            .foregroundStyle(Color.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(area.name)
                    .font(HATypography.cardTitle)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)

                if lightsOn > 0 {
                    Label("\(lightsOn) light\(lightsOn == 1 ? "" : "s") on", systemImage: "lightbulb.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haActiveAmber)
                } else if unlockedLocks > 0 {
                    Label("\(unlockedLocks) unlocked", systemImage: "lock.open.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haWarning)
                } else if activeMedia > 0 {
                    Label("\(activeMedia) playing", systemImage: "play.tv.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haMediaPurple)
                } else if entities.isEmpty {
                    Text("No devices")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(Color.secondary)
                } else {
                    Text("\(entities.count) device\(entities.count == 1 ? "" : "s")")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .padding(HATVMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // Empty rooms stay reachable but step back visually.
        .opacity(entities.isEmpty ? 0.5 : 1)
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
