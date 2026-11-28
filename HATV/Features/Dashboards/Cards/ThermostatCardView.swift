import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `thermostat` cards with quick +/- temperature controls and More Info access.
struct ThermostatCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haClimateHeat

        HATVGlassPanel(tint: accent) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title ?? entity?.friendlyName ?? "Thermostat")
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        Text(entity?.secondaryStatus ?? entity?.state.capitalized ?? "Unavailable")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let entity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .buttonStyle(.glass)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    if let current = entity?.currentTemperature {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CURRENT")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("\(current.formatted(.number.precision(.fractionLength(0...1))))\(entity?.temperatureUnit ?? "°")")
                                .font(.system(size: 46, weight: .bold, design: .rounded))
                        }
                    }

                    if let target = entity?.targetTemperature {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("TARGET")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity?.temperatureUnit ?? "°")")
                                .font(.system(size: 36, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                        }
                    }

                    Spacer()

                    if let entity, let target = entity.targetTemperature {
                        HStack(spacing: 12) {
                            Button {
                                let next = max(entity.minTemperature, target - entity.temperatureStep)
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
                            .buttonStyle(.glass)

                            Button {
                                let next = min(entity.maxTemperature, target + entity.temperatureStep)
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
                            .buttonStyle(.glass)
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        ThermostatCardView(
            card: LovelaceCardConfig(json: ["type": .string("thermostat"), "name": .string("Living Room")], idPrefix: "t"),
            store: AppStore()
        )
    }
}
