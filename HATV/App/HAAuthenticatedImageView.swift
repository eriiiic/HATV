import HATVDesignSystem
import HATVNetworking
import SwiftUI
import UIKit

/// Bounds-locked Home Assistant image loader supporting:
/// - Authenticated Home Assistant API images (`/api/image/serve/<id>/original`, `/api/camera_proxy/...`)
/// - Home Assistant 2024.8+ `media-source://...` wallpaper & image uploads
/// - Local `/local/...` and `/hacsfiles/...` assets via signed/authenticated URLs
/// - External `http://` / `https://` URLs (album art, weather icons, etc.)
struct HAAuthenticatedImageView<Placeholder: View>: View {
    let source: String?
    let store: AppStore
    let contentMode: ContentMode
    private let placeholder: Placeholder

    @State private var loadedImage: UIImage?
    @State private var isLoading = false

    init(
        source: String?,
        store: AppStore,
        contentMode: ContentMode = .fill,
        @ViewBuilder placeholder: () -> Placeholder
    ) {
        self.source = source
        self.store = store
        self.contentMode = contentMode
        self.placeholder = placeholder()
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let loadedImage {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .transition(.opacity)
                } else {
                    placeholder
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        }
        .clipped()
        .task(id: "\(source ?? "")|\(store.connectionStatus.isConnected)") {
            guard let source, !source.isEmpty else {
                loadedImage = nil
                return
            }
            if let cached = store.cachedAuthenticatedImage(for: source) {
                loadedImage = cached
                return
            }
            isLoading = true
            defer { isLoading = false }
            let fetched = await store.fetchAuthenticatedImage(for: source)
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.18)) {
                    loadedImage = fetched
                }
            }
        }
    }
}

extension HAAuthenticatedImageView where Placeholder == Color {
    init(
        source: String?,
        store: AppStore,
        contentMode: ContentMode = .fill
    ) {
        self.init(source: source, store: store, contentMode: contentMode) {
            Color.clear
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        HAAuthenticatedImageView(source: nil, store: AppStore()) {
            Image(systemName: "photo")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
        .frame(width: 320, height: 180)
    }
}
