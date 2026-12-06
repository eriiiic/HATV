import HATVDesignSystem
import HATVModels
import SwiftUI

/// Home Assistant Cover More-Info panel with vertical shutter position bar (`ha-state-control-cover-position`),
/// Open / Stop / Close buttons, and position presets.
struct CoverControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let positions = [0, 25, 50, 75, 100]

    var body: some View {
        let pos = Double(entity.currentPosition ?? (entity.isActive ? 100 : 0))

        HACardSurface(cornerRadius: 14, padding: 20) {
            HStack(alignment: .center, spacing: 28) {
                // HA Vertical Cover Bar
                GeometryReader { geo in
                    let openRatio = CGFloat(min(max(pos / 100.0, 0), 1))
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.haInfo.opacity(0.18))

                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.haInfo)
                            .frame(height: geo.size.height * openRatio)

                        Text("\(Int(pos))%")
                            .font(HATypography.captionBold)
                            .foregroundStyle(.white)
                            .padding(.bottom, 14)
                    }
                }
                .frame(width: 88, height: 180)

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Button {
                            if entity.deviceClass == "garage" || entity.deviceClass == "gate" {
                                store.requestConfirmation(
                                    title: "Open \(entity.friendlyName)?",
                                    message: "Confirm opening \(entity.friendlyName).",
                                    confirmTitle: "Open",
                                    isDestructive: true
                                ) {
                                    await store.callService(domain: "cover", service: "open_cover", entityIDs: [entity.entityID])
                                }
                            } else {
                                Task { await store.callService(domain: "cover", service: "open_cover", entityIDs: [entity.entityID]) }
                            }
                        } label: {
                            Label("Open", systemImage: "chevron.up")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haInfo))

                        Button {
                            Task { await store.callService(domain: "cover", service: "stop_cover", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button {
                            Task { await store.callService(domain: "cover", service: "close_cover", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Close", systemImage: "chevron.down")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }

                    if entity.currentPosition != nil {
                        HStack(spacing: 8) {
                            ForEach(positions, id: \.self) { preset in
                                Button("\(preset)%") {
                                    Task {
                                        await store.callService(
                                            domain: "cover",
                                            service: "set_cover_position",
                                            entityIDs: [entity.entityID],
                                            data: ["position": .number(Double(preset))]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: entity.currentPosition == preset, tint: .haInfo))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .focusSection()
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CoverControlView(
            entity: HAEntitySnapshot(entityID: "cover.blinds", state: "open", attributes: ["current_position": .number(50)]),
            store: AppStore()
        )
        .padding(32)
    }
}
