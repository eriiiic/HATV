import AVFoundation
import Combine
import HATVDesignSystem
import HATVIconic
import HATVModels
import HATVNetworking
import SwiftUI
import UIKit

/// Fullscreen tvOS camera player supporting sub-second WebRTC via `HAWebRTCVideoView` with automatic
/// low-latency HLS (`HATVPlayerLayerView`) and snapshot fallback, Siri Remote Left/Right switching,
/// auto-hiding HUD, idle-timer suppression, Mosaic jump, Patrol cycle, and Same-Area Quick Controls.
struct CameraFullScreenView: View {
    @Environment(\.dismiss) private var dismiss

    let presentation: AppStore.CameraPresentation
    @Bindable var store: AppStore

    @State private var currentIndex: Int
    @State private var isAutoCycling: Bool
    @State private var isMuted = false
    @State private var webrtcState: HAWebRTCPlaybackState = .connecting
    @State private var player: AVPlayer?
    @State private var statusCancellable: AnyCancellable?
    @State private var isLoadingStream = true
    @State private var streamError: String?
    @State private var showHUD = true
    @State private var hudActivityToken = 0
    @FocusState private var isHiddenHUDAnchorFocused: Bool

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

    private var shouldUseWebRTC: Bool {
        store.cameraPreferWebRTC && webrtcState != .failed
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

            if shouldUseWebRTC {
                ZStack {
                    if webrtcState != .connected {
                        LiveCameraSnapshotView(
                            entityID: currentEntityID,
                            store: store,
                            refreshInterval: 0,
                            contentMode: .fit
                        )
                        .ignoresSafeArea()
                    }
                    HAWebRTCVideoView(
                        entityID: currentEntityID,
                        session: store.webrtcSession,
                        isMuted: isMuted,
                        contentMode: .fit
                    ) { newState in
                        webrtcState = newState
                    }
                    .ignoresSafeArea()
                }
            } else if let player, streamError == nil {
                HATVPlayerLayerView(player: player, videoGravity: .resizeAspect)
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
                    .tint(Color.haAccent)
            }

            if showHUD {
                VStack {
                    // Top bar — Floating Liquid Glass HUD
                    // One container for the whole HUD: the title pill and the buttons share a glass sampling region.
                    GlassEffectContainer(spacing: 14) {
                        HStack(spacing: 16) {
                            HATVGlassBar(cornerRadius: 28, paddingHorizontal: 22, paddingVertical: 14) {
                                HStack(spacing: 12) {
                                    let isLiveOK = (shouldUseWebRTC && webrtcState == .connected) || (!shouldUseWebRTC && streamError == nil)
                                    Circle()
                                        .fill(isLiveOK ? Color.haSuccess : Color.haAccent)
                                        .frame(width: 11, height: 11)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(currentCamera?.friendlyName ?? currentEntityID)
                                            .font(HATypography.sectionTitle)
                                            .foregroundStyle(Color.white)
                                        let protocolLabel: String = {
                                            if shouldUseWebRTC {
                                                return webrtcState == .connected ? "Live WebRTC" : "Connecting WebRTC…"
                                            }
                                            return streamError == nil ? "Live HLS" : "Live Snapshot (2s)"
                                        }()
                                        Text([
                                            store.areaName(for: currentEntityID),
                                            protocolLabel,
                                            isAutoCycling ? "Patrol Active" : nil,
                                        ].compactMap { $0 }.joined(separator: " · "))
                                            .font(HATypography.caption)
                                            .foregroundStyle(Color.white.opacity(0.75))
                                    }
                                }
                            }

                            Spacer()

                            Group {
                                HStack(spacing: 14) {
                                    if streamError == nil {
                                        Button {
                                            bumpHUDActivity()
                                            isMuted.toggle()
                                            player?.isMuted = isMuted
                                        } label: {
                                            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                        }
                                        .buttonStyle(HATVGlassIconButtonStyle(isSelected: !isMuted, tint: .haAccent, size: 64))
                                        .accessibilityLabel(isMuted ? "Unmute Audio" : "Mute Audio")
                                    }

                                    if presentation.cameraIDs.count > 1 {
                                        Button {
                                            let ids = presentation.cameraIDs
                                            store.activeOverlay = nil
                                            Task { @MainActor in
                                                try? await Task.sleep(for: .milliseconds(400))
                                                store.presentMosaic(cameraList: ids)
                                            }
                                        } label: {
                                            Image(systemName: "square.grid.2x2.fill")
                                        }
                                        .buttonStyle(HATVGlassIconButtonStyle(size: 64))
                                        .accessibilityLabel("Open Camera Mosaic")
                                    }

                                    Menu {
                                        Button {
                                            bumpHUDActivity()
                                            store.toggleFavoriteCamera(currentEntityID)
                                        } label: {
                                            Label(
                                                store.favoriteCameraIDs.contains(currentEntityID) ? "Remove from Favorites" : "Add to Favorites",
                                                systemImage: store.favoriteCameraIDs.contains(currentEntityID) ? "star.slash" : "star.fill"
                                            )
                                        }

                                        if presentation.cameraIDs.count > 1 {
                                            Button {
                                                bumpHUDActivity()
                                                isAutoCycling.toggle()
                                            } label: {
                                                Label(isAutoCycling ? "Stop Patrol Cycle" : "Start Patrol Cycle", systemImage: "repeat")
                                            }

                                            Divider()

                                            Button {
                                                bumpHUDActivity()
                                                stepCamera(by: -1)
                                            } label: {
                                                Label("Previous Camera", systemImage: "chevron.left")
                                            }

                                            Button {
                                                bumpHUDActivity()
                                                stepCamera(by: 1)
                                            } label: {
                                                Label("Next Camera", systemImage: "chevron.right")
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                    }
                                    .buttonStyle(HATVGlassIconButtonStyle(isSelected: isAutoCycling, tint: .haPrimary, size: 64))
                                    .accessibilityLabel("Camera Options")

                                    Button {
                                        dismiss()
                                    } label: {
                                        Image(systemName: "xmark")
                                    }
                                    .buttonStyle(HATVGlassIconButtonStyle(size: 64))
                                    .accessibilityLabel("Close")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 48)
                    .padding(.top, 32)
                    .focusSection()

                    Spacer()

                    // Bottom Same-Area Quick Controls — Floating Liquid Glass Strip
                    if !sameAreaEntities.isEmpty {
                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                ForEach(sameAreaEntities.prefix(4)) { item in
                                    let accent = HAEntityColor.accent(for: item)
                                    Button {
                                        bumpHUDActivity()
                                        handleQuickEntityAction(item)
                                    } label: {
                                        Label(
                                            item.friendlyName,
                                            systemImage: HAIconResolver.symbolName(for: item)
                                        )
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: item.isActive, tint: accent, minHeight: 58))
                                }
                            }
                        }
                        .padding(.bottom, 34)
                        .focusSection()
                    }
                }
                .onExitCommand {
                    showHUD = false
                }
            } else {
                // Zero-halo invisible Siri Remote responder when HUD is hidden:
                // Click wakes HUD, Left/Right switches cameras, Back/Menu exits fullscreen.
                Button {
                    wakeHUD()
                } label: {
                    Color.clear
                        .frame(width: 120, height: 60)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HATVInvisibleResponderButtonStyle())
                .focused($isHiddenHUDAnchorFocused)
                .accessibilityLabel("\(currentCamera?.friendlyName ?? "Camera") Fullscreen. Select to show controls.")
                .onMoveCommand { direction in
                    guard presentation.cameraIDs.count > 1 else {
                        wakeHUD()
                        return
                    }
                    switch direction {
                    case .left:
                        stepCamera(by: -1)
                    case .right:
                        stepCamera(by: 1)
                    case .up, .down:
                        wakeHUD()
                    @unknown default:
                        wakeHUD()
                    }
                }
                .onExitCommand {
                    dismiss()
                }
                .onAppear {
                    isHiddenHUDAnchorFocused = true
                }
            }
        }
        .onPlayPauseCommand {
            if showHUD {
                showHUD = false
            } else {
                wakeHUD()
            }
        }
        .onAppear {
            store.cameraCoordinator.acquire(token: "fullscreen-camera", priority: .fullscreen)
        }
        .task(id: "\(showHUD)#\(hudActivityToken)") {
            guard showHUD else { return }
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, store.pendingConfirmation == nil else { return }
            showHUD = false
        }
        .task(id: "\(currentEntityID)#\(store.cameraPreferWebRTC)#\(webrtcState == .failed)") {
            guard !shouldUseWebRTC else {
                tearDownPlayer()
                return
            }
            await startStream(for: currentEntityID)
        }
        .onChange(of: currentEntityID) { _, _ in
            webrtcState = .connecting
        }
        .task(id: isAutoCycling) {
            guard isAutoCycling, presentation.cameraIDs.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                stepCamera(by: 1)
            }
        }
        .onDisappear {
            store.cameraCoordinator.release(token: "fullscreen-camera")
            tearDownPlayer()
        }
    }

    private func bumpHUDActivity() {
        hudActivityToken &+= 1
    }

    private func wakeHUD() {
        bumpHUDActivity()
        showHUD = true
    }

    private func handleQuickEntityAction(_ item: HAEntitySnapshot) {
        switch item.domain {
        case .lock:
            let isLocked = item.state.lowercased() == "locked"
            let service = isLocked ? "unlock" : "lock"
            let verb = isLocked ? "Unlock" : "Lock"
            store.requestConfirmation(
                title: "\(verb) \(item.friendlyName)?",
                message: "Confirm \(verb.lowercased())ing \(item.friendlyName) while viewing \(currentCamera?.friendlyName ?? "camera").",
                confirmTitle: verb,
                isDestructive: isLocked
            ) {
                await store.callService(domain: "lock", service: service, entityIDs: [item.entityID])
            }

        case .cover where item.deviceClass == "garage" || item.deviceClass == "gate":
            let isClosed = item.state.lowercased() == "closed"
            let service = isClosed ? "open_cover" : "close_cover"
            let verb = isClosed ? "Open" : "Close"
            store.requestConfirmation(
                title: "\(verb) \(item.friendlyName)?",
                message: "Confirm \(verb.lowercased())ing \(item.friendlyName).",
                confirmTitle: verb,
                isDestructive: isClosed
            ) {
                await store.callService(domain: "cover", service: service, entityIDs: [item.entityID])
            }

        default:
            Task { await store.performPrimaryAction(for: item) }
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
            item.preferredForwardBufferDuration = 2.0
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

private struct HATVInvisibleResponderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .focusEffectDisabled()
    }
}

#Preview {
    CameraFullScreenView(
        presentation: .init(cameraIDs: ["camera.front_door"], initialIndex: 0, autoCycle: false),
        store: AppStore()
    )
}
