import AVKit
import HATVDesignSystem
import HATVModels
import SwiftUI

/// Fullscreen tvOS camera player supporting native HLS via AVPlayer with graceful live snapshot fallback,
/// multi-camera switching, and patrol auto-cycle.
struct CameraFullScreenView: View {
    @Environment(\.dismiss) private var dismiss

    let presentation: AppStore.CameraPresentation
    @Bindable var store: AppStore

    @State private var currentIndex: Int
    @State private var isAutoCycling: Bool
    @State private var player: AVPlayer?
    @State private var isLoadingStream = true
    @State private var streamError: String?
    @State private var snapshotTick = 0

    init(presentation: AppStore.CameraPresentation, store: AppStore) {
        self.presentation = presentation
        self.store = store
        _currentIndex = State(initialValue: presentation.initialIndex)
        _isAutoCycling = State(initialValue: presentation.autoCycle)
    }

    private var currentEntityID: String {
        guard presentation.cameraIDs.indices.contains(currentIndex) else {
            return presentation.cameraIDs.first ?? ""
        }
        return presentation.cameraIDs[currentIndex]
    }

    private var currentCamera: HAEntitySnapshot? {
        store.entity(for: currentEntityID)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player, streamError == nil {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else if let fallbackURL = cacheBustedSnapshotURL {
                AsyncImage(url: fallbackURL) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFit()
                            .ignoresSafeArea()
                    } else {
                        ProgressView("Loading camera feed…")
                            .tint(.haAccent)
                    }
                }
            } else if isLoadingStream {
                ProgressView("Connecting to stream…")
                    .tint(.haAccent)
            } else {
                HATVEmptyStateView(
                    symbolName: "video.slash",
                    title: currentCamera?.friendlyName ?? "Camera Unavailable",
                    message: streamError ?? "Could not start the camera stream."
                )
            }

            // Floating Liquid Glass HUD overlay
            VStack {
                HStack(spacing: 16) {
                    HATVGlassPanel(cornerRadius: 20, padding: 18) {
                        HStack(spacing: 14) {
                            Circle()
                                .fill(streamError == nil ? Color.haSuccess : Color.haWarning)
                                .frame(width: 12, height: 12)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentCamera?.friendlyName ?? currentEntityID)
                                    .font(.headline.weight(.bold))
                                Text(streamError == nil ? "Live HLS" : "Snapshot Fallback")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 14) {
                        HStack(spacing: 14) {
                            if presentation.cameraIDs.count > 1 {
                                Button {
                                    stepCamera(by: -1)
                                } label: {
                                    Image(systemName: "chevron.left")
                                }
                                .buttonStyle(.glass)

                                Button {
                                    isAutoCycling.toggle()
                                } label: {
                                    Label(isAutoCycling ? "Patrol On" : "Patrol", systemImage: "repeat")
                                }
                                .buttonStyle(.glass)
                                .tint(isAutoCycling ? .haPrimary : .clear)

                                Button {
                                    stepCamera(by: 1)
                                } label: {
                                    Image(systemName: "chevron.right")
                                }
                                .buttonStyle(.glass)
                            }

                            Button {
                                store.toggleFavoriteCamera(currentEntityID)
                            } label: {
                                Image(systemName: store.favoriteCameraIDs.contains(currentEntityID) ? "star.fill" : "star")
                            }
                            .buttonStyle(.glass)

                            Button {
                                dismiss()
                            } label: {
                                Label("Close", systemImage: "xmark")
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
                .padding(.horizontal, 48)
                .padding(.top, 36)

                Spacer()
            }
        }
        .task(id: currentEntityID) {
            await startStream(for: currentEntityID)
        }
        .task(id: isAutoCycling) {
            guard isAutoCycling, presentation.cameraIDs.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                stepCamera(by: 1)
            }
        }
        .task(id: streamError) {
            guard streamError != nil else { return }
            await store.refreshCameraPreviewURL(for: currentEntityID)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                snapshotTick += 1
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private func stepCamera(by offset: Int) {
        let count = presentation.cameraIDs.count
        guard count > 0 else { return }
        currentIndex = (currentIndex + offset + count) % count
    }

    private func startStream(for entityID: String) async {
        player?.pause()
        player = nil
        isLoadingStream = true
        streamError = nil
        defer { isLoadingStream = false }

        if let hlsURL = await store.fetchCameraHLSStreamURL(for: entityID) {
            let newPlayer = AVPlayer(url: hlsURL)
            newPlayer.play()
            player = newPlayer
        } else {
            streamError = "HLS stream unavailable; showing live snapshots."
            await store.refreshCameraPreviewURL(for: entityID)
        }
    }

    private var cacheBustedSnapshotURL: URL? {
        guard let base = store.cameraPreviewURLs[currentEntityID],
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "_t", value: "\(snapshotTick)"))
        components.queryItems = items
        return components.url
    }
}

#Preview {
    CameraFullScreenView(
        presentation: .init(cameraIDs: ["camera.front_door"], initialIndex: 0, autoCycle: false),
        store: AppStore()
    )
}
