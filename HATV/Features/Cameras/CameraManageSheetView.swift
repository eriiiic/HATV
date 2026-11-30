import HATVDesignSystem
import HATVModels
import SwiftUI

/// Centered Home Assistant modal for starring Favorite cameras, hiding unwanted/virtual cameras,
/// and reordering camera priority for the Camera Wall and Live Mosaic.
struct CameraManageSheetView: View {
    @Bindable var store: AppStore
    @FocusState private var isDoneFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.75)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 20, padding: 24) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Manage Cameras")
                                .font(HATypography.dialogTitle)
                            Text("Star favorites for Top Shelf, hide virtual feeds, or reorder your Mosaic layout.")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Label("Done", systemImage: "xmark")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        .focused($isDoneFocused)
                        .accessibilityLabel("Done managing cameras")
                    }
                    .focusSection()

                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(Array(store.allCameras.enumerated()), id: \.element.entityID) { index, camera in
                                let isFav = store.favoriteCameraIDs.contains(camera.entityID)
                                let isHidden = store.hiddenCameraIDs.contains(camera.entityID)

                                HStack(spacing: 12) {
                                    Image(systemName: isHidden ? "eye.slash.fill" : "video.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(isHidden ? Color.secondary : Color.haAccent)
                                        .frame(width: 28)
                                        .accessibilityHidden(true)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(camera.friendlyName)
                                            .font(HATypography.tilePrimary)
                                            .foregroundStyle(isHidden ? Color.secondary : Color.primary)
                                            .lineLimit(1)
                                        Text(store.areaName(for: camera.entityID) ?? camera.entityID)
                                            .font(HATypography.caption)
                                            .foregroundStyle(Color.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Button {
                                        store.toggleFavoriteCamera(camera.entityID)
                                    } label: {
                                        Label(isFav ? "Starred" : "Star", systemImage: isFav ? "star.fill" : "star")
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: isFav, tint: .haActiveAmber))
                                    .accessibilityLabel("\(isFav ? "Unstar" : "Star") \(camera.friendlyName)")

                                    Button {
                                        store.toggleHiddenCamera(camera.entityID)
                                    } label: {
                                        Label(isHidden ? "Hidden" : "Visible", systemImage: isHidden ? "eye.slash" : "eye")
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: !isHidden, tint: .haSuccess))
                                    .accessibilityLabel("\(isHidden ? "Show" : "Hide") \(camera.friendlyName)")

                                    Button {
                                        store.moveCamera(entityID: camera.entityID, offset: -1)
                                    } label: {
                                        Image(systemName: "arrow.up")
                                    }
                                    .buttonStyle(HAPillButtonStyle())
                                    .disabled(index == 0)
                                    .accessibilityLabel("Move \(camera.friendlyName) up")

                                    Button {
                                        store.moveCamera(entityID: camera.entityID, offset: 1)
                                    } label: {
                                        Image(systemName: "arrow.down")
                                    }
                                    .buttonStyle(HAPillButtonStyle())
                                    .disabled(index == store.allCameras.count - 1)
                                    .accessibilityLabel("Move \(camera.friendlyName) down")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                    .focusSection()
                }
            }
            .frame(width: 1020, height: 780)
        }
        .task {
            isDoneFocused = true
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }
}

#Preview {
    CameraManageSheetView(store: AppStore())
}
