import AVFoundation
import Combine
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import HATVNetworking
import SwiftUI

/// Native tvOS implementation of `dermotduffy/advanced-camera-card` (`custom:advanced-camera-card`,
/// `custom:frigate-card`, `custom:webrtc-camera`, and `custom:camera-card`).
/// Displays **all configured cameras stacked in a vertical column**, each with independent low-latency
/// HLS playback via `HATVPlayerLayerView` + automatic snapshot fallback, active motion/occupancy badges,
/// Fullscreen launch, and Live Mosaic support.
struct AdvancedCameraCardView: View {
    struct CameraItem: Identifiable, Equatable {
        let id: String
        let entityID: String
        let customTitle: String?
        let customIcon: String?
        let liveProvider: String?
        let triggerEntityIDs: [String]
    }

    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    @State private var globalLiveOverride: Bool?

    private var parsedCameras: [CameraItem] {
        var items: [CameraItem] = []

        if let rawCameras = card.raw["cameras"]?.arrayValue?.compactMap(\.objectValue) {
            for (idx, camObj) in rawCameras.enumerated() {
                if camObj["hide"]?.boolValue == true { continue }
                let resolvedID = camObj["camera_entity"]?.stringValue
                    ?? camObj["entity"]?.stringValue
                    ?? camObj["webrtc_card"]?.objectValue?["entity"]?.stringValue
                    ?? resolveFrigateCameraName(camObj["frigate"]?.objectValue?["camera_name"]?.stringValue)

                guard let entityID = resolvedID, !entityID.isEmpty else { continue }
                let triggers = extractTriggerEntities(from: camObj["triggers"]?.objectValue)
                items.append(
                    CameraItem(
                        id: "\(idx)-\(entityID)",
                        entityID: entityID,
                        customTitle: camObj["title"]?.stringValue,
                        customIcon: camObj["icon"]?.stringValue,
                        liveProvider: camObj["live_provider"]?.stringValue,
                        triggerEntityIDs: triggers
                    )
                )
            }
        }

        if items.isEmpty {
            if let direct = card.entityID, !direct.isEmpty {
                items.append(
                    CameraItem(
                        id: "0-\(direct)",
                        entityID: direct,
                        customTitle: card.title,
                        customIcon: card.icon,
                        liveProvider: nil,
                        triggerEntityIDs: []
                    )
                )
            } else {
                for (idx, row) in card.entities.enumerated() where row.entityID.hasPrefix("camera.") {
                    items.append(
                        CameraItem(
                            id: "\(idx)-\(row.entityID)",
                            entityID: row.entityID,
                            customTitle: row.name,
                            customIcon: row.icon,
                            liveProvider: nil,
                            triggerEntityIDs: []
                        )
                    )
                }
            }
        }

        return items
    }

    private var clampedAspectRatio: CGFloat {
        if let dims = card.raw["dimensions"]?.objectValue {
            if let ratioStr = dims["aspect_ratio"]?.stringValue {
                let parts = ratioStr
                    .replacingOccurrences(of: "/", with: ":")
                    .split(separator: ":")
                    .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                if parts.count == 2, parts[1] > 0 {
                    return CGFloat(min(max(parts[0] / parts[1], 1.25), 2.35))
                }
            }
            if let arr = dims["aspect_ratio"]?.arrayValue, arr.count == 2,
               let w = arr[0].doubleValue, let h = arr[1].doubleValue, h > 0 {
                return CGFloat(min(max(w / h, 1.25), 2.35))
            }
        }
        return 16.0 / 9.0
    }

    private var defaultWantsLive: Bool {
        let viewDefault = card.raw["view"]?.objectValue?["default"]?.stringValue?.lowercased()
        if viewDefault == "image" || viewDefault == "snapshot" {
            return false
        }
        return store.cameraDefaultLiveMode
    }

