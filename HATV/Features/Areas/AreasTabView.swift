import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native tvOS Rooms & Floors browser mirroring Home Assistant's Areas dashboard.
struct AreasTabView: View {
    private struct AreaFloorSection: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let areas: [HAArea]
    }

    @Bindable var store: AppStore
    @State private var navigationPath: [HAArea] = []
    @State private var selectedLabelID: String?

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 440), spacing: HATVMetrics.gridSpacing),
    ]

    private var areaLabelsInUse: [HALabel] {
        let usedIDs = Set(store.areas.flatMap(\.labels))
        return store.labels.filter { usedIDs.contains($0.labelID) }
    }

    private var filteredAreas: [HAArea] {
        guard let selectedLabelID else { return store.areas }
        return store.areas.filter { $0.labels.contains(selectedLabelID) }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Areas")
                            .font(HATypography.pageTitle)
                        Text("\(filteredAreas.count) configured rooms")
                            .font(HATypography.caption)
                            .haWallpaperCaption()
                    }
                    .padding(.top, 8)

                    if !areaLabelsInUse.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                Button("All Rooms") {
                                    selectedLabelID = nil
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: selectedLabelID == nil, tint: .haPrimary))

                                ForEach(areaLabelsInUse) { label in
                                    Button {
                                        selectedLabelID = (selectedLabelID == label.labelID) ? nil : label.labelID
                                    } label: {
                                        Label(
                                            label.name,
                                            systemImage: HAIconResolver.symbolName(forRawIcon: label.icon, fallback: "tag.fill")
                                        )
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: selectedLabelID == label.labelID, tint: .haAccent))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .focusSection()
                    }

                    if filteredAreas.isEmpty {
                        HATVEmptyStateView(
                            symbolName: "house",
                            title: "No Areas Configured",
                            message: "Create Floors and Areas in Home Assistant Settings → Areas, Labels & Zones to browse your home room by room."
                        )
                    } else {
                        ForEach(groupedSections) { section in
                            VStack(alignment: .leading, spacing: 14) {
                                HATVSectionHeader(
                                    title: section.title,
                                    subtitle: "\(section.areas.count) rooms",
                                    symbolName: section.symbol,
                                    onWallpaper: true
                                )

                                LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                                    ForEach(section.areas) { area in
                                        let roomEntities = store.entities(in: area)
                                        let accent = RoomTileView.activeAccent(for: roomEntities)
                                        NavigationLink(value: area) {
                                            RoomTileView(area: area, entities: roomEntities)
                                        }
                                        .buttonStyle(
                                            HAFocusableSurfaceButtonStyle(accent: accent)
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
            .navigationDestination(for: HAArea.self) { area in
                AreaDetailView(area: area, store: store) {
                    if !navigationPath.isEmpty {
                        navigationPath.removeLast()
                    }
                }
            }
            .onChange(of: store.selectedAreaID, initial: true) { _, _ in
                resolvePendingAreaDeepLink()
            }
            .onChange(of: store.areas.count) { _, _ in
                resolvePendingAreaDeepLink()
            }
        }
    }

    private func resolvePendingAreaDeepLink() {
        guard let areaID = store.selectedAreaID,
              let match = store.areas.first(where: { $0.areaID == areaID }) else {
            return
        }
        navigationPath = [match]
        store.selectedAreaID = nil
    }

    private var groupedSections: [AreaFloorSection] {
        var result: [AreaFloorSection] = []
        let activeAreas = filteredAreas

        for floor in store.floors {
            let floorAreas = activeAreas.filter { $0.floorID == floor.floorID }
            if !floorAreas.isEmpty {
                let symbol = HAIconResolver.symbolName(forRawIcon: floor.icon, fallback: "building.2.fill")
                result.append(
                    AreaFloorSection(
                        id: "floor-\(floor.floorID)",
                        title: floor.name,
                        symbol: symbol,
                        areas: floorAreas
                    )
                )
            }
        }

        let unassigned = activeAreas.filter { area in
            guard let floorID = area.floorID else { return true }
            return !store.floors.contains(where: { $0.floorID == floorID })
        }
        if !unassigned.isEmpty {
            result.append(
                AreaFloorSection(
                    id: "__unassigned__",
                    title: result.isEmpty ? "Rooms" : "Other Areas",
                    symbol: "house.fill",
                    areas: unassigned
                )
            )
        }

        return result
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AreasTabView(store: AppStore())
    }
}
