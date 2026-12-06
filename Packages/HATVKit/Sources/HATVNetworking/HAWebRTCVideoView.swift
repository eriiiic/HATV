import Foundation
import SwiftUI

public enum HAWebRTCPlaybackState: Equatable, Sendable {
    case connecting
    case connected
    case failed
}

#if canImport(LiveKitWebRTC) && canImport(UIKit)
import AVFAudio
import LiveKitWebRTC
import UIKit

/// Hardware-accelerated native tvOS WebRTC video view (`LiveKitWebRTC` + `LKRTCMTLVideoView`)
/// speaking Home Assistant's official `camera/webrtc/*` WebSocket signaling protocol.
public struct HAWebRTCVideoView: View {
    let entityID: String
    let session: HAKitSessionClient
    let isMuted: Bool
    let contentMode: ContentMode
    let onStateChange: @MainActor (HAWebRTCPlaybackState) -> Void

    @State private var controller = HAWebRTCStreamController()

    public init(
        entityID: String,
        session: HAKitSessionClient,
        isMuted: Bool = true,
        contentMode: ContentMode = .fill,
        onStateChange: @escaping @MainActor (HAWebRTCPlaybackState) -> Void
    ) {
        self.entityID = entityID
        self.session = session
        self.isMuted = isMuted
        self.contentMode = contentMode
        self.onStateChange = onStateChange
    }

    public var body: some View {
        HAWebRTCMetalRendererView(controller: controller, contentMode: contentMode)
            .task(id: entityID) {
                await controller.start(
                    entityID: entityID,
                    session: session,
                    isMuted: isMuted,
                    onStateChange: onStateChange
                )
            }
            .onChange(of: isMuted) { _, muted in
                controller.setMuted(muted)
            }
            .onDisappear {
                controller.stop()
            }
    }
}

private struct HAWebRTCMetalRendererView: UIViewRepresentable {
    let controller: HAWebRTCStreamController
    let contentMode: ContentMode

    func makeUIView(context: Context) -> LKRTCMTLVideoView {
        let view = LKRTCMTLVideoView(frame: .zero)
        view.videoContentMode = contentMode == .fit ? .scaleAspectFit : .scaleAspectFill
        view.backgroundColor = .clear
        controller.attachVideoView(view)
        return view
    }

    func updateUIView(_ uiView: LKRTCMTLVideoView, context: Context) {
        uiView.videoContentMode = contentMode == .fit ? .scaleAspectFit : .scaleAspectFill
        controller.attachVideoView(uiView)
    }

    static func dismantleUIView(_ uiView: LKRTCMTLVideoView, coordinator: ()) {
        // Track detachment is managed by controller.stop()
    }
}

@MainActor
private final class HAWebRTCStreamController: NSObject {
    private static let sharedFactory: LKRTCPeerConnectionFactory = {
        LKRTCInitializeSSL()
        let encoderFactory = LKRTCDefaultVideoEncoderFactory()
        let decoderFactory = LKRTCDefaultVideoDecoderFactory()
        return LKRTCPeerConnectionFactory(encoderFactory: encoderFactory, decoderFactory: decoderFactory)
    }()

    private weak var videoView: LKRTCMTLVideoView?
    private var peerConnection: LKRTCPeerConnection?
    private var remoteVideoTrack: LKRTCVideoTrack?
    private var remoteAudioTrack: LKRTCAudioTrack?
    private var cancelOfferSubscription: (@Sendable () -> Void)?
    private var timeoutTask: Task<Void, Never>?

    private var entityID: String = ""
    private weak var session: HAKitSessionClient?
    private var sessionID: String?
    private var isMuted: Bool = true
    private var hasReportedTerminalState = false
    private var pendingLocalCandidates: [(candidate: String, sdpMid: String?, sdpMLineIndex: Int32)] = []
    private var pendingRemoteCandidates: [(candidate: String, sdpMid: String?, sdpMLineIndex: Int32)] = []
    private var hasRemoteDescription = false
    private var onStateChange: (@MainActor (HAWebRTCPlaybackState) -> Void)?