    var body: some View {
        let cameras = parsedCameras
        let isLiveMode = globalLiveOverride ?? defaultWantsLive
        let allEntityIDs = cameras.map(\.entityID)

        if cameras.isEmpty {
            HACardSurface(padding: 0) {
                emptyCameraState
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if cameras.count > 1 {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "video.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.haPrimary)
                            Text(store.displayTemplateText(card.title) ?? "Cameras (\(cameras.count))")
                                .font(HATypography.cardTitle)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }

                        Spacer(minLength: 8)

                        Button {
                            globalLiveOverride = !isLiveMode
                        } label: {
                            // Never split a word: show the full label when it fits, otherwise the icon alone.
                            ViewThatFits(in: .horizontal) {
                                Label(isLiveMode ? "Live" : "Snap", systemImage: isLiveMode ? "dot.radiowaves.left.and.right" : "camera.fill")
                                    .lineLimit(1)
                                    .fixedSize()
                                Image(systemName: isLiveMode ? "dot.radiowaves.left.and.right" : "camera.fill")
                            }
                        }
                        .accessibilityLabel(isLiveMode ? "Live" : "Snapshots")
                        .buttonStyle(HAPillButtonStyle(isSelected: isLiveMode, tint: .haSuccess, cornerRadius: 8))

                        Button {
                            store.presentMosaic(cameraList: allEntityIDs)
                        } label: {
                            ViewThatFits(in: .horizontal) {
                                Label("Mosaic", systemImage: "square.grid.2x2.fill")
                                    .lineLimit(1)
                                    .fixedSize()
                                Image(systemName: "square.grid.2x2.fill")
                            }
                        }
                        .accessibilityLabel("Mosaic")
                        .buttonStyle(HAPillButtonStyle(tint: .haAccent, cornerRadius: 8))
                    }
                    .padding(.horizontal, 4)
                    .focusSection()
                }

                ForEach(Array(cameras.enumerated()), id: \.element.id) { idx, item in
                    // Cap simultaneous live hardware decoders in a column to 4 for smooth 60fps tvOS playback;
                    // additional cameras use fast snapshots and still open full live WebRTC/HLS on Select.
                    let allowLiveForRow = isLiveMode && (idx < 4)
                    AdvancedCameraFeedRowView(
                        item: item,
                        index: idx,
                        totalCameras: cameras.count,
                        allEntityIDs: allEntityIDs,
                        aspectRatio: clampedAspectRatio,
                        card: card,
                        isLiveMode: allowLiveForRow,
                        onToggleGlobalLive: {
                            globalLiveOverride = !isLiveMode
                        },
                        store: store
                    )
                }
            }
        }
    }

    private var emptyCameraState: some View {
        VStack(spacing: 10) {
            Image(systemName: "video.slash.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.secondary)
            Text(store.displayTemplateText(card.title) ?? "Advanced Camera Card")
                .font(HATypography.cardTitle)
            Text("No camera entities configured in this card.")
                .font(HATypography.caption)
                .foregroundStyle(Color.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .haFocusableReadingSurface()
    }

    private func resolveFrigateCameraName(_ rawName: String?) -> String? {
        guard let rawName, !rawName.isEmpty else { return nil }
        let candidate = rawName.hasPrefix("camera.") ? rawName : "camera.\(rawName)"
        if store.entity(for: candidate) != nil {
            return candidate
        }
        return store.allCameras.first {
            $0.entityID.localizedCaseInsensitiveContains(rawName)
        }?.entityID ?? candidate
    }

    private func extractTriggerEntities(from obj: HAJSONObject?) -> [String] {
        guard let obj else { return [] }
        return obj["entities"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }
}

/// Individual live camera row inside `AdvancedCameraCardView`'s vertical column.
private struct AdvancedCameraFeedRowView: View {
    let item: AdvancedCameraCardView.CameraItem
    let index: Int
    let totalCameras: Int
    let allEntityIDs: [String]
    let aspectRatio: CGFloat
    let card: LovelaceCardConfig
    let isLiveMode: Bool
    let onToggleGlobalLive: () -> Void
    @Bindable var store: AppStore

    @State private var webrtcState: HAWebRTCPlaybackState = .connecting
    @State private var player: AVPlayer?
    @State private var isStreamReady = false
    @State private var streamFailed = false
    @State private var isLoadingStream = false
    @State private var statusCancellable: AnyCancellable?

    private var coordinatorToken: String {
        "card-\(card.id)-\(item.entityID)"
    }

    private var hasDecoderSlot: Bool {
        store.cameraCoordinator.hasSlot(token: coordinatorToken)
    }

    private var effectiveLiveMode: Bool {
        isLiveMode && hasDecoderSlot
    }

    private var shouldUseWebRTC: Bool {
        effectiveLiveMode && store.cameraPreferWebRTC && webrtcState != .failed
    }

    var body: some View {
        let entity = store.entity(for: item.entityID)
        let activeTriggers = triggeredSensorNames(for: item)
        let isOffline = entity?.isUnavailable == true
        let isWebRTCConnected = shouldUseWebRTC && webrtcState == .connected
        let isWebRTCConnecting = shouldUseWebRTC && webrtcState == .connecting
        let statusColor: Color = isOffline
            ? .haWarning
            : (isWebRTCConnected ? .haSuccess : (isWebRTCConnecting ? .haActiveAmber : ((effectiveLiveMode && !streamFailed) ? .haSuccess : .haPrimary)))
        let statusText: String = isOffline
            ? "OFFLINE"
            : (isWebRTCConnected ? "WEBRTC" : (isWebRTCConnecting ? "WEBRTC..." : ((effectiveLiveMode && !streamFailed) ? "HLS" : "SNAP")))
        let resolvedTitle = item.customTitle.flatMap { store.displayTemplateText($0) }
            ?? entity?.friendlyName
            ?? (totalCameras == 1 ? store.displayTemplateText(card.title) : nil)
            ?? item.entityID

        HACardSurface(padding: 0) {
            Button {
                if let tapAction = card.tapAction {
                    Task {
                        await store.executeLovelaceAction(tapAction, fallbackEntityID: item.entityID)
                    }
                } else {
                    store.presentCamera(entityID: item.entityID, within: allEntityIDs)
                }
            } label: {
                Color(red: 0.05, green: 0.06, blue: 0.08)
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .overlay {
                        if shouldUseWebRTC {
                            ZStack {
                                if webrtcState != .connected {
                                    LiveCameraSnapshotView(entityID: item.entityID, store: store, refreshInterval: 0)
                                }
                                HAWebRTCVideoView(
                                    entityID: item.entityID,
                                    session: store.webrtcSession,
                                    isMuted: true
                                ) { newState in
                                    webrtcState = newState
                                }
                            }
                        } else if effectiveLiveMode, !streamFailed, let player {
                            ZStack {
                                if !isStreamReady {
                                    LiveCameraSnapshotView(entityID: item.entityID, store: store, refreshInterval: 0)
                                }
                                HATVPlayerLayerView(player: player, videoGravity: .resizeAspectFill)
                            }
                        } else {
                            LiveCameraSnapshotView(
                                entityID: item.entityID,
                                store: store,
                                refreshInterval: store.cameraSnapshotInterval
                            )
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 8) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(statusColor)
                                    .frame(width: 7, height: 7)
                                Text(statusText)
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.62), in: Capsule())

                            if isLoadingStream {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .tint(Color.white)
                            }

                            if !activeTriggers.isEmpty {
                                HStack(spacing: 5) {
                                    Image(systemName: "figure.walk.motion")
                                        .font(.system(size: 11, weight: .bold))
                                    Text(activeTriggers.first ?? "Motion")
                                        .font(HATypography.overline)
                                        .lineLimit(1)
                                }
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.haActiveAmber, in: Capsule())
                            }

                            Spacer(minLength: 8)

                            if totalCameras > 1 {
                                Text("\(index + 1)/\(totalCameras)")
                                    .font(HATypography.overline.monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.9))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.55), in: Capsule())
                            }
                        }
                        .padding(12)
                    }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(resolvedTitle)
                                .font(HATypography.cardTitle)
                                .foregroundStyle(Color.white)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                if let area = store.areaName(for: item.entityID) {
                                    Text(area)
                                }
                                if let state = entity?.formattedState {
                                    Text(state)
                                }
                            }
                            .font(HATypography.caption)
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(
                                colors: [.clear, Color.black.opacity(0.84)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    .clipped()
            }
            .buttonStyle(
                HAFocusableSurfaceButtonStyle(
                    accent: .haPrimary,
                    cornerRadius: HATVMetrics.cardCornerRadius,
                    fillOpacity: 0.01
                )
            )
            .onPlayPauseCommand {
                if let holdAction = card.holdAction {
                    Task {
                        await store.executeHoldAction(holdAction, fallbackEntityID: item.entityID)
                    }
                } else {
                    onToggleGlobalLive()
                }
            }
            .contextMenu {
                Button("Open Fullscreen") {
                    store.presentCamera(entityID: item.entityID, within: allEntityIDs)
                }
                if totalCameras > 1 {
                    Button("Open Camera Mosaic") {
                        store.presentMosaic(cameraList: allEntityIDs)
                    }
                }
                Button(isLiveMode ? "Switch to Snapshots" : "Switch to Live Stream") {
                    onToggleGlobalLive()
                }
                Button("More Info") {
                    store.moreInfoPresentation = .init(entityID: item.entityID)
                }
            }
        }
        .onAppear {
            if isLiveMode {
                store.cameraCoordinator.acquire(token: coordinatorToken, priority: .card)
            }
        }
        .onChange(of: isLiveMode) { _, live in
            if live {
                store.cameraCoordinator.acquire(token: coordinatorToken, priority: .card)
            } else {
                store.cameraCoordinator.release(token: coordinatorToken)
            }
        }
        .task(id: "\(item.entityID)#\(effectiveLiveMode)#\(store.cameraPreferWebRTC)#\(webrtcState == .failed)") {
            if !effectiveLiveMode {
                tearDownPlayer()
                return
            }
            if store.cameraPreferWebRTC && webrtcState != .failed {
                tearDownPlayer()
                return
            }
            await startHLSStream(for: item.entityID)
        }
        .onChange(of: item.entityID) { _, _ in
            webrtcState = .connecting
        }
        .onChange(of: store.cameraPreferWebRTC) { _, _ in
            webrtcState = .connecting
        }
        .onDisappear {
            store.cameraCoordinator.release(token: coordinatorToken)
            tearDownPlayer()
        }
    }

    private func startHLSStream(for entityID: String) async {
        tearDownPlayer()
        streamFailed = false
        isStreamReady = false
        isLoadingStream = true
        defer { isLoadingStream = false }

        guard let streamURL = await store.fetchCameraHLSStreamURL(for: entityID),
              !Task.isCancelled else {
            streamFailed = true
            return
        }

        let item = AVPlayerItem(url: streamURL)
        item.preferredMaximumResolution = store.cameraHighRes1080p
            ? CGSize(width: 1920, height: 1080)
            : CGSize(width: 1280, height: 720)
        item.preferredForwardBufferDuration = 1.0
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

    private func triggeredSensorNames(for item: AdvancedCameraCardView.CameraItem) -> [String] {
        var ids = item.triggerEntityIDs
        if ids.isEmpty, let areaID = store.areaID(for: item.entityID) {
            ids = store.entities.values
                .filter {
                    $0.domain == .binarySensor
                        && ($0.deviceClass == "motion" || $0.deviceClass == "occupancy" || $0.deviceClass == "person")
                        && store.areaID(for: $0.entityID) == areaID
                }
                .map(\.entityID)
        }
        return ids.compactMap { id in
            guard let snap = store.entity(for: id), snap.isActive else { return nil }
            return snap.friendlyName
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AdvancedCameraCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:advanced-camera-card"),
                    "cameras": .array([
                        .object([
                            "camera_entity": .string("camera.front_door"),
                            "title": .string("Entrée"),
                        ]),
                        .object([
                            "camera_entity": .string("camera.terrace"),
                            "title": .string("Terrasse"),
                        ]),
                    ]),
                ],
                idPrefix: "acc"
            ),
            store: AppStore()
        )
        .frame(width: 640)
    }
}
