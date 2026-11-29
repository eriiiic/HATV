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
        case .switch, .inputBoolean, .automation, .humidifier, .remote:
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

        case .fan:
            let pct = entity.attributes["percentage"]?.intValue ?? (entity.isActive ? 100 : 0)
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
                        Spacer()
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
