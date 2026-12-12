import AVFoundation
import Combine
import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftUI

/// Floating Picture-in-Picture (PiP) alert card shown in the bottom-right corner whenever a doorbell
/// or motion/person sensor triggers on Home Assistant, with sub-second WebRTC (and HLS/snapshot fallback).
struct CameraPiPOverlayView: View {
    enum PiPButton: Hashable {
        case fullscreen
        case dismiss
    }

    let alert: AppStore.CameraPiPAlert
    @Bindable var store: AppStore

    @State private var webrtcState: HAWebRTCPlaybackState = .connecting
    @State private var player: AVPlayer?
    @State private var isStreamReady = false
    @State private var streamFailed = false
    @State private var statusCancellable: AnyCancellable?
    @FocusState private var focusedButton: PiPButton?

    private var coordinatorToken: String {
        "pip-\(alert.id)"
    }

    private var hasDecoderSlot: Bool {
        store.cameraCoordinator.hasSlot(token: coordinatorToken)
    }

    private var shouldUseWebRTC: Bool {
        hasDecoderSlot && store.cameraPreferWebRTC && webrtcState != .failed
    }

    var body: some View {
        let camEntity = store.entity(for: alert.cameraEntityID)
        let title = camEntity?.friendlyName ?? alert.cameraEntityID

        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color(red: 0.05, green: 0.06, blue: 0.08)

                if shouldUseWebRTC {
                    if webrtcState != .connected {
                        LiveCameraSnapshotView(entityID: alert.cameraEntityID, store: store, refreshInterval: 0)
                    }
                    HAWebRTCVideoView(
                        entityID: alert.cameraEntityID,
                        session: store.webrtcSession,
                        isMuted: true
                    ) { newState in
                        webrtcState = newState
                    }
                } else if hasDecoderSlot, !streamFailed, let player {
                    ZStack {
                        if !isStreamReady {
                            LiveCameraSnapshotView(entityID: alert.cameraEntityID, store: store, refreshInterval: 0)
                        }
                        HATVPlayerLayerView(player: player, videoGravity: .resizeAspectFill)
                    }
                } else {
                    LiveCameraSnapshotView(entityID: alert.cameraEntityID, store: store, refreshInterval: 2.0)
                }
            }
            .frame(width: 480, height: 270)
            .overlay(alignment: .topLeading) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.haError)
                        .frame(width: 8, height: 8)
                    Text(alert.triggerName)
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.72), in: Capsule())
                .padding(12)
            }
            .clipped()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text(webrtcState == .connected ? "Live WebRTC Alert" : "Live Camera Alert")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.haActiveAmber)
                }

                Spacer()

                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            let camID = alert.cameraEntityID
                            store.dismissCameraPiP()
                            store.presentCamera(entityID: camID, within: store.visibleCameras.map(\.entityID))
                        } label: {
                            Label("View", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 54))
                        .focused($focusedButton, equals: .fullscreen)

                        Button {
                            store.dismissCameraPiP()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(HATVGlassIconButtonStyle(size: 54))
                        .focused($focusedButton, equals: .dismiss)
                        .accessibilityLabel("Dismiss Camera Alert")
                    }
                }
            }
            .padding(14)
            .focusSection()
        }
        .frame(width: 500)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        // Hosts glass buttons, so the card itself is a material panel (no glass-on-glass).
        .haPanelSurface(cornerRadius: 24)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.haActiveAmber.opacity(0.65), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.50), radius: 24, y: 12)
        .padding(.trailing, 54)
        .padding(.bottom, 44)
        .focusSection()
        .onAppear {
            store.cameraCoordinator.acquire(token: coordinatorToken, priority: .pip)
            focusedButton = .fullscreen
        }
        .onChange(of: alert.id) { oldID, _ in
            store.cameraCoordinator.release(token: "pip-\(oldID)")
            store.cameraCoordinator.acquire(token: coordinatorToken, priority: .pip)
            webrtcState = .connecting
            streamFailed = false
            focusedButton = .fullscreen
        }
        .onExitCommand {
            store.dismissCameraPiP()
        }
        .task(id: "\(alert.id)#\(webrtcState == .failed)#\(hasDecoderSlot)") {
            guard hasDecoderSlot, !shouldUseWebRTC else {
                tearDownPlayer()
                return
            }
            await startLiveStream(for: alert.cameraEntityID)
        }
        .onDisappear {
            store.cameraCoordinator.release(token: coordinatorToken)
            tearDownPlayer()
        }
    }

    private func startLiveStream(for entityID: String) async {
        tearDownPlayer()
        streamFailed = false
        isStreamReady = false

        guard let url = await store.fetchCameraHLSStreamURL(for: entityID), !Task.isCancelled else {
            streamFailed = true
            return
        }

        let item = AVPlayerItem(url: url)
        item.preferredMaximumResolution = CGSize(width: 1280, height: 720)
        item.preferredForwardBufferDuration = 0.8
        statusCancellable = item.publisher(for: \.status)
            .receive(on: RunLoop.main)
            .sink { status in
                switch status {
                case .readyToPlay:
                    isStreamReady = true
                case .failed:
                    streamFailed = true
                    tearDownPlayer()
                default:
                    break
                }
            }

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.isMuted = true
        avPlayer.automaticallyWaitsToMinimizeStalling = false
        player = avPlayer
        avPlayer.play()
    }

    private func tearDownPlayer() {
        statusCancellable?.cancel()
        statusCancellable = nil
        isStreamReady = false
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }
}

#Preview {
    ZStack(alignment: .bottomTrailing) {
        HATVAmbientBackground()
        CameraPiPOverlayView(
            alert: AppStore.CameraPiPAlert(
                cameraEntityID: "camera.front_door",
                triggerName: "Front Door Person",
                triggeredAt: Date()
            ),
            store: AppStore()
        )
    }
}
