import HATVDesignSystem
import HATVModels
import SwiftUI

/// tvOS Alarm Control Panel mode selector.
struct AlarmControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let actions: [(title: String, service: String, symbol: String, tint: Color)] = [
        ("Disarm", "alarm_disarm", "shield.slash.fill", .secondary),
        ("Arm Home", "alarm_arm_home", "house.fill", .haSuccess),
        ("Arm Away", "alarm_arm_away", "figure.walk", .haPrimary),
        ("Arm Night", "alarm_arm_night", "moon.stars.fill", .haMediaPurple),
    ]

    var body: some View {
        HATVGlassPanel(tint: HAEntityColor.accent(for: entity)) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Alarm Mode")
                    .font(.headline)

                HStack(spacing: 16) {
                    ForEach(actions, id: \.service) { item in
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
                        .buttonStyle(.glass)
                        .tint(item.tint)
                    }
                }
            }
        }
        .focusSection()
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AlarmControlView(entity: HAEntitySnapshot(entityID: "alarm_control_panel.home", state: "disarmed"), store: AppStore())
            .padding(40)
    }
}
