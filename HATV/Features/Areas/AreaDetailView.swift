import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Detailed room view listing all visible entities in an Area grouped by Home Assistant domain,
/// rendering full interactive Thermostat dial cards directly for climate entities + room-level lighting controls.
struct AreaDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let area: HAArea
    @Bindable var store: AppStore
    var onBack: (() -> Void)? = nil

    private func navigateBack() {
        if let onBack {
            onBack()
        } else {
            dismiss()
        }
    }

    private let columns = [
        GridItem(.adaptive(minimum: 320, maximum: 420), spacing: HATVMetrics.gridSpacing),
    ]

    private let climateColumns = [
        GridItem(.adaptive(minimum: 380, maximum: 520), spacing: 16),
    ]

    private let cameraColumns = [
        GridItem(.adaptive(minimum: 420, maximum: 580), spacing: 16),
    ]

    var body: some View {
        let roomEntities = store.entities(in: area)
        let lights = roomEntities.filter { $0.domain == .light }
        let cameras = roomEntities.filter { $0.domain == .camera && !store.hiddenCameraIDs.contains($0.entityID) }
        let climates = roomEntities.filter { $0.domain == .climate || $0.domain == .waterHeater }
        let remainingEntities = roomEntities.filter {
            $0.domain != .climate && $0.domain != .waterHeater && $0.domain != .camera
        }
        let grouped = groupByDomain(remainingEntities)
        let roomTemp = RoomTileView.resolveTemperature(for: area, in: roomEntities, lookup: store.entity(for:))
        let roomHumidity = RoomTileView.resolveHumidity(for: area, in: roomEntities, lookup: store.entity(for:))

        ScrollView {
            VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                HStack(alignment: .center, spacing: 16) {
                    Button {
                        navigateBack()
                    } label: {
                        Label("Areas", systemImage: "chevron.left")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    .accessibilityLabel("Back to Areas")

                    VStack(alignment: .leading, spacing: 4) {
                        Text(area.name)
                            .font(HATypography.pageTitle)
                        HStack(spacing: 10) {
                            Text("\(roomEntities.count) entities")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                            if let roomTemp {
                                HATVStatusPill(title: roomTemp, symbolName: "thermometer.medium", tint: .haAccent)
                            }
                            if let roomHumidity {
                                HATVStatusPill(title: roomHumidity, symbolName: "humidity.fill", tint: .haInfo)
                            }
                        }
                    }

                    Spacer()

                    if !lights.isEmpty {
                        HStack(spacing: 10) {
                            Button {
                                Task {
                                    await store.callService(
                                        domain: "light",
                                        service: "turn_on",
                                        entityIDs: lights.map(\.entityID)
                                    )
                                }
                            } label: {
                                Label("All Lights On", systemImage: "lightbulb.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: lights.contains(where: \.isActive), tint: .haActiveAmber))

                            Button {
                                Task {
                                    await store.callService(
                                        domain: "light",
                                        service: "turn_off",
                                        entityIDs: lights.map(\.entityID)
                                    )
                                }
                            } label: {
                                Label("All Lights Off", systemImage: "lightbulb.slash")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                }
                .padding(.top, 8)
                .focusSection()

                if roomEntities.isEmpty {
                    HATVEmptyStateView(
                        symbolName: "tray",
                        title: "No Entities in \(area.name)",
                        message: "Assign devices or entities to this area in Home Assistant to control them here."
                    )
                } else {
                    if !cameras.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            HATVSectionHeader(
                                title: "Cameras",
                                subtitle: "\(cameras.count)",
                                symbolName: "video.fill"
                            )

                            LazyVGrid(columns: cameraColumns, spacing: 16) {
                                ForEach(cameras) { camera in
                                    CameraWallTileView(
                                        camera: camera,
                                        areaName: area.name,
                                        isFavorite: store.favoriteCameraIDs.contains(camera.entityID),
                                        store: store,
                                        onSelect: {
                                            store.presentCamera(entityID: camera.entityID, within: cameras.map(\.entityID))
                                        },
                                        onToggleFavorite: {
                                            store.toggleFavoriteCamera(camera.entityID)
                                        },
                                        onHide: {
                                            store.setCameraHidden(camera.entityID, hidden: true)
                                        }
                                    )
                                }
                            }
                        }
                        .focusSection()
                    }

                    if !climates.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            HATVSectionHeader(
                                title: "Climate & Thermostats",
                                subtitle: "\(climates.count)",
                                symbolName: "thermometer.medium"
                            )

                            LazyVGrid(columns: climateColumns, spacing: 16) {
                                ForEach(climates) { climate in
                                    ThermostatCardView.forEntity(climate, store: store)
                                }
                            }
                        }
                        .focusSection()
                    }

                    ForEach(grouped, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            HATVSectionHeader(
                                title: group.title,
                                subtitle: "\(group.entities.count)",
                                symbolName: group.symbol
                            )

                            LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                                ForEach(group.entities) { entity in
                                    HATVEntityTile(
                                        entity: entity,
                                        onTap: {
                                            Task { await store.performPrimaryAction(for: entity) }
                                        },
                                        onLongPress: {
                                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                                        }
                                    )
                                }
                            }
                            .focusSection()
                        }
                    }
                }
            }
            .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
            .padding(.vertical, HATVMetrics.screenVerticalPadding)
        }
        .background {
            HATVAppBackgroundView(store: store)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onExitCommand {
            navigateBack()
        }
    }

    private func groupByDomain(_ entities: [HAEntitySnapshot]) -> [(title: String, symbol: String, entities: [HAEntitySnapshot])] {
        let preferredOrder: [HAEntityDomain] = [
            .light, .mediaPlayer, .cover, .valve, .lock, .alarmControlPanel, .siren,
            .switch, .inputBoolean, .fan, .humidifier, .vacuum, .lawnMower,
            .scene, .script, .button, .inputButton, .number, .inputNumber, .select, .inputSelect,
            .timer, .todo, .update, .plant, .binarySensor, .sensor,
        ]
        var buckets: [String: (symbol: String, items: [HAEntitySnapshot])] = [:]
        var orderedTitles: [String] = []

        for domain in preferredOrder {
            let matching = entities.filter { $0.domain == domain }
            guard !matching.isEmpty else { continue }
            let title = domain.displayGroupTitle
            if buckets[title] == nil {
                orderedTitles.append(title)
                buckets[title] = (HAIconResolver.domainSymbolName(domain: domain, isActive: true), matching)
            } else {
                buckets[title]?.items.append(contentsOf: matching)
            }
        }

        let remaining = entities.filter { !preferredOrder.contains($0.domain) }
        if !remaining.isEmpty {
            orderedTitles.append("Other")
            buckets["Other"] = ("square.grid.2x2.fill", remaining)
        }

        return orderedTitles.compactMap { title in
            guard let bucket = buckets[title] else { return nil }
            return (title, bucket.symbol, bucket.items)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AreaDetailView(area: HAArea(areaID: "living", name: "Living Room"), store: AppStore())
    }
}
