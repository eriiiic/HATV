import AVKit
import Combine
import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Fullscreen tvOS camera player supporting native HLS via `AVPlayer` with flicker-free live snapshot fallback,
/// multi-camera switching, Mosaic jump, Patrol cycle, and Same-Area Quick Controls (lights, locks, covers).
struct CameraFullScreenView: View {
    @Environment(\.dismiss) private var dismiss

    let presentation: AppStore.CameraPresentation
    @Bindable var store: AppStore

    @State private var currentIndex: Int
    @State private var isAutoCycling: Bool
    @State private var isMuted = false
    @State private var player: AVPlayer?
    @State private var statusCancellable: AnyCancellable?
    @State private var isLoadingStream = true
    @State private var streamError: String?
    @State private var showHUD = true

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

    /// Actionable entities (lights, locks, covers, switches) in the same Home Assistant Area as this camera.
    private var sameAreaEntities: [HAEntitySnapshot] {
        guard let areaID = store.areaID(for: currentEntityID),
              let area = store.areas.first(where: { $0.areaID == areaID }) else {
            return []
        }
        return store.entities(in: area)
            .filter { [.light, .lock, .cover, .switch, .scene, .button].contains($0.domain) }
            .prefix(5)
            .map { $0 }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player, streamError == nil {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else if streamError != nil {
                LiveCameraSnapshotView(
                    entityID: currentEntityID,
                    store: store,
                    refreshInterval: 2.0,
                    contentMode: .fit
                )
                .ignoresSafeArea()
            } else if isLoadingStream {
                ProgressView("Connecting to stream…")
                    .tint(.haAccent)
            }

            if showHUD {
                VStack {
                    // Top bar
                    HStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(streamError == nil ? Color.haSuccess : Color.haAccent)
                                .frame(width: 10, height: 10)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentCamera?.friendlyName ?? currentEntityID)
                                    .font(HATypography.cardTitle)
                                Text([
                                    store.areaName(for: currentEntityID),
                                    streamError == nil ? "Live HLS" : "Live Snapshot (2s)",
                                ].compactMap { $0 }.joined(separator: " · "))
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Spacer()

                        HStack(spacing: 10) {
                            if presentation.cameraIDs.count > 1 {
                                Button {
                                    stepCamera(by: -1)
                                } label: {
                                    Image(systemName: "chevron.left")
                                }
                                .buttonStyle(HAPillButtonStyle())

                                Button {
                                    isAutoCycling.toggle()
                                } label: {
                                    Label(isAutoCycling ? "Patrol On" : "Patrol", systemImage: "repeat")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: isAutoCycling, tint: .haPrimary))

                                Button {
                                    stepCamera(by: 1)
                                } label: {
                                    Image(systemName: "chevron.right")
                                }
                                .buttonStyle(HAPillButtonStyle())

                                Button {
                                    store.presentMosaic(cameraList: presentation.cameraIDs)
                                } label: {
                                    Label("Mosaic", systemImage: "square.grid.2x2.fill")
                                }
                                .buttonStyle(HAPillButtonStyle())
                            }

                            if streamError == nil {
                                Button {
                                    isMuted.toggle()
                                    player?.isMuted = isMuted
                                } label: {
                                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: !isMuted, tint: .haAccent))
                            }

                            Button {
                                store.toggleFavoriteCamera(currentEntityID)
                            } label: {
                                Image(systemName: store.favoriteCameraIDs.contains(currentEntityID) ? "star.fill" : "star")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.favoriteCameraIDs.contains(currentEntityID), tint: .haActiveAmber))

                            Button {
                                dismiss()
                            } label: {
                                Label("Close", systemImage: "xmark")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .padding(.horizontal, 36)
                    .padding(.top, 26)
                    .focusSection()

                    Spacer()

                    // Bottom Same-Area Quick Controls bar
                    if !sameAreaEntities.isEmpty {
                        HStack(spacing: 10) {
                            if let areaName = store.areaName(for: currentEntityID) {
                                Text(areaName)
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.secondary)
                                    .padding(.trailing, 4)
                            }

                            ForEach(sameAreaEntities) { item in
                                let accent = HAEntityColor.accent(for: item)
                                Button {
                                    Task { await store.performPrimaryAction(for: item) }
                                } label: {
                                    Label(
                                        "\(item.friendlyName) · \(item.formattedState)",
                                        systemImage: HAIconResolver.symbolName(for: item)
                                    )
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: item.isActive, tint: accent))
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.bottom, 28)
                        .focusSection()
                    }
                }
            }
        }
        .onPlayPauseCommand {
            showHUD.toggle()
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
        .onDisappear {
            tearDownPlayer()
        }
    }

    private func stepCamera(by offset: Int) {
        let count = presentation.cameraIDs.count
        guard count > 0 else { return }
        currentIndex = (currentIndex + offset + count) % count
    }

    private func startStream(for entityID: String) async {
        tearDownPlayer()
        isLoadingStream = true
        streamError = nil
        defer { isLoadingStream = false }

        if let hlsURL = await store.fetchCameraHLSStreamURL(for: entityID), !Task.isCancelled {
            let item = AVPlayerItem(url: hlsURL)
            statusCancellable = item.publisher(for: \.status)
                .receive(on: RunLoop.main)
                .sink { status in
                    if status == .failed {
                        streamError = "HLS playback failed"
                        tearDownPlayer()
                    }
                }
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.isMuted = isMuted
            newPlayer.play()
            player = newPlayer
        } else {
            streamError = "HLS unavailable"
        }
    }

    private func tearDownPlayer() {
        statusCancellable?.cancel()
        statusCancellable = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }
}

#Preview {
    CameraFullScreenView(
        presentation: .init(cameraIDs: ["camera.front_door"], initialIndex: 0, autoCycle: false),
        store: AppStore()
    )
}
