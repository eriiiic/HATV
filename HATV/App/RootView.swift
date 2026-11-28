import HATVDesignSystem
import HATVNetworking
import SwiftData
import SwiftUI

/// Root tvOS 26 view managing Launch, Onboarding, and the native sidebar-adaptable TabView.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ServerProfile.createdAt) private var serverProfiles: [ServerProfile]
    @State private var store = AppStore()

    var body: some View {
        ZStack {
            HATVAmbientBackground()

            switch store.phase {
            case .launching:
                VStack(spacing: 24) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 72, weight: .semibold))
                        .foregroundStyle(.haAccent)
                        .symbolRenderingMode(.hierarchical)

                    Text("Home Assistant")
                        .font(.largeTitle.weight(.bold))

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
                .tabViewSidebarHeader {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Image(systemName: "house.fill")
                                .foregroundStyle(.haAccent)
                            Text(store.instanceConfig?.locationName ?? store.activeServer?.name ?? "Home Assistant")
                                .font(.headline.weight(.bold))
                                .lineLimit(1)
                        }

                        Text(store.connectionStatus.label)
                            .font(.caption)
                            .foregroundStyle(store.connectionStatus.isConnected ? .haSuccess : .haWarning)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .task {
            await store.bootstrap(profiles: serverProfiles, modelContext: modelContext)
        }
        .onOpenURL { url in
            store.handleIncomingURL(url)
        }
        .sheet(item: $store.moreInfoPresentation) { presentation in
            MoreInfoSheetView(entityID: presentation.entityID, store: store)
        }
        .fullScreenCover(item: $store.cameraPresentation) { presentation in
            CameraFullScreenView(presentation: presentation, store: store)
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
