import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Alarm Control Panel mode selector.
struct AlarmControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let actions: [(title: String, stateMatch: String, service: String, symbol: String, tint: Color)] = [
        ("Disarm", "disarmed", "alarm_disarm", "shield.slash.fill", .secondary),
        ("Arm Home", "armed_home", "alarm_arm_home", "house.fill", .haSuccess),
        ("Arm Away", "armed_away", "alarm_arm_away", "figure.walk", .haPrimary),
        ("Arm Night", "armed_night", "alarm_arm_night", "moon.stars.fill", .haMediaPurple),
    ]

    var body: some View {
        HACardSurface(cornerRadius: 14, padding: 18) {
            HStack(spacing: 10) {
                ForEach(actions, id: \.service) { item in
                    let isSelected = entity.state.lowercased() == item.stateMatch
                    Button {
                        Task {
                            await store.callService(
                                domain: "alarm_control_panel",
                                service: item.service,
                                entityIDs: [entity.entityID]
                            )
                        }
                    } label: {
                        Label(item.title, systemImage: item.symbol)
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: item.tint))
                }
                Spacer()
            }
        }
        .focusSection()
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AlarmControlView(entity: HAEntitySnapshot(entityID: "alarm_control_panel.home", state: "disarmed"), store: AppStore())
            .padding(32)
    }
}
