import HATVDesignSystem
import HATVModels
import SwiftUI

/// Single 16:9 camera feed card inside the live camera wall.
struct CameraWallTileView: View {
    let camera: HAEntitySnapshot
    let areaName: String?
    let isFavorite: Bool
    let previewURL: URL?
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        Button(action: onSelect) {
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
                                placeholder
                            }
                        }
                    } else {
                        placeholder
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 310)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.82)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        HATVStatusPill(
                            title: camera.state.uppercased(),
                            symbolName: "circle.fill",
                            tint: camera.isUnavailable ? .haWarning : .haSuccess
                        )
                        Spacer()
                        if isFavorite {
                            Image(systemName: "star.fill")
                                .font(.title3)
                                .foregroundStyle(.haActiveAmber)
                        }
                    }
                    .padding(18)

                    Spacer()

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(camera.friendlyName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let areaName {
                                Text(areaName)
                                    .font(.callout)
                                    .foregroundStyle(.white.opacity(0.76))
                            }
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                    }
                    .padding(20)
                }
            }
            .frame(height: 310)
        }
        .buttonStyle(.card)
        .contextMenu {
            Button(action: onToggleFavorite) {
                Label(
                    isFavorite ? "Remove from Favorites" : "Pin to Favorites & Top Shelf",
                    systemImage: isFavorite ? "star.slash" : "star.fill"
                )
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.black.opacity(0.55)
            Image(systemName: "video.fill")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CameraWallTileView(
            camera: HAEntitySnapshot(entityID: "camera.front_door", state: "streaming"),
            areaName: "Front Porch",
            isFavorite: true,
            previewURL: nil,
            onSelect: {},
            onToggleFavorite: {}
        )
        .frame(width: 560)
    }
}
