import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Alarm Control Panel mode selector with interactive TV numeric PIN keypad
/// when `code_format` is configured on the alarm entity.
struct AlarmControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    @State private var enteredPIN: String = ""

    private var requiresPIN: Bool {
        entity.attributes["code_format"]?.stringValue != nil
    }

    private let actions: [(title: String, stateMatch: String, service: String, symbol: String, tint: Color)] = [
        ("Disarm", "disarmed", "alarm_disarm", "shield.slash.fill", .secondary),
        ("Arm Home", "armed_home", "alarm_arm_home", "house.fill", .haSuccess),
        ("Arm Away", "armed_away", "alarm_arm_away", "figure.walk", .haPrimary),
        ("Arm Night", "armed_night", "alarm_arm_night", "moon.stars.fill", .haMediaPurple),
    ]

    var body: some View {
        HACardSurface(cornerRadius: 14, padding: 18) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    ForEach(actions, id: \.service) { item in
                        let isSelected = entity.state.lowercased() == item.stateMatch
                        Button {
                            Task {
                                var data: HAJSONObject = [:]
                                if !enteredPIN.isEmpty {
                                    data["code"] = .string(enteredPIN)
                                }
                                await store.callService(
                                    domain: "alarm_control_panel",
                                    service: item.service,
                                    entityIDs: [entity.entityID],
                                    data: data
                                )
                                enteredPIN = ""
                            }
                        } label: {
                            Label(item.title, systemImage: item.symbol)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: item.tint))
                    }
                    Spacer()
                }
                .focusSection()

                if requiresPIN {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Security PIN", systemImage: "keypad.fill")
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                            Text(enteredPIN.isEmpty ? "Enter PIN before Disarm / Arm" : String(repeating: "●", count: enteredPIN.count))
                                .font(HATypography.callout.monospacedDigit())
                                .foregroundStyle(enteredPIN.isEmpty ? Color.secondary : Color.haPrimary)
                            Spacer()
                            if !enteredPIN.isEmpty {
                                Button("Clear") {
                                    enteredPIN = ""
                                }
                                .buttonStyle(HAPillButtonStyle())
                            }
                        }

                        HStack(spacing: 8) {
                            ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], id: \.self) { digit in
                                Button(digit) {
                                    if enteredPIN.count < 12 {
                                        enteredPIN.append(digit)
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle())
                            }
                            Button {
                                if !enteredPIN.isEmpty {
                                    enteredPIN.removeLast()
                                }
                            } label: {
                                Image(systemName: "delete.left.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .focusSection()
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AlarmControlView(
            entity: HAEntitySnapshot(
                entityID: "alarm_control_panel.home",
                state: "armed_home",
                attributes: ["code_format": .string("number")]
            ),
            store: AppStore()
        )
        .padding(32)
    }
}
