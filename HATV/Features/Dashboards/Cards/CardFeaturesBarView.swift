import Charts
import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant's inline `hui-card-features` controls and synthesized HACS `custom:mushroom-*`
/// inline controls at the bottom of `tile`, `thermostat`, and `mushroom-*` cards.
struct CardFeaturesBarView: View {
    let features: [LovelaceCardFeature]
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let accent = HAEntityColor.accent(for: entity)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(features) { feature in
                featureRow(feature, accent: accent)
            }
        }
        .focusSection()
    }

    @ViewBuilder
    private func featureRow(_ feature: LovelaceCardFeature, accent: Color) -> some View {
        switch feature {
        case .toggle:
            HStack(spacing: 8) {
                Button {
                    Task { await store.callService(domain: "homeassistant", service: "turn_on", entityIDs: [entity.entityID]) }
                } label: {
                    Text("On").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: accent))

                Button {
                    Task { await store.callService(domain: "homeassistant", service: "turn_off", entityIDs: [entity.entityID]) }
                } label: {
                    Text("Off").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle(isSelected: !entity.isActive, tint: .secondary))
            }

        case .button(let actionName):
            Button {
                Task { await store.performPrimaryAction(for: entity) }
            } label: {
                Text(actionName ?? "Press")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent))

        case .lightBrightness:
            let pct = entity.brightnessPercent ?? (entity.isActive ? 100 : 0)
            HStack(spacing: 6) {
                ForEach([10, 35, 65, 100], id: \.self) { level in
                    Button("\(level)%") {
                        Task {
                            await store.callService(
                                domain: "light",
                                service: "turn_on",
                                entityIDs: [entity.entityID],
                                data: ["brightness_pct": .number(Double(level))]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: abs(pct - level) <= 12 && entity.isActive, tint: accent))
                }
            }

        case .lightColorTemp:
            HStack(spacing: 6) {
                ForEach([("Warm", 2700), ("Neutral", 4000), ("Day", 5500)], id: \.1) { item in
                    Button(item.0) {
                        Task {
                            await store.callService(
                                domain: "light",
                                service: "turn_on",
                                entityIDs: [entity.entityID],
                                data: ["color_temp_kelvin": .number(Double(item.1))]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle())
                }
            }

        case .coverOpenClose:
            HStack(spacing: 6) {
                Button {
                    Task { await store.callService(domain: "cover", service: "open_cover", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "chevron.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle(tint: .haInfo))

                Button {
                    Task { await store.callService(domain: "cover", service: "stop_cover", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle())

                Button {
                    Task { await store.callService(domain: "cover", service: "close_cover", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "chevron.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle())
            }

        case .coverPosition:
            HStack(spacing: 6) {
                ForEach([0, 25, 50, 75, 100], id: \.self) { pos in
                    Button("\(pos)%") {
                        Task {
                            await store.callService(
                                domain: "cover",
                                service: "set_cover_position",
                                entityIDs: [entity.entityID],
                                data: ["position": .number(Double(pos))]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.currentPosition == pos, tint: .haInfo))
                }
            }

        case .coverTiltPosition:
            let currentTilt = entity.attributes["current_tilt_position"]?.intValue
            HStack(spacing: 6) {
                ForEach([0, 50, 100], id: \.self) { tilt in
                    Button("Tilt \(tilt)%") {
                        Task {
                            await store.callService(
                                domain: "cover",
                                service: "set_cover_tilt_position",
                                entityIDs: [entity.entityID],
                                data: ["tilt_position": .number(Double(tilt))]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: currentTilt == tilt, tint: .haInfo))
                }
            }

        case .targetTemperature:
            if let target = entity.targetTemperature {
                HStack(spacing: 8) {
                    Button {
                        let next = max(entity.minTemperature, target - entity.temperatureStep)
                        Task {
                            await store.callService(
                                domain: entity.domain == .waterHeater ? "water_heater" : "climate",
                                service: "set_temperature",
                                entityIDs: [entity.entityID],
                                data: ["temperature": .number(next)]
                            )
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                        .font(HATypography.captionBold.monospacedDigit())
                        .frame(maxWidth: .infinity)

                    Button {
                        let next = min(entity.maxTemperature, target + entity.temperatureStep)
                        Task {
                            await store.callService(
                                domain: entity.domain == .waterHeater ? "water_heater" : "climate",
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
            } else if let low = entity.targetTemperatureLow, let high = entity.targetTemperatureHigh {
                HStack(spacing: 6) {
                    Button("-") {
                        Task {
                            await store.callService(
                                domain: "climate",
                                service: "set_temperature",
                                entityIDs: [entity.entityID],
                                data: [
                                    "target_temp_low": .number(max(entity.minTemperature, low - entity.temperatureStep)),
                                    "target_temp_high": .number(high),
                                ]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Text("\(low.formatted(.number.precision(.fractionLength(0...1))))–\(high.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                        .font(HATypography.captionBold.monospacedDigit())
                        .frame(maxWidth: .infinity)

                    Button("+") {
                        Task {
                            await store.callService(
                                domain: "climate",
                                service: "set_temperature",
                                entityIDs: [entity.entityID],
                                data: [
                                    "target_temp_low": .number(low),
                                    "target_temp_high": .number(min(entity.maxTemperature, high + entity.temperatureStep)),
                                ]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent))
                }
            }

        case .targetHumidity:
            let currentTarget = entity.attributes["humidity"]?.intValue ?? 50
            let minHum = entity.attributes["min_humidity"]?.intValue ?? 30
            let maxHum = entity.attributes["max_humidity"]?.intValue ?? 80
            HStack(spacing: 8) {
                Button {
                    let next = max(minHum, currentTarget - 5)
                    Task {
                        await store.callService(
                            domain: "humidifier",
                            service: "set_humidity",
                            entityIDs: [entity.entityID],
                            data: ["humidity": .number(Double(next))]
                        )
                    }
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(HAPillButtonStyle())

                Text("\(currentTarget)%")
                    .font(HATypography.captionBold.monospacedDigit())
                    .frame(maxWidth: .infinity)

                Button {
                    let next = min(maxHum, currentTarget + 5)
                    Task {
                        await store.callService(
                            domain: "humidifier",
                            service: "set_humidity",
                            entityIDs: [entity.entityID],
                            data: ["humidity": .number(Double(next))]
                        )
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haInfo))
            }

        case .climateHvacModes(let configured):
            let modes = configured.isEmpty ? entity.hvacModes : configured
            if !modes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(modes, id: \.self) { mode in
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
                            .buttonStyle(HAPillButtonStyle(isSelected: entity.state.lowercased() == mode.lowercased(), tint: accent))
                        }
                    }
                }
            }

        case .climatePresetModes(let configured):
            let presets = configured.isEmpty
                ? (entity.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? [])
                : configured
            let current = entity.attributes["preset_mode"]?.stringValue
            if !presets.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(presets, id: \.self) { preset in
                            Button(preset.capitalized) {
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_preset_mode",
                                        entityIDs: [entity.entityID],
                                        data: ["preset_mode": .string(preset)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: current == preset, tint: .haPrimary))
                        }
                    }
                }
            }

        case .climateFanModes(let configured):
            let fanModes = configured.isEmpty
                ? (entity.attributes["fan_modes"]?.arrayValue?.compactMap(\.stringValue) ?? [])
                : configured
            let currentFanMode = entity.attributes["fan_mode"]?.stringValue
            if !fanModes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(fanModes, id: \.self) { fanMode in
                            Button(fanMode.capitalized) {
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_fan_mode",
                                        entityIDs: [entity.entityID],
                                        data: ["fan_mode": .string(fanMode)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: currentFanMode == fanMode, tint: .haAccent))
                        }
                    }
                }
            }

        case .fanSpeed:
            let currentPct = entity.attributes["percentage"]?.intValue ?? (entity.isActive ? 100 : 0)
            HStack(spacing: 6) {
                ForEach([0, 33, 66, 100], id: \.self) { pct in
                    Button("\(pct)%") {
                        Task {
                            await store.callService(
                                domain: "fan",
                                service: "set_percentage",
                                entityIDs: [entity.entityID],
                                data: ["percentage": .number(Double(pct))]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: abs(currentPct - pct) <= 10 && (pct > 0 ? entity.isActive : !entity.isActive), tint: .haAccent))
                }
            }

        case .fanOscillate:
            let oscillating = entity.attributes["oscillating"]?.boolValue ?? false
            Button {
                Task {
                    await store.callService(
                        domain: "fan",
                        service: "oscillate",
                        entityIDs: [entity.entityID],
                        data: ["oscillating": .bool(!oscillating)]
                    )
                }
            } label: {
                Label(oscillating ? "Oscillating" : "Oscillate", systemImage: "arrow.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(HAPillButtonStyle(isSelected: oscillating, tint: .haAccent))

        case .mediaPlayerPlayback:
            let playing = entity.state.lowercased() == "playing"
            HStack(spacing: 8) {
                Button {
                    Task { await store.callService(domain: "media_player", service: "media_previous_track", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "backward.fill")
                }
                .buttonStyle(HAPillButtonStyle())

                Button {
                    Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: playing, tint: .haMediaPurple))

                Button {
                    Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "forward.fill")
                }
                .buttonStyle(HAPillButtonStyle())
            }

        case .mediaPlayerVolumeButtons:
            HStack(spacing: 8) {
                Button {
                    Task { await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "speaker.wave.1.fill")
                }
                .buttonStyle(HAPillButtonStyle())

                Button {
                    Task { await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "speaker.wave.3.fill")
                }
                .buttonStyle(HAPillButtonStyle())
            }

        case .alarmModes(let configured):
            let modes = configured.isEmpty ? ["disarmed", "armed_home", "armed_away"] : configured
            let requiresCodeForDisarm = entity.attributes["code_format"]?.stringValue != nil
            let requiresCodeForArm = entity.attributes["code_arm_required"]?.boolValue == true
            HStack(spacing: 6) {
                ForEach(modes.prefix(4), id: \.self) { mode in
                    let svc: String = switch mode {
                    case "armed_home": "alarm_arm_home"
                    case "armed_away": "alarm_arm_away"
                    case "armed_night": "alarm_arm_night"
                    case "armed_vacation": "alarm_arm_vacation"
                    default: "alarm_disarm"
                    }
                    let needsPIN = (svc == "alarm_disarm") ? requiresCodeForDisarm : requiresCodeForArm
                    Button(mode.replacingOccurrences(of: "armed_", with: "").capitalized) {
                        if needsPIN {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } else {
                            Task { await store.callService(domain: "alarm_control_panel", service: svc, entityIDs: [entity.entityID]) }
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.state.lowercased() == mode.lowercased(), tint: accent))
                }
            }

        case .lockCommands:
            let locked = entity.state.lowercased() == "locked"
            let needsCode = entity.attributes["code_format"]?.stringValue != nil
            HStack(spacing: 8) {
                Button {
                    if needsCode {
                        store.moreInfoPresentation = .init(entityID: entity.entityID)
                    } else {
                        Task {
                            await store.callService(
                                domain: "lock",
                                service: locked ? "unlock" : "lock",
                                entityIDs: [entity.entityID]
                            )
                        }
                    }
                } label: {
                    Label(locked ? "Unlock" : "Lock", systemImage: locked ? "lock.open.fill" : "lock.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle(isSelected: !locked, tint: locked ? .haSuccess : .haWarning))
            }

        case .vacuumCommands:
            HStack(spacing: 6) {
                Button {
                    Task { await store.callService(domain: "vacuum", service: "start", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haSuccess))

                Button {
                    Task { await store.callService(domain: "vacuum", service: "pause", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "pause.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle())

                Button {
                    Task { await store.callService(domain: "vacuum", service: "return_to_base", entityIDs: [entity.entityID]) }
                } label: {
                    Image(systemName: "house.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(HAPillButtonStyle())
            }

        case .vacuumFanSpeed:
            let fanSpeeds = entity.attributes["fan_speed_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let currentFanSpeed = entity.attributes["fan_speed"]?.stringValue
            if !fanSpeeds.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(fanSpeeds.prefix(5), id: \.self) { speed in
                            Button(speed.capitalized) {
                                Task {
                                    await store.callService(
                                        domain: "vacuum",
                                        service: "set_fan_speed",
                                        entityIDs: [entity.entityID],
                                        data: ["fan_speed": .string(speed)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: currentFanSpeed == speed, tint: .haAccent))
                        }
                    }
                }
            }

        case .counterActions:
            HStack(spacing: 6) {
                Button("-") {
                    Task { await store.callService(domain: "counter", service: "decrement", entityIDs: [entity.entityID]) }
                }
                .buttonStyle(HAPillButtonStyle())

                Button("Reset") {
                    Task { await store.callService(domain: "counter", service: "reset", entityIDs: [entity.entityID]) }
                }
                .buttonStyle(HAPillButtonStyle())

                Button("+") {
                    Task { await store.callService(domain: "counter", service: "increment", entityIDs: [entity.entityID]) }
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
            }

        case .updateActions:
            if entity.isActive {
                HStack(spacing: 6) {
                    Button {
                        Task { await store.callService(domain: "update", service: "install", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Install Update", systemImage: "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haInfo))
                }
            }

        case .selectOptions(let configured):
            let opts = configured.isEmpty
                ? (entity.attributes["options"]?.arrayValue?.compactMap(\.stringValue) ?? [])
                : configured
            let svcDomain = entity.domain == .select ? "select" : "input_select"
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(opts.prefix(5), id: \.self) { opt in
                        Button(opt) {
                            Task {
                                await store.callService(
                                    domain: svcDomain,
                                    service: "select_option",
                                    entityIDs: [entity.entityID],
                                    data: ["option": .string(opt)]
                                )
                            }
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.state == opt, tint: .haPrimary))
                    }
                }
            }

        case .numericInput:
            let step = entity.attributes["step"]?.doubleValue ?? 1
            let minVal = entity.attributes["min"]?.doubleValue ?? -100_000
            let maxVal = entity.attributes["max"]?.doubleValue ?? 100_000
            let current = entity.numericState ?? 0
            let svcDomain = entity.domain == .number ? "number" : "input_number"
            HStack(spacing: 8) {
                Button("-") {
                    let next = max(minVal, current - step)
                    Task {
                        await store.callService(
                            domain: svcDomain,
                            service: "set_value",
                            entityIDs: [entity.entityID],
                            data: ["value": .number(next)]
                        )
                    }
                }
                .buttonStyle(HAPillButtonStyle())

                Text(entity.formattedState)
                    .font(HATypography.captionBold.monospacedDigit())
                    .frame(maxWidth: .infinity)

                Button("+") {
                    let next = min(maxVal, current + step)
                    Task {
                        await store.callService(
                            domain: svcDomain,
                            service: "set_value",
                            entityIDs: [entity.entityID],
                            data: ["value": .number(next)]
                        )
                    }
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
            }

        case .barGauge(let minVal, let maxVal):
            let val = min(max(entity.numericState ?? minVal, minVal), maxVal)
            let ratio = maxVal > minVal ? (val - minVal) / (maxVal - minVal) : 0
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    Capsule().fill(accent).frame(width: geo.size.width * CGFloat(ratio))
                }
            }
            .frame(height: 10)

        case .trendGraph(let hours):
            let key = "\(entity.entityID)#\(hours)"
            let samples = store.historyCache[key] ?? []
            Group {
                if samples.count >= 2 {
                    Chart(samples) { pt in
                        LineMark(x: .value("T", pt.timestamp), y: .value("V", pt.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(accent)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 36)
                } else {
                    Color.clear.frame(height: 4)
                }
            }
            .task(id: key) {
                await store.loadHistoryIfNeeded(for: entity.entityID, hours: hours)
            }

        case .unknown:
            EmptyView()
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CardFeaturesBarView(
            features: [.lightBrightness],
            entity: HAEntitySnapshot(entityID: "light.living", state: "on", attributes: ["brightness": .number(180)]),
            store: AppStore()
        )
        .frame(width: 340)
    }
}
