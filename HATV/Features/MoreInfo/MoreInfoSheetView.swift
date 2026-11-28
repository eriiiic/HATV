import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native tvOS "More Info" modal providing domain-specific entity controls and 24-hour Swift Charts history.
struct MoreInfoSheetView: View {
    @Environment(\.dismiss) private var dismiss

    let entityID: String
    @Bindable var store: AppStore

    var body: some View {
        let entity = store.entity(for: entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent

        NavigationStack {
            ZStack {
                HATVAmbientBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        if let entity {
                            // Entity header
                            HStack(spacing: 22) {
                                ZStack {
                                    Circle()
                                        .fill(accent.opacity(0.24))
                                        .frame(width: 84, height: 84)
                                    Image(systemName: HAIconResolver.symbolName(for: entity))
                                        .font(.system(size: 38, weight: .semibold))
                                        .foregroundStyle(accent)
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(entity.friendlyName)
                                        .font(.largeTitle.weight(.bold))
                                    HStack(spacing: 14) {
                                        HATVStatusPill(title: entity.formattedState, symbolName: "circle.fill", tint: accent)
                                        if let area = store.areaName(for: entity.entityID) {
                                            HATVStatusPill(title: area, symbolName: "house.fill", tint: .secondary)
                                        }
                                        Text(entity.entityID)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                Button("Done") {
                                    dismiss()
                                }
                                .buttonStyle(.glass)
                            }
                            .focusSection()

                            // Domain-specific native controls
                            switch entity.domain {
                            case .light:
                                LightControlView(entity: entity, store: store)
                            case .climate:
                                ClimateControlView(entity: entity, store: store)
                            case .mediaPlayer:
                                MediaPlayerControlView(entity: entity, store: store)
                            case .cover:
                                CoverControlView(entity: entity, store: store)
                            case .lock:
                                LockControlView(entity: entity, store: store)
                            case .alarmControlPanel:
                                AlarmControlView(entity: entity, store: store)
                            case .camera:
                                Button {
                                    dismiss()
                                    store.presentCamera(entityID: entity.entityID)
                                } label: {
                                    Label("Open Live Fullscreen", systemImage: "play.fill")
                                }
                                .buttonStyle(.glassProminent)
                                .tint(.haPrimary)
                            default:
                                if entity.domain.isActionable {
                                    Button {
                                        Task { await store.performPrimaryAction(for: entity) }
                                    } label: {
                                        Label(entity.isActive ? "Turn Off" : "Activate", systemImage: "power")
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(accent)
                                }
                            }

                            // 24-hour history chart
                            EntityHistoryChartView(entity: entity, store: store)
                        } else {
                            HATVEmptyStateView(
                                symbolName: "questionmark.circle",
                                title: "Entity Unavailable",
                                message: entityID
                            )
                        }
                    }
                    .padding(56)
                }
            }
        }
    }
}

#Preview {
    MoreInfoSheetView(entityID: "light.living_room", store: AppStore())
}
