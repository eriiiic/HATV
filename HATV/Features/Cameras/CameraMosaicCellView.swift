import AVKit
import Combine
import HATVDesignSystem
import HATVModels
import SwiftUI

/// Single cell inside `CameraMosaicView` rendering either a live `AVPlayer` HLS stream
/// (with automatic snapshot fallback) or rapid flicker-free snapshots, plus focus & audio indicator.
struct CameraMosaicCellView: View {
    let cameraID: String
    @Bindable var store: AppStore
    let preferLiveHLS: Bool
    let isAudioEnabled: Bool
    let isSpotlight: Bool
    let onSelect: () -> Void
    let onPromoteToSpotlight: (() -> Void)?

    @Environment(\.isFocused) private var isFocused
    @State private var player: AVPlayer?
    @State private var statusCancellable: AnyCancellable?
    @State private var hlsFailed = false

    var body: some View {
        let entity = store.entity(for: cameraID)
        let areaName = store.areaName(for: cameraID)

        Button(action: onSelect) {
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    if preferLiveHLS, let player, !hlsFailed {
                        VideoPlayer(player: player)
                            .disabled(true)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    } else {
                        LiveCameraSnapshotView(
                            entityID: cameraID,
                            store: store,
                            refreshInterval: 2.5,
                            contentMode: .fill
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    }

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.78)],
                        startPoint: .center,
                        endPoint: .bottom
                    )

                    VStack {
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill((preferLiveHLS && !hlsFailed && player != nil) ? Color.haSuccess : Color.haAccent)
                                    .frame(width: 8, height: 8)
                                Text((preferLiveHLS && !hlsFailed && player != nil) ? "LIVE" : "SNAP")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.58), in: Capsule())

                            Spacer()

                            if isAudioEnabled && preferLiveHLS && !hlsFailed {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color.haAccent)
                                    .padding(7)
                                    .background(.black.opacity(0.58), in: Circle())
                            }
                        }
                        .padding(12)

                        Spacer()

                        HStack(alignment: .bottom, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entity?.friendlyName ?? cameraID)
                                    .font(isSpotlight ? HATypography.cardTitle : HATypography.tilePrimary)
                                    .foregroundStyle(Color.white)
                                    .lineLimit(1)
                                if let areaName {
                                    Text(areaName)
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.white.opacity(0.74))
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.8))
                        }
                        .padding(12)
                    }
                }
            }
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent, cornerRadius: 12))
        .contextMenu {
            if let onPromoteToSpotlight {
                Button(action: onPromoteToSpotlight) {
                    Label("Make Spotlight Camera", systemImage: "sidebar.right")
                }
            }
            Button(action: onSelect) {
                Label("Open Fullscreen", systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Button {
                store.toggleFavoriteCamera(cameraID)
            } label: {
                Label(
                    store.favoriteCameraIDs.contains(cameraID) ? "Remove Favorite" : "Add to Favorites",
                    systemImage: store.favoriteCameraIDs.contains(cameraID) ? "star.slash" : "star.fill"
                )
            }
        }
        .task(id: "\(cameraID)#\(preferLiveHLS)") {
            await configureStream()
        }
        .onChange(of: isAudioEnabled) { _, enabled in
            player?.isMuted = !enabled
        }
        .onDisappear {
            tearDownPlayer()
        }
    }

    private func configureStream() async {
        tearDownPlayer()
        hlsFailed = false

        guard preferLiveHLS else { return }
        if let streamURL = await store.fetchCameraHLSStreamURL(for: cameraID), !Task.isCancelled {
            let item = AVPlayerItem(url: streamURL)
            statusCancellable = item.publisher(for: \.status)
                .receive(on: RunLoop.main)
                .sink { status in
                    if status == .failed {
                        hlsFailed = true
                        tearDownPlayer()
                    }
                }
            let avPlayer = AVPlayer(playerItem: item)
            avPlayer.isMuted = !isAudioEnabled
            avPlayer.play()
            player = avPlayer
        } else {
            hlsFailed = true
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
    CameraMosaicCellView(
        cameraID: "camera.front_door",
        store: AppStore(),
        preferLiveHLS: false,
        isAudioEnabled: false,
        isSpotlight: false,
        onSelect: {},
        onPromoteToSpotlight: nil
    )
    .frame(width: 480, height: 270)
}
