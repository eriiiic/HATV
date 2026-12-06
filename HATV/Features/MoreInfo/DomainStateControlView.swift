import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Home Assistant state control panel (`HAStateControlToggle` + Number + Select + Fan + Vacuum)
/// ensuring switches, fans, numbers, selects, scenes, scripts, buttons, and vacuums all render rich native controls.
struct DomainStateControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let accent = HAEntityColor.accent(for: entity)

        switch entity.domain {
        case .switch, .inputBoolean, .automation, .remote, .siren:
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 20) {
                    Button {
                        Task { await store.callService(domain: "homeassistant", service: "toggle", entityIDs: [entity.entityID]) }
                    } label: {
                        Label(entity.isActive ? "Turn Off" : "Turn On", systemImage: "power")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: accent))

                    Button {
                        Task { await store.callService(domain: "homeassistant", service: "turn_on", entityIDs: [entity.entityID]) }
                    } label: {
                        Text("On")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        Task { await store.callService(domain: "homeassistant", service: "turn_off", entityIDs: [entity.entityID]) }
                    } label: {
                        Text("Off")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Spacer()
                }
            }
            .focusSection()

        case .humidifier:
            let targetHumidity = entity.attributes["humidity"]?.intValue ?? 50
            let minH = entity.attributes["min_humidity"]?.intValue ?? 20
            let maxH = entity.attributes["max_humidity"]?.intValue ?? 80
            let modes = entity.attributes["available_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let currentMode = entity.attributes["mode"]?.stringValue
            HACardSurface(cornerRadius: 14, padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.callService(domain: "humidifier", service: "toggle", entityIDs: [entity.entityID]) }
                        } label: {
                            Label(entity.isActive ? "Turn Off" : "Turn On", systemImage: "humidity.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haInfo))

                        Button {
                            let next = max(minH, targetHumidity - 5)
                            Task {
                                await store.callService(
                                    domain: "humidifier",
                                    service: "set_humidity",
                                    entityIDs: [entity.entityID],
                                    data: ["humidity": .number(Double(next))]
                                )
                            }
                        } label: {
                            Label("-5%", systemImage: "minus")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Text("Target \(targetHumidity)%")
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(Color.primary)

                        Button {
                            let next = min(maxH, targetHumidity + 5)
                            Task {
                                await store.callService(
                                    domain: "humidifier",
                                    service: "set_humidity",
                                    entityIDs: [entity.entityID],
                                    data: ["humidity": .number(Double(next))]
                                )
                            }
                        } label: {
                            Label("+5%", systemImage: "plus")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haInfo))

                        Spacer()
                    }

                    if !modes.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(modes, id: \.self) { mode in
                                    Button(mode.replacingOccurrences(of: "_", with: " ").capitalized) {
                                        Task {
                                            await store.callService(
                                                domain: "humidifier",
                                                service: "set_mode",
                                                entityIDs: [entity.entityID],
                                                data: ["mode": .string(mode)]
                                            )
                                        }
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: currentMode == mode, tint: .haInfo))
                                }
                            }
                        }
                    }
                }
            }
            .focusSection()

        case .fan:
            let pct = entity.attributes["percentage"]?.intValue ?? (entity.isActive ? 100 : 0)
            let presets = entity.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let activePreset = entity.attributes["preset_mode"]?.stringValue
            let oscillating = entity.attributes["oscillating"]?.boolValue
            HACardSurface(cornerRadius: 14, padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.callService(domain: "fan", service: "toggle", entityIDs: [entity.entityID]) }
                        } label: {
                            Label(entity.isActive ? "Turn Off" : "Turn On", systemImage: "fan.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haAccent))

                        ForEach([25, 50, 75, 100], id: \.self) { speed in
                            Button("\(speed)%") {
                                Task {
                                    await store.callService(
                                        domain: "fan",
                                        service: "set_percentage",
                                        entityIDs: [entity.entityID],
                                        data: ["percentage": .number(Double(speed))]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: pct == speed, tint: .haAccent))
                        }

                        if let oscillating {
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
                                Label("Oscillate", systemImage: "arrow.left.and.right")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: oscillating, tint: .haAccent))
                        }

                        Spacer()
                    }

                    if !presets.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.self) { preset in
                                    Button(preset.replacingOccurrences(of: "_", with: " ").capitalized) {
                                        Task {
                                            await store.callService(
                                                domain: "fan",
                                                service: "set_preset_mode",
                                                entityIDs: [entity.entityID],
                                                data: ["preset_mode": .string(preset)]
                                            )
                                        }
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: activePreset == preset, tint: .haPrimary))
                                }
                            }
                        }
                    }
                }
            }
            .focusSection()

        case .valve:
            let pos = entity.currentPosition
            let supportsPosition = ((entity.attributes["supported_features"]?.intValue ?? 0) & 4) != 0 || pos != nil
            HACardSurface(cornerRadius: 14, padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.callService(domain: "valve", service: "open_valve", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Open", systemImage: "drop.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haInfo))

                        Button {
                            Task { await store.callService(domain: "valve", service: "stop_valve", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button {
                            Task { await store.callService(domain: "valve", service: "close_valve", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Close", systemImage: "xmark.circle")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Spacer()
                    }

                    if supportsPosition {
                        HStack(spacing: 8) {
                            ForEach([0, 25, 50, 75, 100], id: \.self) { level in
                                Button("\(level)%") {
                                    Task {
                                        await store.callService(
                                            domain: "valve",
                                            service: "set_valve_position",
                                            entityIDs: [entity.entityID],
                                            data: ["position": .number(Double(level))]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: pos == level, tint: .haInfo))
                            }
                        }
                    }
                }
            }
            .focusSection()

        case .scene, .script, .button, .inputButton:
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack {
                    Button {
                        Task { await store.performPrimaryAction(for: entity) }
                    } label: {
                        Label("Activate \(entity.friendlyName)", systemImage: HAIconResolver.symbolName(for: entity))
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    Spacer()
                }
            }
            .focusSection()

        case .vacuum:
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 10) {
                    Button {
                        Task { await store.callService(domain: "vacuum", service: "start", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Start", systemImage: "play.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haSuccess))

                    Button {
                        Task { await store.callService(domain: "vacuum", service: "pause", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        Task { await store.callService(domain: "vacuum", service: "return_to_base", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Dock", systemImage: "house.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Spacer()
                }
            }
            .focusSection()

        case .lawnMower:
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 10) {
                    Button {
                        Task { await store.callService(domain: "lawn_mower", service: "start_mowing", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Start Mowing", systemImage: "play.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haSuccess))

                    Button {
                        Task { await store.callService(domain: "lawn_mower", service: "pause", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        Task { await store.callService(domain: "lawn_mower", service: "dock", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Dock", systemImage: "house.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Spacer()
                }
            }
            .focusSection()

        case .timer:
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 10) {
                    Button {
                        Task { await store.callService(domain: "timer", service: "start", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Start", systemImage: "play.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.state == "active", tint: .haPrimary))

                    Button {
                        Task { await store.callService(domain: "timer", service: "pause", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        Task { await store.callService(domain: "timer", service: "cancel", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Spacer()
                }
            }
            .focusSection()

        case .update:
            let installed = entity.attributes["installed_version"]?.stringValue
            let latest = entity.attributes["latest_version"]?.stringValue
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entity.isActive ? "Update Available" : "Up to Date")
                            .font(HATypography.cardTitle)
                        if let installed, let latest {
                            Text("\(installed) → \(latest)")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }

                    Spacer()

                    if entity.isActive {
                        Button {
                            store.requestConfirmation(
                                title: "Install Update on \(entity.friendlyName)?",
                                message: latest.map { "Upgrade to version \($0)." } ?? "This may restart the target service or device.",
                                confirmTitle: "Install Update",
                                isDestructive: false
                            ) {
                                await store.callService(domain: "update", service: "install", entityIDs: [entity.entityID])
                            }
                        } label: {
                            Label("Install Update", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    }
                }
            }
            .focusSection()

        case .number, .inputNumber:
            let step = entity.attributes["step"]?.doubleValue ?? 1.0
            let minVal = entity.attributes["min"]?.doubleValue ?? 0.0
            let maxVal = entity.attributes["max"]?.doubleValue ?? 100.0
            let current = entity.numericState ?? minVal
            let svcDomain = entity.domain == .number ? "number" : "input_number"
            HACardSurface(cornerRadius: 14, padding: 18) {
                HStack(spacing: 12) {
                    Button {
                        let next = max(minVal, current - step)
                        Task {
                            await store.callService(
                                domain: svcDomain,
                                service: "set_value",
                                entityIDs: [entity.entityID],
                                data: ["value": .number(next)]
                            )
                        }
                    } label: {
                        Label("-\(step.formatted())", systemImage: "minus")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        let next = min(maxVal, current + step)
                        Task {
                            await store.callService(
                                domain: svcDomain,
                                service: "set_value",
                                entityIDs: [entity.entityID],
                                data: ["value": .number(next)]
                            )
                        }
                    } label: {
                        Label("+\(step.formatted())", systemImage: "plus")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                    Spacer()
                }
            }
            .focusSection()

        case .select, .inputSelect:
            let options = entity.attributes["options"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let svcDomain = entity.domain == .select ? "select" : "input_select"
            if !options.isEmpty {
                HACardSurface(cornerRadius: 14, padding: 18) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(options, id: \.self) { opt in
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
                }
                .focusSection()
            }

        default:
            EmptyView()
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        DomainStateControlView(entity: HAEntitySnapshot(entityID: "switch.outlet", state: "on"), store: AppStore())
            .padding(32)
    }
}
