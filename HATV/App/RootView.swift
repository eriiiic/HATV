import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI
import UIKit

/// Root tvOS 26 view managing Launch, Onboarding, the native sidebar-adaptable TabView (including Energy),
/// Home Assistant server theme + authenticated wallpaper + 10-foot Text Size propagation, and unified modal overlays.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ServerProfile.createdAt) private var serverProfiles: [ServerProfile]
    @State private var store = AppStore()

    var body: some View {
        let theme = HAThemeConfiguration(
            backgroundPreset: store.backgroundPreset,
            colorPreset: store.colorThemePreset,
            serverTheme: store.effectiveServerTheme,
            textScale: store.textScalePreset,
            cardGlassOpacityOverride: store.cardGlassOpacityOverride,
            wallpaperDimming: store.wallpaperDimming
        )
        ZStack {
            HATVAppBackgroundView(store: store)

            Group {
                switch store.phase {
                case .launching:
                    VStack(spacing: 18) {
                        Image(systemName: "house.fill")
                            .font(.system(size: 56, weight: .semibold))
                            .foregroundStyle(.haAccent)
                            .symbolRenderingMode(.hierarchical)
                            .accessibilityHidden(true)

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

                        Tab(AppTab.areas.title, systemImage: AppTab.areas.symbolName, value: .areas) {
                            AreasTabView(store: store)
                        }

                        Tab(AppTab.cameras.title, systemImage: AppTab.cameras.symbolName, value: .cameras) {
                            CamerasTabView(store: store)
                        }

                        Tab(AppTab.energy.title, systemImage: AppTab.energy.symbolName, value: .energy) {
                            EnergyTabView(store: store)
                        }

                        Tab(AppTab.ambient.title, systemImage: AppTab.ambient.symbolName, value: .ambient) {
                            AmbientDisplayView(store: store, isEmbeddedInTab: true)
                        }

                        Tab(AppTab.assist.title, systemImage: AppTab.assist.symbolName, value: .assist) {
                            AssistTabView(store: store)
                        }

                        TabSection("System") {
                            Tab(AppTab.settings.title, systemImage: AppTab.settings.symbolName, value: AppTab.settings) {
                                SettingsTabView(store: store, serverProfiles: serverProfiles)
                            }
                        }

                        Tab(value: AppTab.search, role: .search) {
                            NavigationStack {
                                QuickEntitySearchSheetView(store: store, isEmbeddedInTab: true)
                            }
                        }
                    }
                    .tabViewStyle(.sidebarAdaptable)
                    .disabled(store.isAppLocked)
                }
            }

            if let pipAlert = store.activeCameraPiP, store.activeOverlay == nil, !store.isAppLocked {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        CameraPiPOverlayView(alert: pipAlert, store: store)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.activeCameraPiP?.id)
            }
            if store.isAppLocked, store.phase == .ready {
                PasscodeLockOverlayView(
                    title: "App Locked",
                    subtitle: "Enter your 4-digit passcode to access Home Assistant.",
                    allowCancel: false,
                    onSubmit: { pin in
                        store.unlockApp(with: pin) ? nil : "Incorrect passcode. Please try again."
                    },
                    onCancel: nil
                )
                .transition(.opacity)
                .zIndex(100)
            }
        }
        .preferredColorScheme(.dark)
        .environment(\.haTheme, theme)
        .task {
            await store.bootstrap(profiles: serverProfiles, modelContext: modelContext)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            store.lockAppIfPasscodeConfigured()
        }
        .onOpenURL { url in
            guard !store.isAppLocked else { return }
            store.handleIncomingURL(url, existingProfiles: serverProfiles, modelContext: modelContext)
        }
        .onChange(of: store.activeOverlay, initial: true) { _, newOverlay in
            switch newOverlay {
            case .camera, .mosaic, .ambientDisplay:
                UIApplication.shared.isIdleTimerDisabled = true
            default:
                UIApplication.shared.isIdleTimerDisabled = (store.selectedTab == .ambient)
            }
        }
        .onChange(of: store.selectedTab) { _, newTab in
            if store.activeOverlay == nil {
                UIApplication.shared.isIdleTimerDisabled = (newTab == .ambient)
            }
        }
        .task(id: "\(store.phase == .ready)#\(store.selectedTab)#\(store.selectedViewIndex)#\(store.activeOverlay?.id ?? "none")#\(store.ambientIdleTimeoutMinutes)#\(store.lastInteractionRevision)#\(store.isAppLocked)") {
            guard store.phase == .ready,
                  !store.isAppLocked,
                  store.selectedTab != .ambient,
                  store.activeOverlay == nil,
                  store.ambientIdleTimeoutMinutes > 0 else { return }
            try? await Task.sleep(for: .seconds(store.ambientIdleTimeoutMinutes * 60))
            guard !Task.isCancelled, store.activeOverlay == nil, !store.isAppLocked else { return }
            store.activeOverlay = .ambientDisplay
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .fullScreenCover(item: $store.activeOverlay) { overlay in
            ZStack {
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

                    case .quickSearch:
                        QuickEntitySearchSheetView(store: store)

                    case .themePicker:
                        ThemePickerSheetView(store: store)

                    case .cameraManage:
                        CameraManageSheetView(store: store)

                    case .advancedSetup:
                        AdvancedSetupSheetView(store: store)

                    case .ambientDisplay:
                        AmbientDisplayView(store: store)

                    case .notifications:
                        NotificationsInboxSheetView(store: store)
                    }
                }

                if let pipAlert = store.activeCameraPiP, case .ambientDisplay = overlay {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            CameraPiPOverlayView(alert: pipAlert, store: store)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
            .environment(\.haTheme, theme)
            .modifier(StoreAlertsModifier(store: store, isOverlayHost: true))
        }
        .modifier(StoreAlertsModifier(store: store, isOverlayHost: false))
    }
}

