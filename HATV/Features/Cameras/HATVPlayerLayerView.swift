import AVFoundation
import SwiftUI
import UIKit

/// Lightweight, non-focusable `AVPlayerLayer` host for tvOS camera walls, Lovelace cards, and fullscreen feeds.
/// Avoids `AVKit.VideoPlayer` (`AVPlayerViewController`), which hijacks Siri Remote gestures and carries heavy per-instance overhead in multi-camera mosaics.
struct HATVPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> PlayerContainerUIView {
        let view = PlayerContainerUIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = videoGravity
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerContainerUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        if uiView.playerLayer.videoGravity != videoGravity {
            uiView.playerLayer.videoGravity = videoGravity
        }
    }

    static func dismantleUIView(_ uiView: PlayerContainerUIView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }

    final class PlayerContainerUIView: UIView {
        override class var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        var playerLayer: AVPlayerLayer {
            // Safe: layerClass is overridden to AVPlayerLayer.self above.
            layer as! AVPlayerLayer
        }

        override var canBecomeFocused: Bool {
            false
        }
    }
}
