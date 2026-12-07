import HATVDesignSystem
import HATVModels
import SwiftUI

/// Upgraded Live Camera Menu with Multi-Camera Mosaic (`2×2`, `1+3`, `3×2`, `3×3`),
/// Patrol Mode, All/Favorites/Area filtering, and Camera Management (Star / Hide / Reorder).
struct CamerasTabView: View {
    private struct AreaFilterOption: Identifiable, Hashable {
        let id: String
        let name: String
    }

    private enum FilterMode: Hashable {
        case all
        case favorites
        case area(String)
    }

    @Bindable var store: AppStore
    @State private var filter: FilterMode = .all

    private let columns = [
        GridItem(.adaptive(minimum: 440, maximum: 580), spacing: 18),
    ]

    private var availableAreaFilters: [AreaFilterOption] {
        var seen = Set<String>()
        var options: [AreaFilterOption] = []
        for camera in store.visibleCameras {
            guard let areaID = store.areaID(for: camera.entityID),
                  seen.insert(areaID).inserted,
                  let name = store.areas.first(where: { $0.id == areaID })?.name else {
                continue
            }
            options.append(AreaFilterOption(id: areaID, name: name))
        }
        return options.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let cameras = filteredCameras
        let areaFilters = availableAreaFilters

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Top header & Mosaic / Patrol / Manage toolbar
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cameras")
                                .font(HATypography.pageTitle)
                            Text(headerSubtitle(visibleCount: cameras.count))
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                if !cameras.isEmpty {
                                    Button {
                                        store.presentMosaic(
                                            cameraList: cameras.map(\.entityID),
                                            layout: store.preferredMosaicLayout
                                        )
                                    } label: {
                                        Label(
                                            "Mosaic (\(store.preferredMosaicLayout.title))",
                                            systemImage: store.preferredMosaicLayout.symbolName
                                        )
                                    }
                                    .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 60))

                                    if cameras.count > 1 {
                                        Button {
                                            if let first = cameras.first {
                                                store.presentCamera(
                                                    entityID: first.entityID,
                                                    within: cameras.map(\.entityID),
                                                    autoCycle: true
                                                )
                                            }
                                        } label: {
                                            Label("Patrol", systemImage: "repeat")
                                        }
                                        .buttonStyle(HATVGlassControlButtonStyle(minHeight: 60))
                                    }
                                }

                                if !store.allCameras.isEmpty {
                                    Button {
                                        store.activeOverlay = .cameraManage
                                    } label: {
                                        Label(
                                            store.hiddenCameras.isEmpty ? "Manage" : "Manage (\(store.hiddenCameras.count))",
                                            systemImage: "slider.horizontal.3"
                                        )
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(minHeight: 60))
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Filter strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                Button("All (\(store.visibleCameras.count))") {
                                    filter = .all
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: filter == .all, tint: .haPrimary, minHeight: 54))

                                Button("Favorites (\(store.favoriteCameras.count))") {
                                    filter = .favorites
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: filter == .favorites, tint: .haActiveAmber, minHeight: 54))

                                ForEach(areaFilters) { option in
                                    Button(option.name) {
                                        filter = .area(option.id)
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: filter == .area(option.id), tint: .haPrimary, minHeight: 54))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .focusSection()

                    if cameras.isEmpty {
                        HATVEmptyStateView(
                            symbolName: "video.slash",
                            title: filter == .favorites ? "No Favorite Cameras" : "No Cameras Visible",
                            message: filter == .favorites
                                ? "Press and hold any camera feed (or open Manage) to star favorites for quick access and Top Shelf."
                                : (store.hiddenCameras.isEmpty
                                    ? "Add camera entities in Home Assistant to monitor them live here."
                                    : "All cameras are currently hidden. Open Manage to unhide them."),
                            actionTitle: store.hiddenCameras.isEmpty ? nil : "Manage Cameras",
                            action: store.hiddenCameras.isEmpty ? nil : { store.activeOverlay = .cameraManage }
                        )
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(cameras) { camera in
                                CameraWallTileView(
                                    camera: camera,
                                    areaName: store.areaName(for: camera.entityID),
                                    isFavorite: store.favoriteCameraIDs.contains(camera.entityID),
                                    store: store,
                                    onSelect: {
                                        store.presentCamera(
                                            entityID: camera.entityID,
                                            within: cameras.map(\.entityID)
                                        )
                                    },
                                    onToggleFavorite: {
                                        store.toggleFavoriteCamera(camera.entityID)
                                    },
                                    onHide: {
                                        store.toggleHiddenCamera(camera.entityID)
                                    }
                                )
                            }
                        }
                        .focusSection()
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .background {
                HATVAppBackgroundView(store: store)
            }
        }
    }

    private func headerSubtitle(visibleCount: Int) -> String {
        var parts = ["\(visibleCount) live feeds"]
        if !store.favoriteCameras.isEmpty {
            parts.append("\(store.favoriteCameras.count) starred")
        }
        if !store.hiddenCameras.isEmpty {
            parts.append("\(store.hiddenCameras.count) hidden")
        }
        return parts.joined(separator: " · ")
    }

    private var filteredCameras: [HAEntitySnapshot] {
        switch filter {
        case .all:
            return store.visibleCameras
        case .favorites:
            return store.favoriteCameras
        case .area(let areaID):
            return store.visibleCameras.filter { store.areaID(for: $0.entityID) == areaID }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CamerasTabView(store: AppStore())
    }
}
