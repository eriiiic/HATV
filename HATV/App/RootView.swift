import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Root tvOS 26 view managing Launch, Onboarding, the native sidebar-adaptable TabView (including Energy),
/// theme/background propagation, full-screen Home Assistant More-Info dialogs, and Live Camera Mosaic.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ServerProfile.createdAt) private var serverProfiles: [ServerProfile]
    @State private var store = AppStore()

    var body: some View {
        let theme = HAThemeConfiguration(
            backgroundPreset: store.backgroundPreset,
            colorPreset: store.colorThemePreset
        )

        ZStack {
            HATVAmbientBackground(lovelaceBackgroundURL: store.activeLovelaceBackgroundURL)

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
        .fullScreenCover(item: $store.moreInfoPresentation) { presentation in
            MoreInfoSheetView(entityID: presentation.entityID, store: store)
        }
        .fullScreenCover(item: $store.cameraPresentation) { presentation in
            CameraFullScreenView(presentation: presentation, store: store)
        }
        .fullScreenCover(item: $store.mosaicPresentation) { presentation in
            CameraMosaicView(presentation: presentation, store: store)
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

#Preview {
    RootView()
        .modelContainer(for: ServerProfile.self, inMemory: true)
}
