import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Authentic Home Assistant `ha-more-info-dialog` for Apple TV.
/// Presented via `.fullScreenCover` over a dimmed backdrop with a centered 980pt dialog —
/// eliminating tvOS's cramped `.sheet` popover and oversized text wrapping.
struct MoreInfoSheetView: View {
    @Environment(\.dismiss) private var dismiss

    let entityID: String
    @Bindable var store: AppStore
    @State private var historyHours: Int = 24
    @State private var showAttributes = false

    var body: some View {
        let entity = store.entity(for: entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent
        let breadcrumb = [
            store.areaName(for: entityID),
            store.deviceName(for: entityID),
        ].compactMap { $0 }

        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 20, padding: 0) {
                VStack(spacing: 0) {
                    // Dialog Header (`ha-dialog-header`)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            if !breadcrumb.isEmpty {
                                Text(breadcrumb.joined(separator: " ▸ "))
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Text(entity?.friendlyName ?? entityID)
                                .font(HATypography.dialogTitle)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        Spacer()

                        HStack(spacing: 8) {
                            Button("24h") {
                                historyHours = 24
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: historyHours == 24, tint: .haPrimary))

                            Button("7d") {
                                historyHours = 168
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: historyHours == 168, tint: .haPrimary))

                            Button {
                                showAttributes.toggle()
                            } label: {
                                Label("Attributes", systemImage: "list.bullet.rectangle")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: showAttributes, tint: .haAccent))

                            Button {
                                dismiss()
                            } label: {
                                Label("Close", systemImage: "xmark")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .background(Color.white.opacity(0.03))
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 1)
                    }
                    .focusSection()

                    // Scrollable Dialog Body
                    ScrollView {
                        if let entity {
                            VStack(spacing: 22) {
                                // State Hero (`ha-more-info-state-header`)
                                HStack(spacing: 16) {
                                    Circle()
                                        .fill(entity.isActive ? accent.opacity(0.22) : Color.white.opacity(0.08))
                                        .frame(width: 52, height: 52)
                                        .overlay {
                                            Image(systemName: HAIconResolver.symbolName(for: entity))
                                                .font(.system(size: 24, weight: .semibold))
                                                .foregroundStyle(entity.isActive ? accent : .secondary)
                                        }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entity.formattedState)
                                            .font(HATypography.bigState)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        HStack(spacing: 10) {
                                            if let secondary = entity.secondaryStatus, !secondary.isEmpty {
                                                Text(secondary)
                                                    .font(HATypography.captionBold)
                                                    .foregroundStyle(accent)
                                            }
                                            if let updated = entity.lastUpdated {
                                                Text("Updated \(updated, style: .relative) ago")
                                                    .font(HATypography.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }

                                    Spacer()

                                    Text(entity.entityID)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 4)

                                // Domain-Specific Graphical Controls
                                domainControls(for: entity)

                                // 24h / 7d History Graph & State Timeline
                                EntityHistoryChartView(
                                    entity: entity,
                                    hours: historyHours,
                                    store: store
                                )

                                // Entity Attributes Inspector
                                if showAttributes {
                                    attributesInspector(for: entity)
                                }
                            }
                            .padding(24)
                        } else {
                            HATVEmptyStateView(
                                symbolName: "questionmark.circle",
                                title: "Entity Unavailable",
                                message: entityID
                            )
                        }
                    }
                }
            }
            .frame(width: 1020)
            .frame(maxHeight: 900)
        }
        .onExitCommand {
            dismiss()
        }
    }

    @ViewBuilder
    private func domainControls(for entity: HAEntitySnapshot) -> some View {
        switch entity.domain {
        case .light:
            LightControlView(entity: entity, store: store)
        case .climate, .waterHeater:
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
            VStack(spacing: 12) {
                LiveCameraSnapshotView(entityID: entity.entityID, store: store, refreshInterval: 3.0)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    let id = entity.entityID
                    dismiss()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        store.presentCamera(entityID: id)
                    }
                } label: {
                    Label("Open Fullscreen Live Stream", systemImage: "play.fill")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
            }
            .focusSection()
        default:
            DomainStateControlView(entity: entity, store: store)
        }
    }

    private func attributesInspector(for entity: HAEntitySnapshot) -> some View {
        let sortedKeys = entity.attributes.keys
            .filter { $0 != "friendly_name" && $0 != "icon" && $0 != "entity_picture" }
            .sorted()

        return HACardSurface(cornerRadius: 14, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Attributes")
                    .font(HATypography.cardTitle)

                ForEach(sortedKeys, id: \.self) { key in
                    HStack(alignment: .top, spacing: 16) {
                        Text(key.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.captionBold)
                            .foregroundStyle(.secondary)
                            .frame(width: 220, alignment: .leading)

                        Text(formatAttributeValue(entity.attributes[key]))
                            .font(HATypography.caption)
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func formatAttributeValue(_ val: HAJSONValue?) -> String {
        guard let val else { return "—" }
        switch val {
        case .string(let s): return s
        case .number(let n): return n.formatted(.number.precision(.fractionLength(0...2)))
        case .bool(let b): return b ? "True" : "False"
        case .array(let arr): return arr.compactMap { $0.stringValue ?? $0.doubleValue.map { "\($0)" } }.joined(separator: ", ")
        case .object: return "{…}"
        case .null: return "null"
        }
    }
}

#Preview {
    MoreInfoSheetView(entityID: "sensor.living_room_temperature", store: AppStore())
}
