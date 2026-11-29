import HATVDesignSystem
import HATVLovelace
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Root tvOS 26 view managing Launch, Onboarding, the native sidebar-adaptable TabView (including Energy),
/// Home Assistant server theme + authenticated wallpaper propagation, More-Info dialogs, Bubble pop-ups, and Live Camera Mosaic.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ServerProfile.createdAt) private var serverProfiles: [ServerProfile]
    @State private var store = AppStore()

    var body: some View {
        let theme = HAThemeConfiguration(
            backgroundPreset: store.backgroundPreset,
            colorPreset: store.colorThemePreset,
            serverTheme: store.effectiveServerTheme
        )
        let bgSource = store.effectiveBackgroundImageSource

        ZStack {
            HATVAmbientBackground(
                hasWallpaper: bgSource != nil,
                wallpaperOpacity: store.effectiveBackgroundOpacity
            ) {
                HAAuthenticatedImageView(source: bgSource, store: store)
            }

            switch store.phase {
            case .launching:
                VStack(spacing: 18) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(.haAccent)
                        .symbolRenderingMode(.hierarchical)

                    Text("Home Assistant")
                        .font(HATypography.pageTitle)

                    ProgressView()
                        .tint(.haAccent)
                }

            case .onboarding:
                OnboardingView(store: store, existingProfiles: serverProfiles)

            case .ready:
                TabView(selection: $store.selectedTab) {
                    Tab(AppTab.dashboards.title, systemImage: AppTab.dashboards.symbolName, value: .dashboards) {
                        DashboardsTabView(store: store)
                    }

                    Tab(AppTab.energy.title, systemImage: AppTab.energy.symbolName, value: .energy) {
                        EnergyTabView(store: store)
                    }

                    Tab(AppTab.areas.title, systemImage: AppTab.areas.symbolName, value: .areas) {
                        AreasTabView(store: store)
                    }

                    Tab(AppTab.cameras.title, systemImage: AppTab.cameras.symbolName, value: .cameras) {
                        CamerasTabView(store: store)
                    }

                    Tab(AppTab.assist.title, systemImage: AppTab.assist.symbolName, value: .assist) {
                        AssistTabView(store: store)
                    }

                    Tab(AppTab.settings.title, systemImage: AppTab.settings.symbolName, value: .settings) {
                        SettingsTabView(store: store, serverProfiles: serverProfiles)
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
            }
        }
        .environment(\.haTheme, theme)
        .task {
            await store.bootstrap(profiles: serverProfiles, modelContext: modelContext)
        }
        .onOpenURL { url in
            store.handleIncomingURL(url, existingProfiles: serverProfiles, modelContext: modelContext)
        }
        .fullScreenCover(item: $store.activeOverlay) { overlay in
            Group {
                switch overlay {
                case .moreInfo(let presentation):
                    MoreInfoSheetView(entityID: presentation.entityID, store: store)

                case .camera(let presentation):
                    CameraFullScreenView(presentation: presentation, store: store)

                case .mosaic(let presentation):
                    CameraMosaicView(presentation: presentation, store: store)

                case .bubblePopup(let popup):
                    BubblePopupOverlayView(popup: popup, store: store)
                }
            }
            .environment(\.haTheme, theme)
        }
        .alert(
            "Home Assistant",
            isPresented: Binding(
                get: { store.alertMessage != nil },
                set: { if !$0 { store.alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.alertMessage ?? "")
        }
    }
}

private struct BubblePopupOverlayView: View {
    let popup: AppStore.BubblePopupPresentation
    let store: AppStore

    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(popup.card.title ?? popup.hash)
                            .font(HATypography.dialogTitle)
                        Spacer()
                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .frame(width: 38, height: 38)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(cornerRadius: 19))
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            let contentCards = popup.card.kind == .verticalStack
                                ? Array(popup.card.childCards.dropFirst())
                                : popup.card.childCards
                            ForEach(contentCards) { child in
                                LovelaceCardRouterView(card: child, store: store)
                            }
                        }
                    }
                }
            }
            .frame(width: 960, height: 760)
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: ServerProfile.self, inMemory: true)
}