    func attachVideoView(_ view: LKRTCMTLVideoView) {
        if videoView !== view {
            if let oldView = videoView, let track = remoteVideoTrack {
                track.remove(oldView)
            }
            videoView = view
            if let track = remoteVideoTrack {
                track.add(view)
            }
        }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        if !muted {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        remoteAudioTrack?.isEnabled = !muted
    }

    func start(
        entityID: String,
        session: HAKitSessionClient,
        isMuted: Bool,
        onStateChange: @escaping @MainActor (HAWebRTCPlaybackState) -> Void
    ) async {
        stop()
        self.entityID = entityID
        self.session = session
        self.isMuted = isMuted
        self.onStateChange = onStateChange
        self.hasReportedTerminalState = false
        self.hasRemoteDescription = false
        onStateChange(.connecting)

        // Start 5s connection watchdog so unsupported cameras fall back to HLS seamlessly
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self, !self.hasReportedTerminalState else { return }
            self.failAndStop()
        }

        let iceServers = await session.fetchWebRTCICEServers(entityID: entityID)
        guard !Task.isCancelled else { return }

        let config = LKRTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.continualGatheringPolicy = .gatherContinually
        config.iceServers = iceServers.map { server in
            if let user = server.username, let cred = server.credential {
                return LKRTCIceServer(urlStrings: server.urls, username: user, credential: cred)
            }
            return LKRTCIceServer(urlStrings: server.urls)
        }

        let constraints = LKRTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = Self.sharedFactory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            failAndStop()
            return
        }
        self.peerConnection = pc

        // Receive-only video & audio transceivers (standard HA camera WebRTC viewer)
        let videoInit = LKRTCRtpTransceiverInit()
        videoInit.direction = .recvOnly
        pc.addTransceiver(of: .video, init: videoInit)

        let audioInit = LKRTCRtpTransceiverInit()
        audioInit.direction = .recvOnly
        pc.addTransceiver(of: .audio, init: audioInit)

        let offerConstraints = LKRTCMediaConstraints(
            mandatoryConstraints: [
                "OfferToReceiveVideo": "true",
                "OfferToReceiveAudio": "true",
            ],
            optionalConstraints: nil
        )

        do {
            let offer = try await createOffer(on: pc, constraints: offerConstraints)
            guard !Task.isCancelled else { return }
            try await setLocalDescription(offer, on: pc)
            guard !Task.isCancelled else { return }

            cancelOfferSubscription = session.subscribeWebRTCOffer(
                entityID: entityID,
                offerSDP: offer.sdp
            ) { [weak self] event in
                Task { @MainActor [weak self] in
                    self?.handleSignalingEvent(event)
                }
            }
            if cancelOfferSubscription == nil {
                failAndStop()
            }
        } catch {
            failAndStop()
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        cancelOfferSubscription?()
        cancelOfferSubscription = nil
        if let view = videoView, let track = remoteVideoTrack {
            track.remove(view)
        }
        remoteVideoTrack = nil
        remoteAudioTrack = nil
        peerConnection?.delegate = nil
        peerConnection?.close()
        peerConnection = nil
        sessionID = nil
        pendingLocalCandidates.removeAll()
        pendingRemoteCandidates.removeAll()
        hasRemoteDescription = false
    }

    private func failAndStop() {
        guard !hasReportedTerminalState else { return }
        hasReportedTerminalState = true
        let callback = onStateChange
        stop()
        callback?(.failed)
    }

    private func markConnected() {
        guard !hasReportedTerminalState else { return }
        hasReportedTerminalState = true
        timeoutTask?.cancel()
        timeoutTask = nil
        onStateChange?(.connected)
    }

    private func handleSignalingEvent(_ event: HAKitSessionClient.HAWebRTCOfferEvent) {
        switch event {
        case .session(let id):
            sessionID = id
            let queued = pendingLocalCandidates
            pendingLocalCandidates.removeAll()
            for cand in queued {
                sendLocalCandidate(cand.candidate, sdpMid: cand.sdpMid, sdpMLineIndex: cand.sdpMLineIndex)
            }

        case .answer(let sdp):
            guard let pc = peerConnection else { return }
            let answerDesc = LKRTCSessionDescription(type: .answer, sdp: sdp)
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await self.setRemoteDescription(answerDesc, on: pc)
                    self.hasRemoteDescription = true
                    let queuedRemote = self.pendingRemoteCandidates
                    self.pendingRemoteCandidates.removeAll()
                    for cand in queuedRemote {
                        let rtcCand = LKRTCIceCandidate(sdp: cand.candidate, sdpMLineIndex: cand.sdpMLineIndex, sdpMid: cand.sdpMid)
                        try? await self.addRemoteCandidate(rtcCand, on: pc)
                    }
                } catch {
                    self.failAndStop()
                }
            }

        case .candidate(let candidate, let sdpMid, let mLine):
            if hasRemoteDescription, let pc = peerConnection {
                let rtcCand = LKRTCIceCandidate(sdp: candidate, sdpMLineIndex: mLine, sdpMid: sdpMid)
                Task { @MainActor in
                    try? await self.addRemoteCandidate(rtcCand, on: pc)
                }
            } else {
                pendingRemoteCandidates.append((candidate, sdpMid, mLine))
            }

