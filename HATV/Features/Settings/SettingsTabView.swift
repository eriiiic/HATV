import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Flagship Apple TV Master-Detail Settings view following tvOS 26 Human Interface Guidelines:
/// - Left sidebar: 6 tactile category rows with live status subtitles & instant focus-preview switching
/// - Right detail pane: Grouped Liquid Glass settings cards covering General, Appearance & Wallpaper,
///   Cameras & Alerts, Living Room & Top Shelf, Servers & Pairing, and Live Diagnostics.
struct SettingsTabView: View {
    enum SettingsCategory: String, CaseIterable, Identifiable, Hashable {
        case general
        case appearance
        case security
        case cameras
        case livingRoom
        case servers
        case diagnostics

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: "General"
            case .appearance: "Appearance"
            case .security: "Security"
            case .cameras: "Cameras & Alerts"
            case .livingRoom: "Ambient & Top Shelf"
            case .servers: "Servers & Pairing"
            case .diagnostics: "Diagnostics"
            }
        }

        var symbolName: String {
            switch self {
            case .general: "slider.horizontal.3"
            case .appearance: "paintbrush.fill"
            case .security: "lock.shield.fill"
            case .cameras: "video.badge.waveform.fill"
            case .livingRoom: "moon.stars.fill"
            case .servers: "server.rack"
            case .diagnostics: "stethoscope"
            }
        }

        /// One accent for every category: the selected row carries the colour, not the category.
        var accent: Color { .haPrimary }

        var description: String {
            switch self {
            case .general: "Layout, text size, viewing profile and remote shortcuts."
            case .appearance: "Theme, wallpaper, card transparency and dashboard columns."
            case .security: "View-only mode, unlock and disarm rules, and the app passcode."
            case .cameras: "Streaming quality, snapshots and doorbell alerts."
            case .livingRoom: "Ambient display, idle timer and the Apple TV Top Shelf."
            case .servers: "Add, edit or remove Home Assistant servers."
            case .diagnostics: "Connection details, dashboard import report and cache tools."
            }
        }
    }

    @Environment(\.haTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Bindable var store: AppStore
    let serverProfiles: [ServerProfile]

    @State private var selectedCategory: SettingsCategory = .general
    @FocusState private var focusedCategory: SettingsCategory?
    @State private var customWallpaperDraft: String = ""
    @State private var selectedBackgroundFilter: HABackgroundImageCategory? = nil
    @State private var isShowingCustomURLInput = false
    @State private var statusBanner: String?
    @State private var isAddingServerManually = false
    @State private var isPairingViaQR = false
    @State private var isSettingPasscode = false
    @State private var pendingPINVerification: (() -> Void)?
    @State private var editingProfile: ServerProfile?

    private var sidebarSections: [(title: String, items: [SettingsCategory])] {
        [
            ("EXPERIENCE", [.general, .appearance, .livingRoom]),
            ("HOME & SAFETY", [.cameras, .security]),
            ("SYSTEM", [.servers, .diagnostics]),
        ]
    }

    var body: some View {
        NavigationStack {
            HStack(alignment: .top, spacing: 0) {
                // MARK: - Left Master Sidebar
                VStack(alignment: .leading, spacing: 20) {
                    // Compact Frosted Status Header Card
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Settings")
                            .font(HATypography.sectionTitle)
                            .foregroundStyle(Color.primary)

                        HStack(spacing: 7) {
                            Circle()
                                .fill(store.connectionStatus.isConnected ? Color.haSuccess : Color.haWarning)
                                .frame(width: 8, height: 8)
                            Text(
                                store.isDemoMode
                                    ? "Sample Home · Demo"
                                    : "\(store.activeServer?.name ?? "Home Assistant") \(store.instanceConfig?.version ?? "")"
                            )
                            .font(HATypography.captionBold)
                            .foregroundStyle(store.connectionStatus.isConnected ? Color.haSuccess : Color.haWarning)
                            .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            ForEach(sidebarSections, id: \.title) { section in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(section.title)
                                        .font(HATypography.overline)
                                        .foregroundStyle(Color.secondary.opacity(0.75))
                                        .padding(.horizontal, 8)

                                    ForEach(section.items) { category in
                                        let isSelected = selectedCategory == category
                                        Button {
                                            selectedCategory = category
                                        } label: {
                                            HStack(spacing: 12) {
                                                Image(systemName: category.symbolName)
                                                    .font(.system(size: 19, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                                                    .frame(width: 24)
                                                Text(sidebarRowTitle(for: category))
                                                    .font(isSelected ? HATypography.tilePrimary.weight(.semibold) : HATypography.tilePrimary)
                                                    .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.86))
                                                    .lineLimit(1)
                                                Spacer(minLength: 4)
                                            }
                                        }
                                        .buttonStyle(
                                            HATVSettingsSidebarButtonStyle(
                                                isSelected: isSelected,
                                                accent: category.accent
                                            )
                                        )
                                        .focused($focusedCategory, equals: category)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(width: 380)
                .padding(.trailing, 32)
                .focusSection()

                // Subtle Full-Height Vertical Divider
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 1)
                    .padding(.vertical, 6)

                // MARK: - Right Detail Pane
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        detailHeader(for: selectedCategory)

                        if let statusBanner {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.haSuccess)
                                Text(statusBanner)
                                    .font(HATypography.captionBold)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.haSuccess.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.haSuccess.opacity(0.45), lineWidth: 1)
                            }
                        }

                        detailContent(for: selectedCategory)
                    }
                    .padding(.leading, 36)
                    .padding(.bottom, 48)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .focusSection()
            }
            .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
            .padding(.top, 28)
            .background {
                HATVAppBackgroundView(store: store)
            }
            .task(id: selectedCategory) {
                if selectedCategory == .appearance {
                    // Focus moving down the sidebar passes over Appearance; only load once it rests here.
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled else { return }
                    await store.refreshBackgroundGallery()
                }
            }
            .onChange(of: focusedCategory) { _, newFocus in
                if let newFocus {
                    selectedCategory = newFocus
                }
            }
            .onAppear {
                customWallpaperDraft = store.pinnedGlobalWallpaperSource ?? ""
            }
            .fullScreenCover(isPresented: $isAddingServerManually) {
                ManualConnectionSheet(
                    store: store,
                    existingProfiles: serverProfiles,
                    prefilledServer: nil
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
            .fullScreenCover(item: $editingProfile) { profile in
                ManualConnectionSheet(
                    store: store,
                    existingProfiles: serverProfiles,
                    prefilledServer: nil,
                    editingProfile: profile
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
            .fullScreenCover(isPresented: $isPairingViaQR) {
                ZStack {
                    HATVAmbientBackground()
                    OnboardingView(
                        store: store,
                        existingProfiles: serverProfiles,
                        onClose: { isPairingViaQR = false }
                    )
                }
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
                .onExitCommand {
                    isPairingViaQR = false
                }
                .onChange(of: serverProfiles.count) { oldCount, newCount in
                    if newCount > oldCount {
                        isPairingViaQR = false
                    }
                }
            }
            .fullScreenCover(isPresented: $isSettingPasscode) {
                PasscodeLockOverlayView(
                    title: store.appPasscodePIN == nil ? "Set 4-Digit App Passcode" : "Change App Passcode",
                    subtitle: "Enter a new 4-digit PIN to lock Home Assistant when this Apple TV wakes or switches apps.",
                    allowCancel: true,
                    onSubmit: { pin in
                        store.setAppPasscodePIN(pin)
                        isSettingPasscode = false
                        showBanner("4-digit App Passcode saved.")
                        return nil
                    },
                    onCancel: {
                        isSettingPasscode = false
                    }
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
            .fullScreenCover(
                isPresented: Binding(
                    get: { pendingPINVerification != nil },
                    set: { if !$0 { pendingPINVerification = nil } }
                )
            ) {
                PasscodeLockOverlayView(
                    title: "Verify Current Passcode",
                    subtitle: "Enter your current 4-digit passcode to modify Security settings.",
                    allowCancel: true,
                    onSubmit: { pin in
                        if pin == store.appPasscodePIN {
                            let action = pendingPINVerification
                            pendingPINVerification = nil
                            action?()
                            return nil
                        }
                        return "Incorrect passcode. Please try again."
                    },
                    onCancel: {
                        pendingPINVerification = nil
                    }
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
        }
    }

    // MARK: - Sidebar Row Titles & Minimal Detail Header

    private func sidebarRowTitle(for category: SettingsCategory) -> String {
        switch category {
        case .security:
            if store.appPasscodePIN != nil {
                return "Security · PIN On"
            }
            if store.securityViewOnlyMode {
                return "Security · View-Only"
            }
            return category.title
        case .servers:
            return store.isDemoMode ? "Servers · Demo" : category.title
        default:
            return category.title
        }
    }

    private func detailHeader(for category: SettingsCategory) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(category.title)
                    .font(HATypography.pageTitle)
                    .foregroundStyle(Color.primary)
                Text(category.description)
                    .font(HATypography.caption)
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func detailContent(for category: SettingsCategory) -> some View {
        switch category {
        case .general:
            generalDetail
        case .appearance:
            appearanceDetail
        case .security:
            securityDetail
        case .cameras:
            camerasDetail
        case .livingRoom:
            livingRoomDetail
        case .servers:
            serversDetail
        case .diagnostics:
            diagnosticsDetail
        }
    }

    // MARK: - 1. General

    private var generalDetail: some View {
        VStack(alignment: .leading, spacing: 22) {
            if store.isDemoMode {
                demoModeBannerGroup
            }

            HATVSettingsGroup(title: "Dashboard & Typography") {
                HATVSettingsRow(
                    title: "Dashboard Layout",
                    subtitle: "HA Layout mirrors your Home Assistant dashboards. TV Layout shows rooms and scenes.",
                    symbolName: "rectangle.3.group.fill",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 10) {
                        Button("HA Layout") {
                            store.setDashboardRenderStyle(.haFaithful)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.dashboardRenderStyle != .tvCurated, tint: .haPrimary))

                        Button("TV Layout") {
                            store.setDashboardRenderStyle(.tvCurated)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.dashboardRenderStyle == .tvCurated, tint: .haPrimary))
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "10-Foot Text Size",
                    subtitle: "Current scale: \(store.textScalePreset.title)",
                    symbolName: "textformat.size",
                    tint: .haAccent
                ) {
                    HStack(spacing: 8) {
                        ForEach(HATVTextScalePreset.allCases, id: \.self) { preset in
                            Button(preset.shortTitle) {
                                store.setTextScalePreset(preset)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.textScalePreset == preset, tint: .haPrimary))
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Room / Viewing Profile",
                    subtitle: "Each profile keeps its own dashboard. Guest turns on View-Only.",
                    symbolName: store.activeViewingProfile.symbolName,
                    tint: .haPrimary
                ) {
                    HStack(spacing: 8) {
                        ForEach(HATVViewingProfile.allCases) { profile in
                            Button(profile.title) {
                                store.selectViewingProfile(profile)
                                showBanner("Switched to \(profile.title) profile.")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.activeViewingProfile == profile, tint: .haPrimary))
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                // Own row: next to four profile pills the button label wrapped onto four lines.
                HATVSettingsRow(
                    title: "Dashboard for \(store.activeViewingProfile.title)",
                    subtitle: "Make this profile open \(store.displayTitle(for: store.selectedDashboard)).",
                    symbolName: "pin.fill",
                    tint: .haPrimary
                ) {
                    Button {
                        store.bindCurrentDashboardToActiveProfile()
                        showBanner("\(store.activeViewingProfile.title) now opens \(store.displayTitle(for: store.selectedDashboard)).")
                    } label: {
                        Label("Use Current Dashboard", systemImage: "pin.fill")
                            .lineLimit(1)
                    }
                    .buttonStyle(HAPillButtonStyle())
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Siri Remote Play/Pause Shortcut",
                    subtitle: "Choose what happens when you press Play/Pause on the dashboard.",
                    symbolName: "playpause.fill",
                    tint: .haAccent
                ) {
                    // Wrap whole pills onto a second row instead of splitting words ("Notificatio/ns").
                    HAFlowLayout(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(HATVPlayPauseShortcut.allCases) { shortcut in
                            Button(shortcut.title) {
                                store.setPlayPauseShortcut(shortcut)
                                showBanner("Play/Pause shortcut set to \(shortcut.title).")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.playPauseShortcut == shortcut, tint: .haAccent))
                            .fixedSize()
                        }
                    }
                    .frame(maxWidth: 620, alignment: .trailing)
                    .focusSection()
                }
            }

            HATVSettingsGroup(title: "Quick Actions") {
                HATVSettingsRow(
                    title: "Reload Dashboards & Registries",
                    subtitle: "Fetch dashboards, themes, areas and labels from Home Assistant again.",
                    symbolName: "arrow.triangle.2.circlepath",
                    tint: .haSuccess
                ) {
                    Button("Reload Now") {
                        Task {
                            await store.reloadMetadataAndClearCaches()
                            showBanner("Reloaded dashboards, themes, and registries.")
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haSuccess))
                }
            }
        }
    }

    // MARK: - 2. Appearance & Wallpaper

    private var appearanceDetail: some View {
        VStack(alignment: .leading, spacing: 22) {
            HATVSettingsGroup(title: "Theme & Background Studio") {
                HATVSettingsRow(
                    title: "Background & Color Theme",
                    subtitle: "\(store.backgroundPreset.title) · \(store.effectiveServerTheme?.name ?? store.colorThemePreset.title)",
                    symbolName: "swatchpalette.fill",
                    tint: .haAccent
                ) {
                    Button {
                        store.activeOverlay = .themePicker
                    } label: {
                        Label("Open Theme Picker", systemImage: "paintbrush.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Card Style",
                    subtitle: store.cardAppearance == .auto
                        ? "Auto: light cards on a bright wallpaper, dark cards otherwise. Now \(store.usesLightCards ? "light" : "dark")."
                        : "Dark or light cards on every dashboard.",
                    symbolName: "rectangle.on.rectangle",
                    tint: .haAccent
                ) {
                    HStack(spacing: 8) {
                        ForEach(HATVCardAppearance.allCases) { appearance in
                            Button(appearance.title) {
                                store.setCardAppearance(appearance)
                                showBanner("Card style set to \(appearance.title).")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cardAppearance == appearance, tint: .haAccent))
                            .fixedSize()
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Card Liquid Glass Transparency",
                    subtitle: "How much of the wallpaper shows through cards.",
                    symbolName: "sparkles.rectangle.stack",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 8) {
                        glassButton(title: "Auto", value: nil)
                        glassButton(title: "Solid", value: 0.92)
                        glassButton(title: "Translucent", value: 0.72)
                        glassButton(title: "Liquid Glass", value: 0.54)
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Wallpaper Dimming",
                    subtitle: "Darken the wallpaper so text stays readable.",
                    symbolName: "sun.min.fill",
                    tint: .haActiveAmber
                ) {
                    HStack(spacing: 8) {
                        dimmingButton(title: "Bright", value: 0.05)
                        dimmingButton(title: "Balanced", value: 0.14)
                        dimmingButton(title: "Cinema", value: 0.34)
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Columns for “\(store.displayTitle(for: store.selectedDashboard))”",
                    subtitle: "Number of columns on this dashboard.",
                    symbolName: "rectangle.split.3x1.fill",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 8) {
                        Button("Auto") {
                            store.setCurrentDashboardColumnOverride(nil)
                            showBanner("Dashboard columns set to Auto.")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.currentDashboardColumnOverride == nil, tint: .haPrimary))

                        ForEach([2, 3, 4], id: \.self) { cols in
                            Button("\(cols) Cols") {
                                store.setCurrentDashboardColumnOverride(cols)
                                showBanner("Set \(cols) columns for \(store.displayTitle(for: store.selectedDashboard)).")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.currentDashboardColumnOverride == cols, tint: .haPrimary))
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Reset to Match Home Assistant",
                    subtitle: "Use the Home Assistant theme and automatic columns again.",
                    symbolName: "arrow.counterclockwise.circle.fill",
                    tint: .haWarning
                ) {
                    Button("Reset Appearance") {
                        customWallpaperDraft = ""
                        store.resetAppearanceToMatchHomeAssistant()
                        showBanner("Reset appearance to match Home Assistant defaults.")
                    }
                    .buttonStyle(HAPillButtonStyle(tint: .haWarning))
                }
            }

            HATVSettingsGroup(
                title: "Home Assistant Background & Theme Images",
                subtitle: "Images from your Home Assistant themes, dashboards, uploads and media. Pick one to use everywhere."
            ) {
                // Live Active Backdrop Preview + Quick Actions
                HStack(spacing: 16) {
                    ZStack {
                        if let activeSource = store.effectiveBackgroundImageSource {
                            HAAuthenticatedImageView(source: activeSource, store: store) {
                                Color.white.opacity(0.06)
                            }
                        } else {
                            LinearGradient(
                                colors: [theme.primaryAccent.opacity(0.35), Color.black.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .overlay {
                                Image(systemName: store.backgroundPreset.symbolName)
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.85))
                            }
                        }
                    }
                    .frame(width: 176, height: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.pinnedGlobalWallpaperSource != nil ? "Pinned Global Wallpaper" : "Active Backdrop")
                            .font(HATypography.overline)
                            .foregroundStyle(Color.haAccent)
                        Text(
                            store.pinnedGlobalWallpaperSource.map { src in
                                store.serverBackgroundGallery.first(where: { $0.source == src })?.title
                                    ?? URL(fileURLWithPath: src).deletingPathExtension().lastPathComponent
                            } ?? store.backgroundPreset.title
                        )
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                        Text(store.effectiveBackgroundImageSource ?? "Using built-in Apple TV ambient preset")
                            .font(HATypography.overline)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                await store.refreshBackgroundGallery(force: true)
                                showBanner("Scanned \(store.serverBackgroundGallery.count) background images from Home Assistant.")
                            }
                        } label: {
                            Label(store.isLoadingBackgroundGallery ? "Scanning…" : "Rescan", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haPrimary))

                        if store.pinnedGlobalWallpaperSource != nil {
                            Button {
                                customWallpaperDraft = ""
                                store.setPinnedGlobalWallpaper(nil)
                                showBanner("Cleared pinned wallpaper.")
                            } label: {
                                Label("Clear", systemImage: "xmark.circle")
                            }
                            .buttonStyle(HAPillButtonStyle(tint: .haWarning))
                        }
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Category Filter Pills
                let allImages = store.serverBackgroundGallery
                let filteredImages: [HABackgroundImageItem] = {
                    guard let filter = selectedBackgroundFilter else { return allImages }
                    return allImages.filter { $0.category == filter }
                }()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button("All (\(allImages.count))") {
                            selectedBackgroundFilter = nil
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: selectedBackgroundFilter == nil, tint: .haPrimary))

                        ForEach(HABackgroundImageCategory.allCases) { cat in
                            let count = allImages.filter { $0.category == cat }.count
                            if count > 0 {
                                Button {
                                    selectedBackgroundFilter = (selectedBackgroundFilter == cat) ? nil : cat
                                } label: {
                                    Label("\(cat.title) (\(count))", systemImage: cat.symbolName)
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: selectedBackgroundFilter == cat, tint: .haAccent))
                            }
                        }

                        Button {
                            isShowingCustomURLInput.toggle()
                        } label: {
                            Label("Custom URL", systemImage: "link")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: isShowingCustomURLInput, tint: .haInfo))
                    }
                    .padding(.vertical, 2)
                }

                if store.isLoadingBackgroundGallery && allImages.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Scanning Home Assistant themes, dashboards, uploads, and media folders…")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    .padding(.vertical, 14)
                } else if filteredImages.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No images found in this category.")
                            .font(HATypography.tilePrimary)
                        Text("Upload images in Home Assistant → Media or Settings → Dashboards → Resources, or tap “Theme Picker” above for built-in Apple TV backdrops.")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    .padding(.vertical, 10)
                } else {
                    let cols = [GridItem(.adaptive(minimum: 270, maximum: 350), spacing: 14)]
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(filteredImages) { item in
                            let isPinned = store.pinnedGlobalWallpaperSource == item.source
                            Button {
                                customWallpaperDraft = item.source
                                store.setPinnedGlobalWallpaper(item.source)
                                showBanner("Applied “\(item.title)” globally.")
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    ZStack(alignment: .topTrailing) {
                                        HAAuthenticatedImageView(source: item.source, store: store) {
                                            Color.white.opacity(0.06)
                                                .overlay {
                                                    Image(systemName: item.category.symbolName)
                                                        .font(.system(size: 24))
                                                        .foregroundStyle(Color.secondary)
                                                }
                                        }
                                        .frame(height: 138)
                                        .frame(maxWidth: .infinity)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                        if isPinned {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 20, weight: .bold))
                                                .foregroundStyle(Color.haSuccess)
                                                .padding(8)
                                                .background(.ultraThinMaterial, in: Circle())
                                                .padding(8)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(HATypography.captionBold)
                                            .foregroundStyle(isPinned ? Color.haSuccess : Color.primary)
                                            .lineLimit(1)
                                        HStack(spacing: 5) {
                                            Image(systemName: item.category.symbolName)
                                                .font(.system(size: 10, weight: .semibold))
                                            Text(item.folderLabel)
                                                .lineLimit(1)
                                        }
                                        .font(HATypography.overline)
                                        .foregroundStyle(Color.secondary)
                                    }
                                    .padding(.horizontal, 4)
                                    .padding(.bottom, 2)
                                }
                                .padding(8)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isPinned ? .haSuccess : .haPrimary, cornerRadius: 14))
                        }
                    }
                }

                if isShowingCustomURLInput {
                    Divider().overlay(Color.white.opacity(0.08))
                    HStack(spacing: 12) {
                        TextField("Enter /local/..., /api/image/serve/..., or https:// URL", text: $customWallpaperDraft)
                            .font(HATypography.body)

                        Button {
                            store.setPinnedGlobalWallpaper(customWallpaperDraft)
                            showBanner("Applied custom wallpaper URL globally.")
                        } label: {
                            Label("Apply", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haSuccess))
                    }
                }
            }
        }
    }

    // MARK: - 2B. Security & Guest-Room Mode

    private func requirePINIfConfigured(_ action: @escaping () -> Void) {
        if store.appPasscodePIN != nil {
            pendingPINVerification = action
        } else {
            action()
        }
    }

    private var securityDetail: some View {
        let secConfig = store.securityDashboardConfig
        return VStack(alignment: .leading, spacing: 24) {
            HATVSettingsGroup(
                title: "Auto-Generated Security Dashboard",
                subtitle: "Built from your alarm panels, locks, garage doors, safety sensors, doors, windows, motion and cameras."
            ) {
                HATVSettingsRow(
                    title: "Show Security Tab in Main Menu",
                    subtitle: "Adds Security to the main menu, next to Cameras.",
                    symbolName: "shield.lefthalf.filled",
                    tint: secConfig.isEnabled ? .haSuccess : .secondary
                ) {
                    Button(secConfig.isEnabled ? "Enabled" : "Hidden") {
                        store.updateSecurityDashboardConfig { $0.isEnabled.toggle() }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.isEnabled, tint: .haPrimary, minHeight: 54))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Sections, Cameras, Areas & Sensors",
                    subtitle: "\(secConfig.activeSections.count) of \(SecuritySectionKind.allCases.count) sections active · \(secConfig.featuredCameraIDs.isEmpty ? "Auto cameras" : "\(secConfig.featuredCameraIDs.count) featured") · \(secConfig.excludedAreaIDs.count) areas / \(secConfig.excludedEntityIDs.count) sensors excluded",
                    symbolName: "slider.horizontal.3",
                    tint: .haPrimary
                ) {
                    Button {
                        store.activeOverlay = .securityManage
                    } label: {
                        Label("Customize Security", systemImage: "slider.horizontal.3")
                    }
                    .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 56))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Compact Clear Sensors",
                    subtitle: "When everything is clear, show one summary line instead of every sensor.",
                    symbolName: "checkmark.seal.fill",
                    tint: secConfig.collapseClearSensors ? .haSuccess : .secondary
                ) {
                    Button(secConfig.collapseClearSensors ? "Collapse When Clear" : "Always Expanded") {
                        store.updateSecurityDashboardConfig { $0.collapseClearSensors.toggle() }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.collapseClearSensors, tint: .haSuccess, minHeight: 54))
                }
            }

            HATVSettingsGroup(title: "Emergency Alerts & Automatic PiP") {
                HATVSettingsRow(
                    title: "Global Security Alert Banner",
                    subtitle: "Shows a banner over any screen on smoke, CO, gas, leak or alarm events.",
                    symbolName: "exclamationmark.shield.fill",
                    tint: secConfig.autoAlertBannerEnabled ? .haError : .secondary
                ) {
                    Button(secConfig.autoAlertBannerEnabled ? "Enabled" : "Disabled") {
                        store.updateSecurityDashboardConfig { $0.autoAlertBannerEnabled.toggle() }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.autoAlertBannerEnabled, tint: .haError, minHeight: 54))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Auto-Launch Camera PiP Triggers",
                    subtitle: "Opens the nearest camera when a security event happens.",
                    symbolName: "pip.enter",
                    tint: .haActiveAmber
                ) {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button("Life-Safety") {
                                store.updateSecurityDashboardConfig { $0.autoPiPOnLifeSafety.toggle() }
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.autoPiPOnLifeSafety, tint: .haError, minHeight: 52))

                            Button("Alarm") {
                                store.updateSecurityDashboardConfig { $0.autoPiPOnAlarmTriggered.toggle() }
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.autoPiPOnAlarmTriggered, tint: .haWarning, minHeight: 52))

                            Button("Door Open") {
                                store.updateSecurityDashboardConfig { $0.autoPiPOnDoorOpen.toggle() }
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: secConfig.autoPiPOnDoorOpen, tint: .haPrimary, minHeight: 52))
                        }
                    }
                }
            }

            HATVSettingsGroup(title: "Access & Guest-Room Protection") {
                HATVSettingsRow(
                    title: "Unlock / Disarm / Garage Policy",
                    subtitle: "Choose whether this Apple TV can unlock, disarm or open the garage.",
                    symbolName: "lock.open.trianglebadge.exclamationmark.fill",
                    tint: secConfig.actionProtection == .blocked ? .haSuccess : .haWarning
                ) {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            ForEach(SecurityActionProtection.allCases) { policy in
                                Button(policy.title) {
                                    requirePINIfConfigured {
                                        if policy == .requireAppPIN && store.appPasscodePIN == nil {
                                            isSettingPasscode = true
                                        }
                                        store.setSecurityActionProtection(policy)
                                        showBanner("Security action policy set to \(policy.title).")
                                    }
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(
                                    isSelected: secConfig.actionProtection == policy,
                                    tint: policy == .blocked ? .haSuccess : .haWarning,
                                    minHeight: 52
                                ))
                            }
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "View-Only / Guest Mode",
                    subtitle: "Everything stays visible, but nothing can be switched or changed.",
                    symbolName: "eye.fill",
                    tint: store.securityViewOnlyMode ? .haWarning : .haPrimary
                ) {
                    Button(store.securityViewOnlyMode ? "View-Only Active" : "Full Control") {
                        requirePINIfConfigured {
                            store.setSecurityViewOnlyMode(!store.securityViewOnlyMode)
                            showBanner(store.securityViewOnlyMode ? "View-Only Mode enabled." : "Full device control restored.")
                        }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: store.securityViewOnlyMode, tint: .haWarning, minHeight: 54))
                }
            }

            HATVSettingsGroup(title: "4-Digit App Passcode") {
                HATVSettingsRow(
                    title: "Require Passcode on Launch & Wake",
                    subtitle: store.appPasscodePIN != nil
                        ? "Passcode is stored securely in Apple TV Keychain and protects launch, wake, and PIN-gated security actions."
                        : "Set a 4-digit PIN to restrict Home Assistant access and unlock actions on this Apple TV.",
                    symbolName: "key.horizontal.fill",
                    tint: .haPrimary
                ) {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button(store.appPasscodePIN == nil ? "Set Passcode" : "Change Passcode") {
                                requirePINIfConfigured {
                                    isSettingPasscode = true
                                }
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 54))

                            if store.appPasscodePIN != nil {
                                Button("Lock Now") {
                                    store.lockAppIfPasscodeConfigured()
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(tint: .haWarning, minHeight: 54))

                                Button("Remove") {
                                    requirePINIfConfigured {
                                        store.setAppPasscodePIN(nil)
                                        showBanner("App Passcode removed.")
                                    }
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(tint: .haError, minHeight: 54))
                            }
                        }
                    }
                }
            }
        }
    }

    private var demoModeBannerGroup: some View {
        HATVSettingsGroup(title: "Sample Home Mode") {
            HATVSettingsRow(
                title: "Exploring Built-In Sample Home",
                subtitle: "Everything here is simulated on this Apple TV. Connect your own server whenever you like.",
                symbolName: "sparkles",
                tint: .haAccent
            ) {
                Button {
                    store.exitDemoMode()
                } label: {
                    Label("Exit & Connect Server", systemImage: "server.rack")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
            }
        }
    }

    // MARK: - 3. Cameras & Alerts

    private var camerasDetail: some View {
        VStack(alignment: .leading, spacing: 22) {
            HATVSettingsGroup(title: "Live Streaming Engine") {
                HATVSettingsRow(
                    title: "Prefer WebRTC (Sub-Second Latency)",
                    subtitle: "Lowest delay. Falls back to HLS when WebRTC isn't available.",
                    symbolName: "bolt.horizontal.fill",
                    tint: .haSuccess
                ) {
                    Button(store.cameraPreferWebRTC ? "WebRTC Enabled" : "HLS Only") {
                        store.setCameraPreferWebRTC(!store.cameraPreferWebRTC)
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: store.cameraPreferWebRTC, tint: .haSuccess))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Default Camera Card Playback",
                    subtitle: "How camera cards start: live video or still snapshots.",
                    symbolName: "play.tv.fill",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 8) {
                        Button("Live Stream") { store.setCameraDefaultLiveMode(true) }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cameraDefaultLiveMode, tint: .haSuccess))
                        Button("Snapshots") { store.setCameraDefaultLiveMode(false) }
                            .buttonStyle(HAPillButtonStyle(isSelected: !store.cameraDefaultLiveMode, tint: .haPrimary))
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "HLS Resolution Cap",
                    subtitle: "720p keeps camera grids smooth. 1080p shows more detail.",
                    symbolName: "sparkles.tv.fill",
                    tint: .haAccent
                ) {
                    HStack(spacing: 8) {
                        Button("720p") { store.setCameraHighRes1080p(false) }
                            .buttonStyle(HAPillButtonStyle(isSelected: !store.cameraHighRes1080p, tint: .haPrimary))
                        Button("1080p") { store.setCameraHighRes1080p(true) }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cameraHighRes1080p, tint: .haPrimary))
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Snapshot Refresh Cadence",
                    subtitle: "Used in Snapshot mode and while live streams connect.",
                    symbolName: "timer",
                    tint: .haInfo
                ) {
                    HStack(spacing: 8) {
                        ForEach([2.0, 4.0, 8.0], id: \.self) { sec in
                            Button("\(Int(sec))s") {
                                store.setCameraSnapshotInterval(sec)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: abs(store.cameraSnapshotInterval - sec) < 0.5, tint: .haPrimary))
                        }
                    }
                }
            }

            HATVSettingsGroup(title: "Doorbell & Motion PiP Alerts") {
                HATVSettingsRow(
                    title: "Automatic Picture-in-Picture Alerts",
                    subtitle: "Shows a corner preview when a doorbell rings or motion is detected.",
                    symbolName: "bell.badge.fill",
                    tint: .haActiveAmber
                ) {
                    HStack(spacing: 10) {
                        Button(store.pipAlertsEnabled ? "Enabled" : "Disabled") {
                            store.setPiPAlertsEnabled(!store.pipAlertsEnabled)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.pipAlertsEnabled, tint: .haSuccess))

                        if let sampleCam = store.favoriteCameras.first ?? store.visibleCameras.first {
                            Button("Test PiP") {
                                store.presentCameraPiP(cameraEntityID: sampleCam.entityID, triggerName: "Test Doorbell Alert")
                            }
                            .buttonStyle(HAPillButtonStyle(tint: .haActiveAmber))
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Manage & Reorder Cameras",
                    subtitle: "\(store.visibleCameras.count) visible · \(store.hiddenCameras.count) hidden · \(store.favoriteCameras.count) favorites",
                    symbolName: "arrow.up.arrow.down.circle.fill",
                    tint: .haPrimary
                ) {
                    Button("Manage Cameras") {
                        store.activeOverlay = .cameraManage
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                }
            }
        }
    }

    // MARK: - 4. Living Room & Top Shelf

    private var livingRoomDetail: some View {
        VStack(alignment: .leading, spacing: 22) {
            HATVSettingsGroup(title: "OLED Ambient Display") {
                HATVSettingsRow(
                    title: "Ambient Background Style",
                    subtitle: "Your wallpaper, or pure black with pixel shift for OLED TVs.",
                    symbolName: "moon.stars.fill",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 8) {
                        Button("Wallpaper") {
                            store.setAmbientPureBlack(false)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: !store.ambientPureBlack, tint: .haPrimary))

                        Button("OLED Pure Black") {
                            store.setAmbientPureBlack(true)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.ambientPureBlack, tint: .haPrimary))

                        Button {
                            store.activeOverlay = .ambientDisplay
                        } label: {
                            Label("Full Screen", systemImage: "play.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Show Ambient in Main Menu",
                    subtitle: "For wall displays. Otherwise start it from the dashboard Options menu.",
                    symbolName: "sidebar.left",
                    tint: store.showsAmbientTab ? .haPrimary : .secondary
                ) {
                    Button(store.showsAmbientTab ? "Shown" : "Hidden") {
                        store.setShowsAmbientTab(!store.showsAmbientTab)
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: store.showsAmbientTab, tint: .haPrimary))
                }

                Divider().overlay(Color.white.opacity(0.08))

                HATVSettingsRow(
                    title: "Idle Auto-Launch Timer",
                    subtitle: "Start the ambient display after the remote sits idle.",
                    symbolName: "clock.badge.checkmark",
                    tint: .haAccent
                ) {
                    HStack(spacing: 8) {
                        ForEach([(0, "Off"), (5, "5m"), (10, "10m"), (15, "15m"), (30, "30m")], id: \.0) { opt in
                            Button(opt.1) {
                                store.setAmbientIdleTimeoutMinutes(opt.0)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.ambientIdleTimeoutMinutes == opt.0, tint: .haPrimary))
                        }
                    }
                }
            }

            HATVSettingsGroup(
                title: "What to Show on Ambient Display",
                subtitle: "Choose what the ambient display shows."
            ) {
                ambientToggleRow(
                    title: "Date Below Clock",
                    subtitle: "Show the full weekday, day, and month beneath the giant clock.",
                    symbol: "calendar",
                    isOn: store.ambientShowDate
                ) { store.setAmbientShowDate(!store.ambientShowDate) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "Outdoor Weather & 5-Day Forecast",
                    subtitle: "Current temperature, high/low, humidity, and 5-day forecast cards.",
                    symbol: "cloud.sun.fill",
                    isOn: store.ambientShowWeather
                ) { store.setAmbientShowWeather(!store.ambientShowWeather) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "Home Status Pills",
                    subtitle: "Indoor temperature, active lights count, climate status, and security alerts.",
                    symbol: "lightbulb.fill",
                    isOn: store.ambientShowStatusPills
                ) { store.setAmbientShowStatusPills(!store.ambientShowStatusPills) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "People Home Avatars",
                    subtitle: "Show profile avatars for household members currently at home.",
                    symbol: "person.2.fill",
                    isOn: store.ambientShowPeople
                ) { store.setAmbientShowPeople(!store.ambientShowPeople) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "Live Countdown Timers",
                    subtitle: "Display running Home Assistant timers ticking live beneath the clock.",
                    symbol: "timer",
                    isOn: store.ambientShowTimers
                ) { store.setAmbientShowTimers(!store.ambientShowTimers) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "Now Playing Media Card",
                    subtitle: "Interactive artwork & play/pause pill whenever a media player is playing.",
                    symbol: "music.note",
                    isOn: store.ambientShowNowPlaying
                ) { store.setAmbientShowNowPlaying(!store.ambientShowNowPlaying) }

                Divider().overlay(Color.white.opacity(0.08))

                ambientToggleRow(
                    title: "Favorite Camera Preview",
                    subtitle: "Show a live corner preview of your favorite security camera.",
                    symbol: "video.fill",
                    isOn: store.ambientShowCameras
                ) { store.setAmbientShowCameras(!store.ambientShowCameras) }
            }

            HATVSettingsGroup(title: "Apple TV Home Screen Top Shelf") {
                HATVSettingsRow(
                    title: "Top Shelf Presentation Style",
                    subtitle: "A grid of shortcuts, or a full-width carousel.",
                    symbolName: "tv.fill",
                    tint: .haPrimary
                ) {
                    HStack(spacing: 10) {
                        ForEach(HATVTopShelfDisplayStyle.allCases, id: \.self) { style in
                            Button(style.displayName) {
                                store.setTopShelfDisplayStyle(style)
                                showBanner("Apple TV Top Shelf updated to \(style.displayName).")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.topShelfDisplayStyle == style, tint: .haPrimary))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 5. Servers & Pairing

    private var serversDetail: some View {
        VStack(alignment: .leading, spacing: 22) {
            if store.isDemoMode {
                demoModeBannerGroup
            }

            if !store.isDemoMode, store.activeServer != nil {
                HATVSettingsGroup(title: "This Apple TV in Home Assistant") {
                    HATVSettingsRow(
                        title: store.isRegisteredAsMobileApp ? "Added as a Device" : "Add as a Device",
                        subtitle: store.isRegisteredAsMobileApp
                            ? "Automations can call notify.mobile_app for this TV. Sensors report the current screen and dashboard."
                            : "Lets automations send notifications to this TV, and shows which screen it's on.",
                        symbolName: "appletv.fill",
                        tint: store.isRegisteredAsMobileApp ? .haSuccess : .secondary
                    ) {
                        if store.isRegisteredAsMobileApp {
                            Button(role: .destructive) {
                                store.requestConfirmation(
                                    title: "Stop Using This Apple TV as a Device?",
                                    message: "Notifications stop reaching this TV. To remove the device itself, delete it in Home Assistant › Settings › Devices.",
                                    confirmTitle: "Stop Using",
                                    isDestructive: true
                                ) {
                                    store.forgetHomeAssistantDeviceRegistration()
                                }
                            } label: {
                                Label("Stop Using", systemImage: "xmark.circle")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        } else {
                            Button {
                                Task { await store.registerAsHomeAssistantDevice() }
                            } label: {
                                Label(store.isRegisteringMobileApp ? "Adding…" : "Add Apple TV", systemImage: "plus.circle.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                            .disabled(store.isRegisteringMobileApp || !store.connectionStatus.isConnected)
                        }
                    }
                }
            }

            HATVSettingsGroup(title: "Add Home Assistant Server") {
                HATVSettingsRow(
                    title: "Connect a New Server",
                    subtitle: "Sign in with your iPhone by scanning a code, or enter a URL and token.",
                    symbolName: "qrcode",
                    tint: .haActiveAmber
                ) {
                    HStack(spacing: 10) {
                        Button {
                            isPairingViaQR = true
                        } label: {
                            Label("Sign In with iPhone", systemImage: "qrcode")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                        Button {
                            isAddingServerManually = true
                        } label: {
                            Label("Enter URL and Token", systemImage: "keyboard")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }
            }

            HATVSettingsGroup(title: "Saved Servers (\(serverProfiles.count))") {
                ForEach(Array(serverProfiles.enumerated()), id: \.element.id) { idx, profile in
                    let isCurrent = store.activeServer?.id == profile.id
                    if idx > 0 {
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                    HStack(spacing: 14) {
                        Image(systemName: isCurrent ? "checkmark.circle.fill" : "server.rack")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(isCurrent ? Color.haSuccess : Color.secondary)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.name)
                                .font(HATypography.cardTitle)
                            Text(profile.localURLString)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                            if let remote = profile.remoteURLString, !remote.isEmpty {
                                Text("Remote: \(remote)")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                            }
                        }

                        Spacer()

                        if !isCurrent {
                            Button("Switch") {
                                Task {
                                    await store.activateServer(
                                        profile,
                                        in: serverProfiles,
                                        modelContext: modelContext
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        }

                        Button {
                            editingProfile = profile
                        } label: {
                            Label("Edit Server", systemImage: "pencil")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button(role: .destructive) {
                            store.requestConfirmation(
                                title: "Remove \(profile.name)?",
                                message: "This deletes the saved Home Assistant server profile, stored Keychain token, and local preferences on this Apple TV.",
                                confirmTitle: "Remove Server",
                                isDestructive: true
                            ) {
                                await store.removeServer(
                                    profile,
                                    remainingProfiles: serverProfiles,
                                    modelContext: modelContext
                                )
                            }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haError))
                        .accessibilityLabel("Remove \(profile.name)")
                    }
                }
            }
        }
    }

    // MARK: - 6. Diagnostics & Maintenance

    private var diagnosticsDetail: some View {
        let report = store.buildCurrentDashboardReport()
        return VStack(alignment: .leading, spacing: 22) {
            HATVSettingsGroup(title: "Live Telemetry") {
                let metrics: [(String, String)] = [
                    ("HATV Version", appVersionLabel),
                    ("Home Assistant", store.instanceConfig?.version ?? "—"),
                    ("Connection", store.connectionStatus.label),
                    ("Entities Loaded", "\(store.entities.count)"),
                    ("Areas / Labels", "\(store.areas.count) areas · \(store.labels.count) labels"),
                    ("Cameras / Live Decoders", "\(store.allCameras.count) total · \(store.cameraCoordinator.activeSlots.count)/\(store.cameraCoordinator.maxSimultaneousStreams) active"),
                    ("HA Themes", "\(store.themesCatalog.themes.count) installed"),
                    ("Active Wallpaper", store.effectiveBackgroundImageSource ?? "None (Preset Backdrop)"),
                ]

                let cols = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
                LazyVGrid(columns: cols, alignment: .leading, spacing: 16) {
                    ForEach(metrics, id: \.0) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.0.uppercased())
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                            Text(row.1)
                                .font(HATypography.callout.monospacedDigit())
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            HATVSettingsGroup(
                title: "About This Dashboard · Import Report",
                subtitle: "\(report.dashboardTitle) (/\(report.urlPath)) — \(report.viewCount) views · \(report.totalCards) cards"
            ) {
                if report.customCardCounts.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.haSuccess)
                        Text("Every card on this dashboard is a built-in Home Assistant card.")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Custom HACS Cards Detected")
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.primary)

                        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 8) {
                            ForEach(report.customCardCounts, id: \.type) { entry in
                                let isFallback = report.unsupportedCustomTypes.contains(entry.type)
                                HStack(spacing: 8) {
                                    Image(systemName: isFallback ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                        .foregroundStyle(isFallback ? Color.haWarning : Color.haSuccess)
                                    Text(entry.type)
                                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                                        .lineLimit(1)
                                    Spacer()
                                    Text("×\(entry.count)")
                                        .font(HATypography.captionBold.monospacedDigit())
                                        .foregroundStyle(Color.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }

                        if !report.unsupportedCustomTypes.isEmpty {
                            Text("Cards marked with a warning render using HATV's smart entity fallback tile.")
                                .font(HATypography.overline)
                                .foregroundStyle(Color.haWarning)
                        }
                    }
                }
            }

            HATVSettingsGroup(title: "Maintenance") {
                HATVSettingsRow(
                    title: "Cache & Connection Controls",
                    subtitle: "Clear cached images, reload dashboards or reconnect.",
                    symbolName: "wrench.and.screwdriver.fill",
                    tint: .haInfo
                ) {
                    HStack(spacing: 10) {
                        Button("Clear Image Cache") {
                            store.clearMediaAndHistoryCaches()
                            showBanner("Cleared image & media caches.")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button("Reload Metadata") {
                            Task {
                                await store.reloadMetadataAndClearCaches()
                                showBanner("Reloaded dashboards & metadata.")
                            }
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                        Button("Reconnect") {
                            store.reconnect()
                            showBanner("Reconnecting WebSocket…")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }
            }

            HACardSurface(cornerRadius: 16, padding: 18) {
                HStack(spacing: 12) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.haAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HASS TV Companion · works with Home Assistant")
                            .font(HATypography.cardTitle)
                        Text("Powered by HAKit, LiveKitWebRTC, SwiftUI tvOS 26 Liquid Glass, and SwiftData.")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer()
                }
            }
            .haFocusableReadingSurface()
        }
    }

    // MARK: - Helpers

    private func glassButton(title: String, value: Double?) -> some View {
        let isSelected: Bool = if let value, let current = store.cardGlassOpacityOverride {
            abs(value - current) < 0.03
        } else {
            value == nil && store.cardGlassOpacityOverride == nil
        }
        return Button(title) {
            store.setCardGlassOpacity(value)
        }
        .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: .haPrimary))
    }

    private func dimmingButton(title: String, value: Double) -> some View {
        let isSelected = abs(store.wallpaperDimming - value) < 0.04
        return Button(title) {
            store.setWallpaperDimming(value)
        }
        .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: .haPrimary))
    }

    private func ambientToggleRow(
        title: String,
        subtitle: String,
        symbol: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HATVSettingsRow(title: title, subtitle: subtitle, symbolName: symbol, tint: isOn ? .haPrimary : .secondary) {
            Button(isOn ? "Shown" : "Hidden", action: action)
                .buttonStyle(HAPillButtonStyle(isSelected: isOn, tint: .haPrimary))
        }
    }

    private func showBanner(_ message: String) {
        statusBanner = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            if statusBanner == message {
                statusBanner = nil
            }
        }
    }

    private var appVersionLabel: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.3"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(short) (\(build))"
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        SettingsTabView(store: AppStore(), serverProfiles: [])
    }
    .modelContainer(for: ServerProfile.self, inMemory: true)
}
