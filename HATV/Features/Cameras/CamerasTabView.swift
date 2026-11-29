import HATVDesignSystem
import HATVModels
import SwiftUI

/// Upgraded Live Camera Menu with Multi-Camera Mosaic (`2×2`, `1+3`, `3×2`, `3×3`),
/// Patrol Mode, All/Favorites/Area filtering, and Camera Management (Star / Hide / Reorder).
struct CamerasTabView: View {
    private enum FilterMode: Hashable {
        case all
        case favorites
        case area(String)
    }

    @Bindable var store: AppStore
    @State private var filter: FilterMode = .all
    @State private var isManagingCameras = false

    private let columns = [
        GridItem(.adaptive(minimum: 440, maximum: 580), spacing: 18),
    ]

    var body: some View {
        let cameras = filteredCameras
        let areaNames = Array(Set(store.visibleCameras.compactMap { store.areaName(for: $0.entityID) })).sorted()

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
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                            Menu {
                                ForEach(CameraMosaicLayout.allCases, id: \.self) { layout in
                                    Button {
                                        store.presentMosaic(
                                            cameraList: cameras.map(\.entityID),
                                            layout: layout
                                        )
                                    } label: {
                                        Label(layout.title, systemImage: layout.symbolName)
                                    }
                                }
                            } label: {
                                Label("Mosaic Layout", systemImage: "square.grid.3x3")
                            }
                            .buttonStyle(HAPillButtonStyle())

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
                                .buttonStyle(HAPillButtonStyle())
                            }
                        }

                        if !store.allCameras.isEmpty {
                            Button {
                                isManagingCameras = true
                            } label: {
                                Label(
                                    store.hiddenCameras.isEmpty ? "Manage" : "Manage (\(store.hiddenCameras.count) hidden)",
                                    systemImage: "slider.horizontal.3"
                                )
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Filter strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            Button("All (\(store.visibleCameras.count))") {
                                filter = .all
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: filter == .all, tint: .haPrimary))

                            Button("Favorites (\(store.favoriteCameras.count))") {
                                filter = .favorites
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: filter == .favorites, tint: .haActiveAmber))

                            ForEach(areaNames, id: \.self) { name in
                                Button(name) {
                                    filter = .area(name)
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: filter == .area(name), tint: .haPrimary))
                            }
                        }
                        .padding(.vertical, 4)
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
                            action: store.hiddenCameras.isEmpty ? nil : { isManagingCameras = true }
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
            .fullScreenCover(isPresented: $isManagingCameras) {
                CameraManageSheetView(store: store)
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
        case .area(let name):
            return store.visibleCameras.filter { store.areaName(for: $0.entityID) == name }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CamerasTabView(store: AppStore())
    }
}