private struct StoreAlertsModifier: ViewModifier {
    @Bindable var store: AppStore
    let isOverlayHost: Bool

    private var isActiveSurface: Bool {
        isOverlayHost ? (store.activeOverlay != nil) : (store.activeOverlay == nil)
    }

    func body(content: Content) -> some View {
        content
            .alert(
                "Home Assistant",
                isPresented: Binding(
                    get: { isActiveSurface && store.alertMessage != nil },
                    set: { if !$0 { store.alertMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.alertMessage ?? "")
            }
            .alert(
                store.pendingConfirmation?.title ?? "Confirm Action",
                isPresented: Binding(
                    get: { isActiveSurface && store.pendingConfirmation != nil },
                    set: { if !$0 { store.pendingConfirmation = nil } }
                ),
                presenting: store.pendingConfirmation
            ) { pending in
                Button(pending.confirmTitle, role: pending.isDestructive ? .destructive : nil) {
                    let callback = pending.onConfirm
                    store.pendingConfirmation = nil
                    Task { await callback() }
                }
                Button("Cancel", role: .cancel) {
                    store.pendingConfirmation = nil
                }
            } message: { pending in
                Text(pending.message)
            }
    }
}

private struct BubblePopupOverlayView: View {
    enum FocusArea: Hashable {
        case content
        case headerToggle
        case close
    }

    let popup: AppStore.BubblePopupPresentation
    let store: AppStore
    @FocusState private var focusArea: FocusArea?

    private var headerPopupCard: LovelaceCardConfig? {
        if popup.card.kind == .verticalStack {
            return popup.card.childCards.first
        }
        return popup.card
    }

    private var resolvedTitle: String {
        let candidate = headerPopupCard?.title ?? popup.card.title
        if let candidate, !candidate.isEmpty {
            return store.displayTemplateText(candidate) ?? candidate
        }
        return popup.hash.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }

    var body: some View {
        let headerEntity = headerPopupCard?.entityID.flatMap(store.entity(for:))
        let contentCards = popup.card.kind == .verticalStack
            ? Array(popup.card.childCards.dropFirst())
            : popup.card.childCards

        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Text(resolvedTitle)
                            .font(HATypography.dialogTitle)
                            .lineLimit(1)

                        Spacer()

                        if let headerEntity {
                            let accent = HAEntityColor.accent(for: headerEntity)
                            Button {
                                Task { await store.performPrimaryAction(for: headerEntity) }
                            } label: {
                                Label(
                                    "\(headerEntity.friendlyName) · \(headerEntity.formattedState)",
                                    systemImage: HAIconResolver.symbolName(for: headerEntity)
                                )
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: headerEntity.isActive, tint: accent))
                            .focused($focusArea, equals: .headerToggle)
                        }

                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(cornerRadius: 20))
                        .accessibilityLabel("Close Popup")
                        .focused($focusArea, equals: .close)
                    }
                    .focusSection()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(contentCards) { child in
                                LovelaceCardRouterView(card: child, store: store)
                            }
                        }
                    }
                    .focusSection()
                }
            }
            .frame(width: 1000, height: 780)
        }
        .onAppear {
            focusArea = headerEntity != nil ? .headerToggle : .close
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }
}

/// Reusable full-bleed background placed inside every tvOS 26 `NavigationStack` tab so `TabView` / `NavigationStack`
/// system surfaces never occlude Home Assistant wallpapers, server theme gradients, or ambient Apple TV backdrops.
struct HATVAppBackgroundView: View {
    let store: AppStore

    var body: some View {
        let bgSource = store.effectiveBackgroundImageSource
        HATVAmbientBackground(
            hasWallpaper: bgSource != nil,
            wallpaperOpacity: store.effectiveBackgroundOpacity
        ) {
            HAAuthenticatedImageView(source: bgSource, store: store)
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: ServerProfile.self, inMemory: true)
}
