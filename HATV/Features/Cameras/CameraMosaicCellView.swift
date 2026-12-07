import AVFoundation
import Combine
import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftUI

/// Single cell inside `CameraMosaicView` rendering sub-second WebRTC (`HAWebRTCVideoView`) with automatic
/// low-latency HLS (`HATVPlayerLayerView`) and snapshot fallback, plus focus & audio indicator.
struct CameraMosaicCellView: View {
    let cameraID: String
    @Bindable var store: AppStore
    let preferLiveHLS: Bool
    let isAudioEnabled: Bool
    let isSpotlight: Bool
    var maxStreamResolution: CGSize = CGSize(width: 1280, height: 720)
    let onSelect: () -> Void
    var onOpenFullscreen: (() -> Void)? = nil
    let onPromoteToSpotlight: (() -> Void)?

    @Environment(\.isFocused) private var isFocused
    @State private var webrtcState: HAWebRTCPlaybackState = .connecting
    @State private var player: AVPlayer?
    @State private var statusCancellable: AnyCancellable?
    @State private var hlsFailed = false

    private var coordinatorToken: String {
        "mosaic-\(cameraID)"
    }

    private var hasDecoderSlot: Bool {
        store.cameraCoordinator.hasSlot(token: coordinatorToken)
    }

    private var effectiveLive: Bool {
        preferLiveHLS && hasDecoderSlot
    }

    private var shouldUseWebRTC: Bool {
        effectiveLive && store.cameraPreferWebRTC && webrtcState != .failed
    }

    var body: some View {
        let entity = store.entity(for: cameraID)
        let areaName = store.areaName(for: cameraID)
        let isWebRTCConnected = shouldUseWebRTC && webrtcState == .connected
        let isHLSActive = !shouldUseWebRTC && effectiveLive && !hlsFailed && player != nil
        let isLiveActive = isWebRTCConnected || isHLSActive

        Button(action: onSelect) {
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    if shouldUseWebRTC {
                        ZStack {
                            if !isWebRTCConnected {
                                LiveCameraSnapshotView(
                                    entityID: cameraID,
                                    store: store,
                                    refreshInterval: 0,
                                    contentMode: .fill
                                )
                            }
                            HAWebRTCVideoView(
                                entityID: cameraID,
                                session: store.webrtcSession,
                                isMuted: !isAudioEnabled,
                                contentMode: .fill
                            ) { newState in
                                webrtcState = newState
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    } else if preferLiveHLS, let player, !hlsFailed {
                        HATVPlayerLayerView(player: player, videoGravity: .resizeAspectFill)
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
                                    .fill(isLiveActive ? Color.haSuccess : Color.haAccent)
                                    .frame(width: 8, height: 8)
                                Text(isWebRTCConnected ? "WEBRTC" : (isHLSActive ? "HLS" : "SNAP"))
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.58), in: Capsule())

                            Spacer()

                            if isAudioEnabled && isLiveActive {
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
                            Image(systemName: onPromoteToSpotlight != nil ? "sidebar.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.8))
                        }
                        .padding(12)
                    }
                }
            }
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent, cornerRadius: 12))
        .accessibilityLabel([entity?.friendlyName ?? cameraID, areaName, isLiveActive ? "Live" : "Snapshot"].compactMap { $0 }.joined(separator: ", "))
        .contextMenu {
            if let onPromoteToSpotlight {
                Button(action: onPromoteToSpotlight) {
                    Label("Make Spotlight Camera", systemImage: "sidebar.left")
                }
            }
            Button(action: onOpenFullscreen ?? onSelect) {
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
        .onAppear {
            if preferLiveHLS {
                store.cameraCoordinator.acquire(
                    token: coordinatorToken,
                    priority: (isFocused || isSpotlight) ? .mosaicFocused : .mosaic
                )
            }
        }
        .onChange(of: preferLiveHLS) { _, live in
            if live {
                store.cameraCoordinator.acquire(
                    token: coordinatorToken,
                    priority: (isFocused || isSpotlight) ? .mosaicFocused : .mosaic
                )
            } else {
                store.cameraCoordinator.release(token: coordinatorToken)
            }
        }
        .onChange(of: isFocused) { _, focused in
            if preferLiveHLS {
                store.cameraCoordinator.acquire(
                    token: coordinatorToken,
                    priority: (focused || isSpotlight) ? .mosaicFocused : .mosaic
                )
            }
        }
        .task(id: "\(cameraID)#\(effectiveLive)#\(store.cameraPreferWebRTC)#\(webrtcState == .failed)") {
            guard effectiveLive, !shouldUseWebRTC else {
                tearDownPlayer()
                return
            }
            await configureStream()
        }
        .onChange(of: cameraID) { oldID, _ in
            store.cameraCoordinator.release(token: "mosaic-\(oldID)")
            if preferLiveHLS {
                store.cameraCoordinator.acquire(
                    token: coordinatorToken,
                    priority: (isFocused || isSpotlight) ? .mosaicFocused : .mosaic
                )
            }
            webrtcState = .connecting
        }
        .onChange(of: isAudioEnabled) { _, enabled in
            player?.isMuted = !enabled
        }
        .onDisappear {
            store.cameraCoordinator.release(token: coordinatorToken)
            tearDownPlayer()
        }
    }

    private func configureStream() async {
        tearDownPlayer()
        hlsFailed = false

        guard preferLiveHLS else { return }
        if let streamURL = await store.fetchCameraHLSStreamURL(for: cameraID), !Task.isCancelled {
            let item = AVPlayerItem(url: streamURL)
            item.preferredMaximumResolution = maxStreamResolution
            item.preferredForwardBufferDuration = 1.5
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
        onOpenFullscreen: {},
        onPromoteToSpotlight: nil
    )
    .frame(width: 480, height: 270)
}
