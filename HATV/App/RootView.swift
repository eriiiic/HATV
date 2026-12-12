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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Slide-in spring for floating alert overlays; disabled entirely under Reduce Motion.
    private var overlayAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)
    }

    var body: some View {
        let theme = HAThemeConfiguration(
            backgroundPreset: store.backgroundPreset,
            colorPreset: store.colorThemePreset,
            serverTheme: store.effectiveServerTheme,
            textScale: store.textScalePreset,
            cardGlassOpacityOverride: store.cardGlassOpacityOverride,
            wallpaperDimming: store.wallpaperDimming,
            lightCards: store.usesLightCards,
            brightWallpaper: store.hasBrightWallpaper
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

                        if store.securityDashboardConfig.isEnabled {
                            Tab(AppTab.security.title, systemImage: AppTab.security.symbolName, value: .security) {
                                SecurityTabView(store: store)
                            }
                        }

                        if store.showsEnergyTab {
                            Tab(AppTab.energy.title, systemImage: AppTab.energy.symbolName, value: .energy) {
                                EnergyTabView(store: store)
                            }
                        }

                        if store.showsAmbientTab {
                            Tab(AppTab.ambient.title, systemImage: AppTab.ambient.symbolName, value: .ambient) {
                                AmbientDisplayView(store: store, isEmbeddedInTab: true)
                            }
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
                    .disabled(store.isAppLocked || store.pendingPINServiceAction != nil)
                }
            }

            // Connection state for every tab. Dashboards shows its own pill in the top bar; other tabs would
            // otherwise show stale states with no warning. Not focusable, so it never steals Siri Remote focus.
            if store.phase == .ready, !store.isDemoMode, !store.connectionStatus.isConnected,
               store.selectedTab != .dashboards, store.activeOverlay == nil, !store.isAppLocked {
                VStack {
                    Spacer(minLength: 0)
                    HStack {
                        HATVStatusPill(
                            title: store.connectionStatus.label,
                            symbolName: "arrow.triangle.2.circlepath",
                            tint: .haWarning
                        )
                        .accessibilityLabel("Connection: \(store.connectionStatus.label)")
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.bottom, 36)
                .allowsHitTesting(false)
                .zIndex(80)
            }

            // Notifications sent from Home Assistant automations to this Apple TV. Not focusable, so
            // it never interrupts what the remote is doing; it hides itself after 10 seconds.
            VStack {
                if let note = store.activeDeviceNotification, !store.isAppLocked, store.activeSecurityAlert == nil {
                    DeviceNotificationBannerView(notification: note)
                        .transition(.move(edge: .top))
                }
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)
            .animation(overlayAnimation, value: store.activeDeviceNotification?.id)
            .zIndex(85)

            // The animated containers stay mounted so insertion *and* removal animate (an `.animation`
            // inside the `if` is destroyed with the view). Glass slides in/out; it is never opacity-faded.
            VStack {
                if let securityAlert = store.activeSecurityAlert, store.activeOverlay == nil, !store.isAppLocked {
                    GlobalSecurityAlertBannerView(alert: securityAlert, store: store)
                        .transition(.move(edge: .top))
                }
                Spacer(minLength: 0)
            }
            .animation(overlayAnimation, value: store.activeSecurityAlert?.id)
            .zIndex(90)

            VStack {
                Spacer(minLength: 0)
                HStack {
                    Spacer(minLength: 0)
                    if let pipAlert = store.activeCameraPiP, store.activeOverlay == nil, !store.isAppLocked {
                        CameraPiPOverlayView(alert: pipAlert, store: store)
                            .transition(.move(edge: .trailing))
                    }
                }
            }
            .animation(overlayAnimation, value: store.activeCameraPiP?.id)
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
            } else if let pendingAction = store.pendingPINServiceAction, store.phase == .ready {
                PasscodeLockOverlayView(
                    title: pendingAction.title,
                    subtitle: "Enter your 4-digit Security Passcode to authorize this action.",
                    allowCancel: true,
                    onSubmit: { pin in
                        store.executePendingPINAction(with: pin)
                    },
                    onCancel: {
                        store.pendingPINServiceAction = nil
                    }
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
            store.scheduleMobileAppSensorUpdate()
            switch newOverlay {
            case .camera, .mosaic, .ambientDisplay:
                UIApplication.shared.isIdleTimerDisabled = true
            default:
                UIApplication.shared.isIdleTimerDisabled = (store.selectedTab == .ambient)
            }
        }
        .onChange(of: store.selectedDashboard.id) { _, _ in
            store.scheduleMobileAppSensorUpdate()
        }
        .onChange(of: store.selectedTab) { _, newTab in
            store.scheduleMobileAppSensorUpdate()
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
                // The system cover is see-through glass; this scrim stops the dashboard's
                // section titles from reading through the sheet.
                Rectangle()
                    .fill(.regularMaterial)
                    .overlay(Color.black.opacity(0.45))
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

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

                    case .securityManage:
                        SecurityManageSheetView(store: store)
                    }
                }

                if let securityAlert = store.activeSecurityAlert, case .ambientDisplay = overlay {
                    VStack {
                        GlobalSecurityAlertBannerView(alert: securityAlert, store: store)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        Spacer()
                    }
                    .zIndex(90)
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

private struct GlobalSecurityAlertBannerView: View {
    let alert: SecurityAlertBanner
    @Bindable var store: AppStore

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: alert.symbolName)
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Color.white)

            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title)
                    .font(HATypography.sectionTitle)
                    .foregroundStyle(Color.white)
                Text(alert.subtitle)
                    .font(HATypography.callout)
                    .foregroundStyle(Color.white.opacity(0.86))
            }

            Spacer()

            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    if let camID = alert.areaCameraID {
                        Button {
                            store.dismissSecurityAlert()
                            store.presentCamera(entityID: camID, within: store.visibleCameras.map(\.entityID))
                        } label: {
                            Label("View Camera", systemImage: "video.fill")
                        }
                        .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 56))
                    }

                    Button {
                        store.dismissSecurityAlert()
                        store.activeOverlay = nil
                        if store.securityDashboardConfig.isEnabled {
                            store.selectedTab = .security
                        }
                    } label: {
                        Label("Open Security", systemImage: "shield.lefthalf.filled")
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(minHeight: 56))

                    Button {
                        store.dismissSecurityAlert()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(HATVGlassIconButtonStyle(size: 56))
                    .accessibilityLabel("Dismiss Alert")
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 18)
        .frame(maxWidth: 1180)
        // Hosts glass buttons, so the banner itself is a material panel (no glass-on-glass).
        .haPanelSurface(cornerRadius: 24, tint: Color.haError.opacity(0.75))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.haError, lineWidth: 2)
        }
        .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
        .padding(.top, 36)
        .focusSection()
    }
}

private struct DeviceNotificationBannerView: View {
    let notification: HAMobileAppNotification

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.haActiveAmber)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                if let title = notification.title, !title.isEmpty {
                    Text(title)
                        .font(HATypography.sectionTitle)
                }
                Text(notification.message)
                    .font(HATypography.callout)
                    .foregroundStyle(notification.title == nil ? Color.primary : Color.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 18)
        .frame(maxWidth: 1000)
        .haPanelSurface(cornerRadius: 24, tint: Color.black.opacity(0.35))
        .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
        .padding(.top, 36)
        .accessibilityElement(children: .combine)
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
        .task(id: "\(bgSource ?? "")|\(store.connectionStatus.isConnected)") {
            await store.updateWallpaperLuminance(for: bgSource)
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: ServerProfile.self, inMemory: true)
}
