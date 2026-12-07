import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Alarm Control Panel mode selector with interactive TV numeric PIN keypad
/// when `code_format` is configured on the alarm entity.
struct AlarmControlView: View {
    private struct AlarmActionSpec: Identifiable {
        var id: String { service }
        let title: String
        let stateMatch: String
        let service: String
        let symbol: String
        let tint: Color
        let featureBit: Int?
    }

    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    @State private var enteredPIN: String = ""

    private var codeFormat: String? {
        entity.attributes["code_format"]?.stringValue
    }

    private var requiresCodeForArm: Bool {
        entity.attributes["code_arm_required"]?.boolValue ?? (codeFormat != nil)
    }

    private static let allSpecs: [AlarmActionSpec] = [
        .init(title: "Disarm", stateMatch: "disarmed", service: "alarm_disarm", symbol: "shield.slash.fill", tint: .secondary, featureBit: nil),
        .init(title: "Arm Home", stateMatch: "armed_home", service: "alarm_arm_home", symbol: "house.fill", tint: .haSuccess, featureBit: 1),
        .init(title: "Arm Away", stateMatch: "armed_away", service: "alarm_arm_away", symbol: "figure.walk", tint: .haPrimary, featureBit: 2),
        .init(title: "Arm Night", stateMatch: "armed_night", service: "alarm_arm_night", symbol: "moon.stars.fill", tint: .haMediaPurple, featureBit: 4),
        .init(title: "Vacation", stateMatch: "armed_vacation", service: "alarm_arm_vacation", symbol: "airplane", tint: .haAccent, featureBit: 32),
        .init(title: "Custom Bypass", stateMatch: "armed_custom_bypass", service: "alarm_arm_custom_bypass", symbol: "shield.lefthalf.filled", tint: .haWarning, featureBit: 16),
    ]

    private var availableActions: [AlarmActionSpec] {
        let mask = entity.attributes["supported_features"]?.intValue ?? 0
        guard mask > 0 else {
            return Array(Self.allSpecs.prefix(4))
        }
        return Self.allSpecs.filter { spec in
            guard let bit = spec.featureBit else { return true }
            return (mask & bit) != 0
        }
    }

    var body: some View {
        HACardSurface(cornerRadius: 20, padding: 24) {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Alarm Modes")
                        .font(HATypography.sectionTitle)
                        .foregroundStyle(Color.primary)

                    GlassEffectContainer(spacing: 12) {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                            spacing: 12
                        ) {
                            ForEach(availableActions) { item in
                                let isSelected = entity.state.lowercased() == item.stateMatch
                                let isDisarm = item.service == "alarm_disarm"
                                let needsCodeNow = codeFormat != nil && (isDisarm || requiresCodeForArm)
                                Button {
                                    triggerAlarmAction(item)
                                } label: {
                                    Label(item.title, systemImage: item.symbol)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: isSelected, tint: item.tint, minHeight: 64))
                                .disabled(needsCodeNow && enteredPIN.isEmpty)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()

                if let format = codeFormat {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label(format == "text" ? "Alarm Passcode" : "Security PIN", systemImage: "keypad.fill")
                                .font(HATypography.cardTitle)
                                .foregroundStyle(Color.primary)
                            Spacer()
                            if !enteredPIN.isEmpty {
                                Button("Clear") {
                                    enteredPIN = ""
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(minHeight: 52))
                            }
                        }

                        Text(enteredPIN.isEmpty ? "Enter code before Disarm / Arm" : String(repeating: "● ", count: enteredPIN.count).trimmingCharacters(in: .whitespaces))
                            .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(enteredPIN.isEmpty ? Color.secondary : Color.haPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: 36)

                        if format == "text" {
                            SecureField("Enter Alarm Password / Code", text: $enteredPIN)
                                .font(HATypography.body)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            let keypadRows: [[String]] = [
                                ["1", "2", "3"],
                                ["4", "5", "6"],
                                ["7", "8", "9"],
                                ["C", "0", "⌫"],
                            ]
                            GlassEffectContainer(spacing: 10) {
                                VStack(spacing: 10) {
                                    ForEach(keypadRows, id: \.self) { row in
                                        HStack(spacing: 10) {
                                            ForEach(row, id: \.self) { key in
                                                Button {
                                                    handleKeypadTap(key)
                                                } label: {
                                                    if key == "⌫" {
                                                        Image(systemName: "delete.left.fill")
                                                            .frame(width: 96, height: 58)
                                                    } else {
                                                        Text(key)
                                                            .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                                                            .frame(width: 96, height: 58)
                                                    }
                                                }
                                                .buttonStyle(HATVGlassControlButtonStyle(minHeight: 58))
                                                .accessibilityLabel(key == "⌫" ? "Delete Digit" : (key == "C" ? "Clear" : key))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: 340)
                    .focusSection()
                }
            }
        }
    }

    private func handleKeypadTap(_ key: String) {
        switch key {
        case "C":
            enteredPIN = ""
        case "⌫":
            if !enteredPIN.isEmpty {
                enteredPIN.removeLast()
            }
        default:
            if enteredPIN.count < 16 {
                enteredPIN.append(key)
            }
        }
    }

    private func triggerAlarmAction(_ item: AlarmActionSpec) {
        let pinSnapshot = enteredPIN
        if item.service == "alarm_disarm" && codeFormat == nil {
            store.requestConfirmation(
                title: "Disarm \(entity.friendlyName)?",
                message: "Confirm disarming your Home Assistant alarm panel.",
                confirmTitle: "Disarm",
                isDestructive: true
            ) {
                await store.callService(
                    domain: "alarm_control_panel",
                    service: item.service,
                    entityIDs: [entity.entityID]
                )
            }
            return
        }

        enteredPIN = ""
        Task {
            var data: HAJSONObject = [:]
            if !pinSnapshot.isEmpty {
                data["code"] = .string(pinSnapshot)
            }
            await store.callService(
                domain: "alarm_control_panel",
                service: item.service,
                entityIDs: [entity.entityID],
                data: data
            )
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
