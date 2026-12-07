import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:vacuum-card` and `custom:xiaomi-vacuum-map-card`,
/// also providing `VacuumControlView` for `MoreInfoSheetView`.
struct VacuumCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            VacuumControlView(
                entity: entity,
                customTitle: card.title.flatMap { store.displayTemplateText($0) } ?? card.title,
                store: store
            )
        } else {
            FallbackCardView(card: card, store: store)
        }
    }
}

struct VacuumControlView: View {
    let entity: HAEntitySnapshot
    var customTitle: String? = nil
    @Bindable var store: AppStore

    var body: some View {
        let state = entity.state.lowercased()
        let isCleaning = state == "cleaning"
        let isDocked = state == "docked"
        let battery = entity.attributes["battery_level"]?.intValue
            ?? entity.attributes["battery"]?.intValue
        let fanSpeed = entity.attributes["fan_speed"]?.stringValue
        let fanSpeedList = entity.attributes["fan_speed_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let accent: Color = isCleaning ? .haSuccess : (state == "error" ? .haError : .haPrimary)

        HACardSurface(tint: isCleaning ? .haSuccess : nil, cornerRadius: 18, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 48, height: 48)
                        .overlay {
                            Image(systemName: "fanblades.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(accent)
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(customTitle ?? entity.friendlyName)
                            .font(HATypography.cardTitle)
                            .lineLimit(1)
                        Text(entity.formattedState)
                            .font(HATypography.captionBold)
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    if let battery {
                        HATVStatusPill(
                            title: "\(battery)%",
                            symbolName: battery >= 80 ? "battery.100percent" : (battery >= 25 ? "battery.50percent" : "battery.25percent"),
                            tint: battery < 20 ? .haError : .haSuccess
                        )
                    }

                    if let fanSpeed {
                        HATVStatusPill(title: fanSpeed, symbolName: "wind", tint: .haAccent)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await store.callService(domain: "vacuum", service: isCleaning ? "pause" : "start", entityIDs: [entity.entityID]) }
                    } label: {
                        Label(isCleaning ? "Pause" : "Start", systemImage: isCleaning ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: isCleaning, tint: .haSuccess))

                    if !isDocked {
                        Button {
                            Task { await store.callService(domain: "vacuum", service: "return_to_base", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Dock", systemImage: "house.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haPrimary))
                    }

                    Button {
                        Task { await store.callService(domain: "vacuum", service: "locate", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Locate", systemImage: "bell.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    if !fanSpeedList.isEmpty {
                        Menu {
                            ForEach(fanSpeedList, id: \.self) { speed in
                                Button(speed) {
                                    Task {
                                        await store.callService(
                                            domain: "vacuum",
                                            service: "set_fan_speed",
                                            entityIDs: [entity.entityID],
                                            data: ["fan_speed": .string(speed)]
                                        )
                                    }
                                }
                            }
                        } label: {
                            Label("Power", systemImage: "wind")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }
            }
        }
        .focusSection()
    }
}
