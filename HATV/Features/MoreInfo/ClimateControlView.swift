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
        let isWaterHeater = entity.domain == .waterHeater
        let svcDomain = isWaterHeater ? "water_heater" : "climate"
        let minTemp = entity.minTemperature
        let maxTemp = max(minTemp + 1, entity.maxTemperature)
        let step = entity.temperatureStep
        let dualLow = entity.targetTemperatureLow
        let dualHigh = entity.targetTemperatureHigh
        let isDualSetpoint = entity.targetTemperature == nil && dualLow != nil && dualHigh != nil
        let target = entity.targetTemperature ?? entity.currentTemperature ?? 20
        let startProgress: Double = isDualSetpoint
            ? min(max(((dualLow ?? minTemp) - minTemp) / (maxTemp - minTemp), 0), 1)
            : 0
        let endProgress: Double = isDualSetpoint
            ? min(max(((dualHigh ?? maxTemp) - minTemp) / (maxTemp - minTemp), startProgress), 1)
            : min(max((target - minTemp) / (maxTemp - minTemp), 0), 1)
        let presetModes = entity.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentPreset = entity.attributes["preset_mode"]?.stringValue
        let waterOps = entity.attributes["operation_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentWaterOp = entity.attributes["operation_mode"]?.stringValue ?? entity.state

        HACardSurface(cornerRadius: 14, padding: 20) {
            HStack(alignment: .center, spacing: 32) {
                // HA Horseshoe Thermostat Dial (`HAStateControlCircularSlider`)
                ZStack {
                    Circle()
                        .trim(from: 0.14, to: 0.86)
                        .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(90))

                    Circle()
                        .trim(
                            from: 0.14 + 0.72 * startProgress,
                            to: max(0.15 + 0.72 * startProgress, 0.14 + 0.72 * endProgress)
                        )
                        .stroke(
                            entity.isActive ? accent : Color.secondary,
                            style: StrokeStyle(lineWidth: 16, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 4) {
                        Text((entity.hvacAction ?? entity.state).replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.captionBold)
                            .foregroundStyle(entity.isActive ? accent : Color.secondary)

                        if let low = dualLow, let high = dualHigh, isDualSetpoint {
                            Text("\(low.formatted(.number.precision(.fractionLength(0...1))))–\(high.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(HATypography.entityValue)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                        } else {
                            Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(HATypography.dialValue)
                                .foregroundStyle(Color.primary)
                        }

                        if let current = entity.currentTemperature {
                            Text("Current \(current.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
                .frame(width: 210, height: 210)

                // Stepper + HVAC Mode + Preset Controls
                VStack(alignment: .leading, spacing: 16) {
                    if let low = dualLow, let high = dualHigh, isDualSetpoint {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Text("Heat Low")
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.haClimateHeat)
                                    .frame(width: 84, alignment: .leading)
                                Button {
                                    setDualTemperature(low: max(minTemp, low - step), high: high)
                                } label: {
                                    Label("-\(step.formatted())°", systemImage: "minus")
                                }
                                .buttonStyle(HAPillButtonStyle())

                                Button {
                                    setDualTemperature(low: min(high - step, low + step), high: high)
                                } label: {
                                    Label("+\(step.formatted())°", systemImage: "plus")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haClimateHeat))
                            }

                            HStack(spacing: 10) {
                                Text("Cool High")
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.haClimateCool)
                                    .frame(width: 84, alignment: .leading)
                                Button {
                                    setDualTemperature(low: low, high: max(low + step, high - step))
                                } label: {
                                    Label("-\(step.formatted())°", systemImage: "minus")
                                }
                                .buttonStyle(HAPillButtonStyle())

                                Button {
                                    setDualTemperature(low: low, high: min(maxTemp, high + step))
                                } label: {
                                    Label("+\(step.formatted())°", systemImage: "plus")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haClimateCool))
                            }
                        }
                    } else if entity.targetTemperature != nil {
                        HStack(spacing: 12) {
                            Button {
                                let next = max(minTemp, target - step)
                                setSingleTemperature(next, domain: svcDomain)
                            } label: {
                                Label("-\(step.formatted())°", systemImage: "minus")
                            }
                            .buttonStyle(HAPillButtonStyle())

                            Button {
                                let next = min(maxTemp, target + step)
                                setSingleTemperature(next, domain: svcDomain)
                            } label: {
                                Label("+\(step.formatted())°", systemImage: "plus")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent))
                        }
                    }

                    if isWaterHeater, !waterOps.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Operation Mode")
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(waterOps, id: \.self) { op in
                                        let isCurrent = currentWaterOp.lowercased() == op.lowercased()
                                        Button(op.replacingOccurrences(of: "_", with: " ").capitalized) {
                                            Task {
                                                await store.callService(
                                                    domain: "water_heater",
                                                    service: "set_operation_mode",
                                                    entityIDs: [entity.entityID],
                                                    data: ["operation_mode": .string(op)]
                                                )
                                            }
                                        }
                                        .buttonStyle(HAPillButtonStyle(isSelected: isCurrent, tint: accent))
                                    }
                                }
                            }
                        }
                    } else if !entity.hvacModes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("HVAC Mode")
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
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
                    }

                    if !isWaterHeater, !presetModes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Preset")
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .focusSection()
    }

    private func setSingleTemperature(_ value: Double, domain: String) {
        Task {
            await store.callService(
                domain: domain,
                service: "set_temperature",
                entityIDs: [entity.entityID],
                data: ["temperature": .number(value)]
            )
        }
    }

    private func setDualTemperature(low: Double, high: Double) {
        Task {
            await store.callService(
                domain: "climate",
                service: "set_temperature",
                entityIDs: [entity.entityID],
                data: [
                    "target_temp_low": .number(low),
                    "target_temp_high": .number(high),
                ]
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
