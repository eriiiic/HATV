import HATVDesignSystem
import HATVModels
import SwiftUI

/// Home Assistant Climate More-Info panel featuring the signature 270° circular horseshoe dial
/// (`ha-state-control-climate-temperature`), target +/- buttons, HVAC modes, and Preset modes.
struct ClimateControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let accent = HAEntityColor.accent(for: entity)
        let minTemp = entity.minTemperature
        let maxTemp = max(minTemp + 1, entity.maxTemperature)
        let target = entity.targetTemperature ?? entity.currentTemperature ?? 20
        let progress = min(max((target - minTemp) / (maxTemp - minTemp), 0), 1)
        let presetModes = entity.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentPreset = entity.attributes["preset_mode"]?.stringValue

        HACardSurface(cornerRadius: 14, padding: 20) {
            HStack(alignment: .center, spacing: 32) {
                // HA Horseshoe Thermostat Dial (`HAStateControlCircularSlider`)
                ZStack {
                    Circle()
                        .trim(from: 0.14, to: 0.86)
                        .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    Circle()
                        .trim(from: 0.14, to: 0.14 + 0.72 * progress)
                        .stroke(
                            entity.isActive ? accent : Color.secondary,
                            style: StrokeStyle(lineWidth: 16, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 4) {
                        Text((entity.hvacAction ?? entity.state).replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.captionBold)
                            .foregroundStyle(entity.isActive ? accent : .secondary)

                        Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                            .font(HATypography.dialValue)
                            .foregroundStyle(.primary)

                        if let current = entity.currentTemperature {
                            Text("Room \(current.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 210, height: 210)

                // Stepper + HVAC Mode + Preset Controls
                VStack(alignment: .leading, spacing: 16) {
                    if entity.targetTemperature != nil {
                        HStack(spacing: 12) {
                            Button {
                                let next = max(minTemp, target - entity.temperatureStep)
                                setTemperature(next)
                            } label: {
                                Label("-\(entity.temperatureStep.formatted())°", systemImage: "minus")
                            }
                            .buttonStyle(HAPillButtonStyle())

                            Button {
                                let next = min(maxTemp, target + entity.temperatureStep)
                                setTemperature(next)
                            } label: {
                                Label("+\(entity.temperatureStep.formatted())°", systemImage: "plus")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent))
                        }
                    }

                    if !entity.hvacModes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("HVAC Mode")
                                .font(HATypography.captionBold)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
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
                                    .buttonStyle(HAPillButtonStyle(isSelected: isCurrent, tint: accent))
                                }
                            }
                        }
                    }

                    if !presetModes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Preset")
                                .font(HATypography.captionBold)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                ForEach(presetModes, id: \.self) { preset in
                                    Button(preset.replacingOccurrences(of: "_", with: " ").capitalized) {
                                        Task {
                                            await store.callService(
                                                domain: "climate",
                                                service: "set_preset_mode",
                                                entityIDs: [entity.entityID],
                                                data: ["preset_mode": .string(preset)]
                                            )
                                        }
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: currentPreset == preset, tint: .haPrimary))
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .focusSection()
    }

    private func setTemperature(_ value: Double) {
        Task {
            await store.callService(
                domain: "climate",
                service: "set_temperature",
                entityIDs: [entity.entityID],
                data: ["temperature": .number(value)]
            )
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
        .padding(32)
    }
}
