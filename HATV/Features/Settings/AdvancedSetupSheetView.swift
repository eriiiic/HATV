import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Comprehensive Advanced Setup & Diagnostics modal for power users on Apple TV:
/// 1. Global Wallpaper Manager (pin any auto-discovered HA dashboard/theme wallpaper or custom URL across all dashboards)
/// 2. Card Glass Transparency & Wallpaper Dimming
/// 3. Camera & Streaming Performance (Live HLS vs Snapshots, 720p vs 1080p, refresh cadence, Mosaic grid)
/// 4. Live Server & Theme Diagnostics + Maintenance actions (Reload Themes/Dashboard, Clear Caches, Reset Appearance).
struct AdvancedSetupSheetView: View {
    @Bindable var store: AppStore
    @FocusState private var isDoneFocused: Bool
    @State private var customWallpaperDraft: String = ""
    @State private var statusBanner: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.82)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 26) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Advanced Setup & Diagnostics")
                                .font(HATypography.dialogTitle)
                            Text("Pin global wallpapers across all dashboards, tune glass opacity & camera streaming, and inspect live theme resolution.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        .focused($isDoneFocused)
                    }
                    .focusSection()

                    if let statusBanner {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.haSuccess)
                            Text(statusBanner)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.primary)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.haSuccess.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            globalWallpaperSection
                                .focusSection()

                            glassAndDimmingSection
                                .focusSection()

                            cameraPerformanceSection
                                .focusSection()

                            diagnosticsAndMaintenanceSection
                                .focusSection()
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .frame(width: 1280, height: 880)
        }
        .task {
            customWallpaperDraft = store.pinnedGlobalWallpaperSource ?? ""
            isDoneFocused = true
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }

    // MARK: - 1. Global Wallpaper Across All Dashboards

    private var globalWallpaperSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HATVSectionHeader(
                title: "Global Wallpaper (All Dashboards)",
                subtitle: store.pinnedGlobalWallpaperSource != nil
                    ? "Pinned across dashboards without their own background"
                    : "Pin a wallpaper from TV Dashboard, an HA theme, or a custom URL",
                symbolName: "photo.on.rectangle.angled"
            )

            // Custom URL / HA path input
            HStack(spacing: 12) {
                TextField(
                    "Home Assistant path (/local/bg.jpg, /api/image/serve/...) or https:// URL",
                    text: $customWallpaperDraft
                )
                .font(HATypography.body)

                Button {
                    let trimmed = customWallpaperDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.setPinnedGlobalWallpaper(trimmed.isEmpty ? nil : trimmed)
                    statusBanner = trimmed.isEmpty ? "Cleared global wallpaper." : "Pinned global wallpaper across all dashboards."
                } label: {
                    Label("Apply", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                if store.pinnedGlobalWallpaperSource != nil {
                    Button {
                        customWallpaperDraft = ""
                        store.setPinnedGlobalWallpaper(nil)
                        statusBanner = "Cleared pinned global wallpaper."
                    } label: {
                        Label("Clear", systemImage: "xmark.circle")
                    }
                    .buttonStyle(HAPillButtonStyle(tint: .haWarning))
                }
            }

            if !store.discoveredWallpapers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Discovered from your Home Assistant Dashboards & Themes")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.secondary)

                    let cols = [GridItem(.adaptive(minimum: 320, maximum: 420), spacing: 12)]
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(store.discoveredWallpapers, id: \.self) { source in
                            let isPinned = store.pinnedGlobalWallpaperSource == source
                            Button {
                                customWallpaperDraft = source
                                store.setPinnedGlobalWallpaper(source)
                                statusBanner = "Applied wallpaper across all dashboards."
                            } label: {
                                HStack(spacing: 12) {
                                    HAAuthenticatedImageView(source: source, store: store) {
                                        Color.white.opacity(0.06)
                                    }
                                    .frame(width: 96, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(isPinned ? "Pinned Globally" : "Use on All Dashboards")
                                            .font(HATypography.tilePrimary)
                                            .foregroundStyle(isPinned ? Color.haSuccess : Color.primary)
                                            .lineLimit(1)
                                        Text(source)
                                            .font(HATypography.overline)
                                            .foregroundStyle(Color.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    if isPinned {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.haSuccess)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isPinned ? .haSuccess : .haPrimary))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 2. Card Glass Opacity & Wallpaper Dimming

    private var glassAndDimmingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HATVSectionHeader(
                title: "Card Glass & Wallpaper Dimming",
                subtitle: "Lower card opacity to let your wallpaper or ambient gradient shine through",
                symbolName: "sparkles.rectangle.stack"
            )

            HACardSurface {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Card Surface Transparency")
                                .font(HATypography.cardTitle)
                            Text("Choose how translucent dashboard cards appear over backgrounds.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            glassButton(title: "Auto", value: nil)
                            glassButton(title: "Solid", value: 0.92)
                            glassButton(title: "Translucent", value: 0.72)
                            glassButton(title: "Liquid Glass", value: 0.54)
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Wallpaper Dimming")
                                .font(HATypography.cardTitle)
                            Text("Adjust contrast behind dashboard text and cards.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            dimmingButton(title: "Bright", value: 0.05)
                            dimmingButton(title: "Balanced", value: 0.14)
                            dimmingButton(title: "Cinema", value: 0.34)
                        }
                    }
                }
            }
        }
    }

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

    // MARK: - 3. Camera & Streaming Performance

    private var cameraPerformanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HATVSectionHeader(
                title: "Camera & Streaming Performance",
                subtitle: "Low-latency HLS streaming & snapshot cadence for multi-camera cards",
                symbolName: "video.badge.waveform.fill"
            )

            HACardSurface {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Live Streaming Protocol")
                                .font(HATypography.cardTitle)
                            Text("WebRTC delivers sub-second latency via Home Assistant / go2rtc, with automatic HLS fallback.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button("WebRTC (Sub-Second)") {
                                store.setCameraPreferWebRTC(true)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cameraPreferWebRTC, tint: .haSuccess))

                            Button("HLS Only") {
                                store.setCameraPreferWebRTC(false)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: !store.cameraPreferWebRTC, tint: .haPrimary))
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Default Camera Card Mode")
                                .font(HATypography.cardTitle)
                            Text("Use live low-latency HLS streams or lightweight periodic snapshots.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button("Live HLS") {
                                store.setCameraDefaultLiveMode(true)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cameraDefaultLiveMode, tint: .haSuccess))

                            Button("Snapshots") {
                                store.setCameraDefaultLiveMode(false)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: !store.cameraDefaultLiveMode, tint: .haPrimary))
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stream Resolution Cap")
                                .font(HATypography.cardTitle)
                            Text("720p keeps multi-camera columns smooth; 1080p maximizes detail.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button("720p Smooth") {
                                store.setCameraHighRes1080p(false)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: !store.cameraHighRes1080p, tint: .haPrimary))

                            Button("1080p Crisp") {
                                store.setCameraHighRes1080p(true)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.cameraHighRes1080p, tint: .haPrimary))
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Snapshot Refresh Cadence")
                                .font(HATypography.cardTitle)
                            Text("Used in Snapshot mode and while live HLS streams initialize.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach([2.0, 4.0, 8.0], id: \.self) { sec in
                                Button("\(Int(sec))s") {
                                    store.setCameraSnapshotInterval(sec)
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: abs(store.cameraSnapshotInterval - sec) < 0.5, tint: .haPrimary))
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Doorbell & Motion PiP Alerts")
                                .font(HATypography.cardTitle)
                            Text("Automatically slide in a live corner preview when a doorbell or motion sensor triggers.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button(store.pipAlertsEnabled ? "Enabled" : "Disabled") {
                                store.setPiPAlertsEnabled(!store.pipAlertsEnabled)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.pipAlertsEnabled, tint: .haSuccess))

                            if let sampleCam = store.favoriteCameras.first ?? store.visibleCameras.first {
                                Button("Test PiP") {
                                    store.activeOverlay = nil
                                    store.presentCameraPiP(cameraEntityID: sampleCam.entityID, triggerName: "Test Doorbell Alert")
                                }
                                .buttonStyle(HAPillButtonStyle(tint: .haActiveAmber))
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ambient Wall-Display Mode")
                                .font(HATypography.cardTitle)
                            Text("Full-screen clock, weather, people home, Now Playing, and optional live camera preview.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button(store.ambientShowCameras ? "Camera Preview: On" : "Camera Preview: Off") {
                                store.setAmbientShowCameras(!store.ambientShowCameras)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: store.ambientShowCameras, tint: .haPrimary))

                            Button {
                                store.activeOverlay = .ambientDisplay
                            } label: {
                                Label("Launch Ambient", systemImage: "moon.stars.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ambient Idle Auto-Launch")
                                .font(HATypography.cardTitle)
                            Text("Automatically enter OLED-safe Ambient Display after inactivity.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach([(0, "Off"), (5, "5m"), (10, "10m"), (15, "15m"), (30, "30m")], id: \.0) { opt in
                                Button(opt.1) {
                                    store.setAmbientIdleTimeoutMinutes(opt.0)
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: store.ambientIdleTimeoutMinutes == opt.0, tint: .haPrimary))
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple TV Top Shelf Style")
                                .font(HATypography.cardTitle)
                            Text("Choose between the sectioned quick-access grid or full-bleed cinematic hero carousel on the Home Screen.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach(HATVTopShelfDisplayStyle.allCases, id: \.self) { style in
                                Button(style.displayName) {
                                    store.setTopShelfDisplayStyle(style)
                                    statusBanner = "Top Shelf updated to \(style.displayName)."
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: store.topShelfDisplayStyle == style, tint: .haPrimary))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 4. Live Diagnostics & Maintenance

    private var diagnosticsAndMaintenanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HATVSectionHeader(
                title: "Live Diagnostics & Maintenance",
                subtitle: "Real-time Home Assistant theme, background, and connection telemetry",
                symbolName: "stethoscope"
            )

            HACardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    let diagRows: [(String, String)] = [
                        ("Home Assistant Version", store.instanceConfig?.version ?? "—"),
                        ("Loaded Entities / Dashboards", "\(store.entities.count) entities · \(store.dashboards.count) dashboards"),
                        ("Installed HA Themes", "\(store.themesCatalog.themes.count) (Profile: \(store.themesCatalog.userSelectedTheme ?? "default"))"),
                        ("Active Theme", store.effectiveServerTheme?.name ?? "Built-in (\(store.colorThemePreset.title))"),
                        ("Background Preset", store.backgroundPreset.title),
                        ("Active Wallpaper Source", store.effectiveBackgroundImageSource ?? "None (using solid/gradient backdrop)"),
                        ("Pinned Global Wallpaper", store.pinnedGlobalWallpaperSource ?? "None"),
                    ]

                    ForEach(diagRows, id: \.0) { label, value in
                        HStack(alignment: .top, spacing: 12) {
                            Text(label)
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                                .frame(width: 280, alignment: .leading)
                            Text(value)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.primary)
                                .lineLimit(2)
                            Spacer(minLength: 0)
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(spacing: 12) {
                        Button {
                            Task {
                                await store.reloadThemesAndCurrentDashboard()
                                statusBanner = "Reloaded Home Assistant themes and active dashboard."
                            }
                        } label: {
                            Label("Reload Themes & Dashboard", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                        Button {
                            store.clearMediaAndHistoryCaches()
                            statusBanner = "Cleared image, weather, and history caches."
                        } label: {
                            Label("Clear Caches", systemImage: "trash")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haWarning))

                        Button {
                            store.resetAppearanceDefaults()
                            customWallpaperDraft = ""
                            statusBanner = "Reset appearance settings to defaults."
                        } label: {
                            Label("Reset Appearance", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haError))

                        Spacer()
                    }
                }
            }
        }
    }
}

#Preview {
    AdvancedSetupSheetView(store: AppStore())
}
