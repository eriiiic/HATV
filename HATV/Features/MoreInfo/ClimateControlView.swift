import HATVDesignSystem
import HATVModels
import SwiftUI

/// Rich tvOS Climate control panel with large temperature display, +/- steppers, and HVAC mode switcher.
struct ClimateControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let accent = HAEntityColor.accent(for: entity)

        VStack(alignment: .leading, spacing: 26) {
            HATVGlassPanel(tint: accent) {
                HStack(spacing: 36) {
                    if let current = entity.currentTemperature {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CURRENT")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("\(current.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                        }
                    }

                    if let target = entity.targetTemperature {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("TARGET")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                        }
                    }

                    Spacer()

                    if let target = entity.targetTemperature {
                        HStack(spacing: 18) {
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
                                Label("Cooler", systemImage: "minus")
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
                                Label("Warmer", systemImage: "plus")
                            }
                            .buttonStyle(.glassProminent)
                            .tint(accent)
                        }
                    }
                }
            }
            .focusSection()

            if !entity.hvacModes.isEmpty {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("HVAC Mode")
                            .font(.headline)

                        HStack(spacing: 14) {
                            ForEach(entity.hvacModes, id: \.self) { mode in
                                let isCurrent = entity.state.lowercased() == mode.lowercased()
                                Button(mode.replacingOccurrences(of: "_", with: " ").capitalized) {
                                    Task {
                                        await store.callService(
                                            domain: "climate",
                                            service: "set_hvac_mode",
                                            entityIDs: [entity.entityID],
                                            data: ["hvac_mode": .string(mode)]
                                        )
                                    }
                                }
                                .buttonStyle(.glass)
                                .tint(isCurrent ? accent : .clear)
                            }
                        }
                    }
                }
                .focusSection()
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        ClimateControlView(
            entity: HAEntitySnapshot(
                entityID: "climate.living",
                state: "heat",
                attributes: [
                    "current_temperature": .number(20.5),
                    "temperature": .number(22.0),
                    "hvac_modes": .array([.string("off"), .string("heat"), .string("cool"), .string("auto")]),
                ]
            ),
            store: AppStore()
        )
        .padding(40)
    }
}
