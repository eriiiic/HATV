import HATVDesignSystem
import SwiftUI
import UIKit

/// Double-buffered Home Assistant camera snapshot view that keeps the last decoded frame
/// visible while fetching the next frame in the background — eliminating `AsyncImage` flicker.
struct LiveCameraSnapshotView: View {
    let entityID: String
    @Bindable var store: AppStore
    var refreshInterval: TimeInterval = 5.0
    var contentMode: ContentMode = .fill

    @State private var displayedImage: UIImage?
    @State private var isLoadingFirstFrame = true

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.07, blue: 0.09)

            if let displayedImage {
                Image(uiImage: displayedImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if isLoadingFirstFrame {
                ProgressView()
                    .tint(.haAccent)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "video.slash.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("Snapshot unavailable")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: entityID) {
            await loadFrame()
            guard refreshInterval > 0 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(refreshInterval))
                guard !Task.isCancelled else { break }
                await loadFrame()
            }
        }
    }

    private func loadFrame() async {
        if let data = await store.fetchCameraSnapshotData(for: entityID),
           let decoded = UIImage(data: data) {
            displayedImage = decoded
        }
        isLoadingFirstFrame = false
    }
}

#Preview {
    LiveCameraSnapshotView(entityID: "camera.front_door", store: AppStore())
        .frame(width: 480, height: 270)
}
