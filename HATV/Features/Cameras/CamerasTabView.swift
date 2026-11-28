import HATVDesignSystem
import HATVModels
import SwiftUI

/// Live Camera Wall tab with All / Favorites / Area filters and Patrol mode launch.
struct CamerasTabView: View {
    private enum FilterMode: Hashable {
        case all
        case favorites
        case area(String)
    }

    @Bindable var store: AppStore
    @State private var filter: FilterMode = .all
    @State private var refreshNonce = 0

    private let columns = [
        GridItem(.adaptive(minimum: 480, maximum: 620), spacing: HATVMetrics.gridSpacing),
    ]

    var body: some View {
        let cameras = filteredCameras
        let areaNames = Array(Set(store.allCameras.compactMap { store.areaName(for: $0.entityID) })).sorted()

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    HStack(alignment: .center, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Cameras")
                                .font(.largeTitle.weight(.bold))
                            Text("\(cameras.count) live feeds")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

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
                                Label("Start Patrol Cycle", systemImage: "play.rectangle.on.rectangle.fill")
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.haPrimary)
                        }
                    }
                    .focusSection()

                    // Filter chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        GlassEffectContainer(spacing: 14) {
                            HStack(spacing: 14) {
                                Button("All (\(store.allCameras.count))") {
                                    filter = .all
                                }
                                .buttonStyle(.glass)
                                .tint(filter == .all ? .haPrimary : .clear)

                                Button("Favorites (\(store.favoriteCameras.count))") {
                                    filter = .favorites
                                }
                                .buttonStyle(.glass)
                                .tint(filter == .favorites ? .haPrimary : .clear)

                                ForEach(areaNames, id: \.self) { name in
                                    Button(name) {
                                        filter = .area(name)
                                    }
                                    .buttonStyle(.glass)
                                    .tint(filter == .area(name) ? .haPrimary : .clear)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .focusSection()

                    if cameras.isEmpty {
                        HATVEmptyStateView(
                            symbolName: "video.slash",
                            title: filter == .favorites ? "No Favorite Cameras" : "No Cameras Found",
                            message: filter == .favorites
                                ? "Press and hold any camera feed to star it as a favorite and pin it to Apple TV Top Shelf."
                                : "Add camera entities in Home Assistant to monitor them live here."
                        )
                    } else {
                        LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                            ForEach(cameras) { camera in
                                CameraWallTileView(
                                    camera: camera,
                                    areaName: store.areaName(for: camera.entityID),
                                    isFavorite: store.favoriteCameraIDs.contains(camera.entityID),
                                    previewURL: cacheBustedURL(for: camera.entityID),
                                    onSelect: {
                                        store.presentCamera(
                                            entityID: camera.entityID,
                                            within: cameras.map(\.entityID)
                                        )
                                    },
                                    onToggleFavorite: {
                                        store.toggleFavoriteCamera(camera.entityID)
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
            .task {
                await refreshPreviews()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(10))
                    refreshNonce += 1
                }
            }
        }
    }

    private var filteredCameras: [HAEntitySnapshot] {
        switch filter {
        case .all:
            return store.allCameras
        case .favorites:
            return store.favoriteCameras
        case .area(let name):
            return store.allCameras.filter { store.areaName(for: $0.entityID) == name }
        }
    }

    private func refreshPreviews() async {
        await withTaskGroup(of: Void.self) { group in
            for camera in store.allCameras {
                group.addTask {
                    await store.refreshCameraPreviewURL(for: camera.entityID)
                }
            }
        }
    }

    private func cacheBustedURL(for entityID: String) -> URL? {
        guard let base = store.cameraPreviewURLs[entityID],
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "_t", value: "\(refreshNonce)"))
        components.queryItems = items
        return components.url
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CamerasTabView(store: AppStore())
    }
}
