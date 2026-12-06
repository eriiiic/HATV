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

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 440), spacing: HATVMetrics.gridSpacing),
    ]

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Areas")
                            .font(HATypography.pageTitle)
                        Text("\(store.areas.count) configured rooms")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    .padding(.top, 8)

                    if store.areas.isEmpty {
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
                                    symbolName: section.symbol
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
            .scrollContentBackground(.hidden)
            .background {
                HATVAppBackgroundView(store: store)
            }
            .navigationDestination(for: HAArea.self) { area in
                AreaDetailView(area: area, store: store)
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

        for floor in store.floors {
            let floorAreas = store.areas.filter { $0.floorID == floor.floorID }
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

        let unassigned = store.areas.filter { area in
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
