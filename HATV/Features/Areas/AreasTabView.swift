import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Native tvOS Rooms & Floors browser mirroring Home Assistant's Areas dashboard.
struct AreasTabView: View {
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
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    if store.areas.isEmpty {
                        HATVEmptyStateView(
                            symbolName: "house",
                            title: "No Areas Configured",
                            message: "Create Floors and Areas in Home Assistant Settings → Areas, Labels & Zones to browse your home room by room."
                        )
                    } else {
                        ForEach(groupedSections, id: \.title) { section in
                            VStack(alignment: .leading, spacing: 14) {
                                HATVSectionHeader(
                                    title: section.title,
                                    subtitle: "\(section.areas.count) rooms",
                                    symbolName: section.symbol
                                )

                                LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                                    ForEach(section.areas) { area in
                                        let roomEntities = store.entities(in: area)
                                        let hasLightsOn = roomEntities.contains { $0.domain == .light && $0.isActive }
                                        NavigationLink(value: area) {
                                            RoomTileView(area: area, entities: roomEntities)
                                        }
                                        .buttonStyle(
                                            HAFocusableSurfaceButtonStyle(
                                                accent: hasLightsOn ? .haActiveAmber : .haPrimary
                                            )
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
            .navigationDestination(for: HAArea.self) { area in
                AreaDetailView(area: area, store: store)
            }
            .onChange(of: store.selectedAreaID, initial: true) { _, areaID in
                if let areaID, let match = store.areas.first(where: { $0.areaID == areaID }) {
                    navigationPath = [match]
                    store.selectedAreaID = nil
                }
            }
        }
    }

    private var groupedSections: [(title: String, symbol: String, areas: [HAArea])] {
        var result: [(String, String, [HAArea])] = []

        for floor in store.floors {
            let floorAreas = store.areas.filter { $0.floorID == floor.floorID }
            if !floorAreas.isEmpty {
                let symbol = HAIconResolver.symbolName(forRawIcon: floor.icon, fallback: "building.2.fill")
                result.append((floor.name, symbol, floorAreas))
            }
        }

        let unassigned = store.areas.filter { area in
            guard let floorID = area.floorID else { return true }
            return !store.floors.contains(where: { $0.floorID == floorID })
        }
        if !unassigned.isEmpty {
            result.append((result.isEmpty ? "Rooms" : "Other Areas", "house.fill", unassigned))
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
