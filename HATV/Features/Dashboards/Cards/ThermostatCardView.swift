import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-thermostat-card`, `custom:mushroom-climate-card`, and `custom:better-thermostat-ui-card`
/// featuring Home Assistant's circular 270° horseshoe dial, primary/secondary readings, +/- buttons, and inline features.
struct ThermostatCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haClimateHeat

        if card.kind == .mushroomClimate, let entity {
            // Compact horizontal Mushroom Climate tile with inline controls
            HATVEntityTile(
                entity: entity,
                customTitle: card.title,
                customIcon: card.icon,
                hasFeatures: !card.features.isEmpty,
                onTap: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                onLongPress: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                features: {
                    if !card.features.isEmpty {
                        CardFeaturesBarView(features: card.features, entity: entity, store: store)
                    }
                }
            )
        } else {
            fullThermostatDial(entity: entity, accent: accent)
        }
    }

    private func fullThermostatDial(entity: HAEntitySnapshot?, accent: Color) -> some View {
        let minTemp = entity?.minTemperature ?? 7
        let maxTemp = max(minTemp + 1, entity?.maxTemperature ?? 35)
        let target = entity?.targetTemperature ?? entity?.currentTemperature ?? 20
        let progress = min(max((target - minTemp) / (maxTemp - minTemp), 0), 1)
        let unit = entity?.temperatureUnit ?? "°"
        let primaryVal = card.showCurrentAsPrimary ? (entity?.currentTemperature ?? target) : target
        let secondaryVal = card.showCurrentAsPrimary ? entity?.targetTemperature : entity?.currentTemperature

        return HACardSurface {
            VStack(spacing: 14) {
                HStack {
                    Text(card.title ?? entity?.friendlyName ?? "Thermostat")
                        .font(HATypography.cardTitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if let entity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }

                // HA Horseshoe Dial
                ZStack {
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * progress)
                        .stroke(
                            entity?.isActive == true ? accent : Color.secondary,
                            style: StrokeStyle(lineWidth: 13, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 2) {
                        Text((entity?.hvacAction ?? entity?.state ?? "Idle").replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.captionBold)
                            .foregroundStyle(entity?.isActive == true ? accent : .secondary)

                        Text("\(primaryVal.formatted(.number.precision(.fractionLength(0...1))))\(unit)")
                            .font(HATypography.bigState)
                            .foregroundStyle(.primary)

                        if let secondaryVal {
                            Text("\(secondaryVal.formatted(.number.precision(.fractionLength(0...1))))\(unit)")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 176, height: 176)

                if let entity, let currentTarget = entity.targetTemperature {
                    HStack(spacing: 12) {
                        Button {
                            let next = max(minTemp, currentTarget - entity.temperatureStep)
                            Task {
                                await store.callService(
                                    domain: "climate",
                                    service: "set_temperature",
                                    entityIDs: [entity.entityID],
                                    data: ["temperature": .number(next)]
                                )
                            }
                        } label: {
                            Image(systemName: "minus")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button {
                            let next = min(maxTemp, currentTarget + entity.temperatureStep)
                            Task {
                                await store.callService(
                                    domain: "climate",
                                    service: "set_temperature",
                                    entityIDs: [entity.entityID],
                                    data: ["temperature": .number(next)]
                                )
                            }
                        } label: {
                            Image(systemName: "plus")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent))
                    }
                }

                if let entity, !card.features.isEmpty {
                    CardFeaturesBarView(features: card.features, entity: entity, store: store)
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        ThermostatCardView(
            card: LovelaceCardConfig(json: ["type": .string("thermostat"), "name": .string("Chauffage Salon")], idPrefix: "t"),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
