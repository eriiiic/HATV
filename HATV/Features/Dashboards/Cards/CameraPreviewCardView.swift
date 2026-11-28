import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `picture-entity` and `picture-glance` camera cards with live snapshot preview
/// and one-click fullscreen HLS playback.
struct CameraPreviewCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entityID = card.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let previewURL = entityID.flatMap { store.cameraPreviewURLs[$0] }

        Button {
            if let entityID {
                if entity?.domain == .camera {
                    store.presentCamera(entityID: entityID)
                } else {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let previewURL {
                        AsyncImage(url: previewURL) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                            default:
                                cameraPlaceholder
                            }
                        }
                    } else {
                        cameraPlaceholder
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 280)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.78)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title ?? entity?.friendlyName ?? "Camera")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(entity?.formattedState ?? "Live")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }
                .padding(20)
            }
            .frame(height: 280)
        }
        .buttonStyle(.card)
        .task(id: entityID) {
            if let entityID, entity?.domain == .camera {
                await store.refreshCameraPreviewURL(for: entityID)
            }
        }
    }

    private var cameraPlaceholder: some View {
        ZStack {
            Color.black.opacity(0.45)
            Image(systemName: "video.fill")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CameraPreviewCardView(
            card: LovelaceCardConfig(json: ["type": .string("picture-entity"), "name": .string("Front Door")], idPrefix: "c"),
            store: AppStore()
        )
        .frame(width: 520)
    }
}
