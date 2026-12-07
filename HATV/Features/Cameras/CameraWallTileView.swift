import HATVDesignSystem
import HATVModels
import SwiftUI

/// Strictly proportioned 16:9 camera feed card inside the live camera wall.
/// Guaranteed never to overflow its grid column regardless of the camera stream's native resolution or aspect ratio.
struct CameraWallTileView: View {
    let camera: HAEntitySnapshot
    let areaName: String?
    let isFavorite: Bool
    @Bindable var store: AppStore
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void
    let onHide: () -> Void

    var body: some View {
        Button(action: onSelect) {
            Color.clear
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    ZStack(alignment: .bottomLeading) {
                        LiveCameraSnapshotView(
                            entityID: camera.entityID,
                            store: store,
                            refreshInterval: store.cameraSnapshotInterval,
                            contentMode: .fill
                        )

                        LinearGradient(
                            colors: [.clear, .black.opacity(0.82)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        VStack {
                            HStack {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(camera.isUnavailable ? Color.haWarning : Color.haSuccess)
                                        .frame(width: 8, height: 8)
                                    Text(camera.state.uppercased())
                                        .font(HATypography.overline)
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.6), in: Capsule())

                                Spacer()

                                if isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.haActiveAmber)
                                        .padding(7)
                                        .background(.black.opacity(0.55), in: Circle())
                                }
                            }
                            .padding(14)

                            Spacer()

                            HStack(alignment: .bottom) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(camera.friendlyName)
                                        .font(HATypography.cardTitle)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if let areaName {
                                        Text(areaName)
                                            .font(HATypography.caption)
                                            .foregroundStyle(.white.opacity(0.75))
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .padding(16)
                        }
                    }
                }
                .clipped()
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary))
        .accessibilityLabel(
            [
                camera.friendlyName,
                areaName,
                camera.formattedState,
                isFavorite ? "Favorite" : nil,
            ].compactMap { $0 }.joined(separator: ", ")
        )
        .accessibilityHint("Select to open live fullscreen camera")
        .contextMenu {
            Button(action: onSelect) {
                Label("Open Live Fullscreen", systemImage: "play.fill")
            }
            Button(action: onToggleFavorite) {
                Label(
                    isFavorite ? "Remove from Favorites" : "Pin to Favorites & Top Shelf",
                    systemImage: isFavorite ? "star.slash" : "star.fill"
                )
            }
            Button(role: .destructive, action: onHide) {
                Label("Hide Camera", systemImage: "eye.slash")
            }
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
            store: AppStore(),
            onSelect: {},
            onToggleFavorite: {},
            onHide: {}
        )
        .frame(width: 480)
    }
}
