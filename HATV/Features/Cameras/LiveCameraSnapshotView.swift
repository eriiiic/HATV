import HATVDesignSystem
import SwiftUI
import UIKit

/// Double-buffered, strictly bounds-locked Home Assistant camera snapshot view.
/// Uses a layout-neutral `Color` base + `.overlay` + `.clipped()` so panoramic (`32:9`) or portrait (`9:16`)
/// camera streams never expand wider than their parent card or overlap neighboring grid columns.
struct LiveCameraSnapshotView: View {
    let entityID: String
    @Bindable var store: AppStore
    var refreshInterval: TimeInterval = 5.0
    var contentMode: ContentMode = .fill

    @State private var displayedImage: UIImage?
    @State private var loadedEntityID: String?
    @State private var isLoadingFirstFrame = true

    var body: some View {
        Color(red: 0.06, green: 0.07, blue: 0.09)
            .overlay {
                if let displayedImage, loadedEntityID == entityID {
                    snapshotLayer(for: displayedImage)
                } else if isLoadingFirstFrame {
                    ProgressView()
                        .tint(Color.haAccent)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Color.secondary)
                        Text("Snapshot unavailable")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }
            }
            .clipped()
            .task(id: "\(entityID)#\(refreshInterval)") {
                if loadedEntityID != entityID {
                    displayedImage = nil
                    isLoadingFirstFrame = true
                    loadedEntityID = entityID
                    await loadFrame(for: entityID)
                } else if displayedImage == nil {
                    await loadFrame(for: entityID)
                }
                guard refreshInterval > 0 else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(refreshInterval))
                    guard !Task.isCancelled else { break }
                    await loadFrame(for: entityID)
                }
            }
    }

    @ViewBuilder
    private func snapshotLayer(for image: UIImage) -> some View {
        let ratio = image.size.height > 0 ? (image.size.width / image.size.height) : (16.0 / 9.0)
        let isExtremeAspectRatio = ratio > 2.05 || ratio < 1.25

        if contentMode == .fill && isExtremeAspectRatio {
            // Preserve the entire panoramic (32:9) or portrait (9:16 / 4:3) view inside the 16:9 card
            // over a subtle ambient-blurred fill without ever overflowing card width.
            ZStack {
                Color.clear
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 18)
                            .opacity(0.45)
                    }
                    .clipped()

                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
        } else {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        }
    }

    private func loadFrame(for targetEntityID: String) async {
        if let data = await store.fetchCameraSnapshotData(for: targetEntityID),
           !Task.isCancelled,
           targetEntityID == entityID {
            let decoded = await Task.detached(priority: .userInitiated) {
                UIImage(data: data)?.preparingForDisplay() ?? UIImage(data: data)
            }.value
            if !Task.isCancelled, targetEntityID == entityID, let decoded {
                displayedImage = decoded
                loadedEntityID = targetEntityID
            }
        }
        if targetEntityID == entityID {
            isLoadingFirstFrame = false
        }
    }
}

#Preview {
    LiveCameraSnapshotView(entityID: "camera.front_door", store: AppStore())
        .frame(width: 480, height: 270)
}