        case .error:
            failAndStop()
        }
    }

    private func sendLocalCandidate(_ candidate: String, sdpMid: String?, sdpMLineIndex: Int32) {
        guard let sessionID, let session else {
            pendingLocalCandidates.append((candidate, sdpMid, sdpMLineIndex))
            return
        }
        let targetEntity = entityID
        Task {
            await session.sendWebRTCCandidate(
                entityID: targetEntity,
                sessionID: sessionID,
                candidate: candidate,
                sdpMid: sdpMid,
                sdpMLineIndex: sdpMLineIndex
            )
        }
    }

    private struct UncheckedRTCBox<Value>: @unchecked Sendable {
        let value: Value
    }

    // MARK: - Async Obj-C Bridges

    private func createOffer(on pc: LKRTCPeerConnection, constraints: LKRTCMediaConstraints) async throws -> LKRTCSessionDescription {
        let box: UncheckedRTCBox<LKRTCSessionDescription> = try await withCheckedThrowingContinuation { continuation in
            pc.offer(for: constraints) { sdp, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let sdp {
                    continuation.resume(returning: UncheckedRTCBox(value: sdp))
                } else {
                    continuation.resume(throwing: HAKitSessionError.invalidResponse)
                }
            }
        }
        return box.value
    }

    private func setLocalDescription(_ desc: LKRTCSessionDescription, on pc: LKRTCPeerConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pc.setLocalDescription(desc) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func setRemoteDescription(_ desc: LKRTCSessionDescription, on pc: LKRTCPeerConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pc.setRemoteDescription(desc) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func addRemoteCandidate(_ candidate: LKRTCIceCandidate, on pc: LKRTCPeerConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pc.add(candidate) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}

extension HAWebRTCStreamController: LKRTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didChange stateChanged: LKRTCSignalingState) {}

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didAdd stream: LKRTCMediaStream) {
        let vBox = stream.videoTracks.first.map(UncheckedRTCBox.init)
        let aBox = stream.audioTracks.first.map(UncheckedRTCBox.init)
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let vTrack = vBox?.value {
                self.attachRemoteVideoTrack(vTrack)
            }
            if let aTrack = aBox?.value {
                self.remoteAudioTrack = aTrack
                aTrack.isEnabled = !self.isMuted
            }
        }
    }

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didRemove stream: LKRTCMediaStream) {}

    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: LKRTCPeerConnection) {}

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didChange newState: LKRTCIceConnectionState) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch newState {
            case .connected, .completed:
                if self.remoteVideoTrack != nil {
                    self.markConnected()
                }
            case .failed, .disconnected, .closed:
                if !self.hasReportedTerminalState {
                    self.failAndStop()
                }
            default:
                break
            }
        }
    }

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didChange newState: LKRTCIceGatheringState) {}

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didGenerate candidate: LKRTCIceCandidate) {
        let sdp = candidate.sdp
        let mid = candidate.sdpMid
        let mLine = candidate.sdpMLineIndex
        Task { @MainActor [weak self] in
            self?.sendLocalCandidate(sdp, sdpMid: mid, sdpMLineIndex: mLine)
        }
    }

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didRemove candidates: [LKRTCIceCandidate]) {}

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didOpen dataChannel: LKRTCDataChannel) {}

    nonisolated func peerConnection(_ peerConnection: LKRTCPeerConnection, didStartReceivingOn transceiver: LKRTCRtpTransceiver) {
        let trackBox = transceiver.receiver.track.map(UncheckedRTCBox.init)
        Task { @MainActor [weak self] in
            guard let self, let track = trackBox?.value else { return }
            if let vTrack = track as? LKRTCVideoTrack {
                self.attachRemoteVideoTrack(vTrack)
            } else if let aTrack = track as? LKRTCAudioTrack {
                self.remoteAudioTrack = aTrack
                aTrack.isEnabled = !self.isMuted
            }
        }
    }

    @MainActor
    private func attachRemoteVideoTrack(_ track: LKRTCVideoTrack) {
        if let existing = remoteVideoTrack, existing !== track, let view = videoView {
            existing.remove(view)
        }
        remoteVideoTrack = track
        if let view = videoView {
            track.add(view)
        }
        markConnected()
    }
}
#else
public struct HAWebRTCVideoView: View {
    public init(
        entityID: String,
        session: HAKitSessionClient,
        isMuted: Bool = true,
        contentMode: ContentMode = .fill,
        onStateChange: @escaping @MainActor (HAWebRTCPlaybackState) -> Void
    ) {
        Task { @MainActor in onStateChange(.failed) }
    }

    public var body: some View {
        Color.clear
    }
}
#endif
