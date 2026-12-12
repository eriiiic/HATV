import CoreGraphics
import Foundation
import HATVDesignSystem
import HATVLovelace
import HATVModels
import HATVNetworking
import UIKit

extension AppStore {
    // MARK: - Appearance, Wallpapers, Camera Performance, PiP & Maintenance

    var webrtcSession: HAKitSessionClient {
        session
    }

    func setCameraPreferWebRTC(_ enabled: Bool) {
        cameraPreferWebRTC = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.camera.preferWebRTC.\(serverID)")
        }
    }

    func setPiPAlertsEnabled(_ enabled: Bool) {
        pipAlertsEnabled = enabled
        if !enabled { activeCameraPiP = nil }
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.pip.enabled.\(serverID)")
        }
    }

    func setAmbientShowCameras(_ enabled: Bool) {
        ambientShowCameras = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showCameras.\(serverID)")
        }
    }

    func setAmbientPureBlack(_ enabled: Bool) {
        ambientPureBlack = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.pureBlack.\(serverID)")
        }
    }

    func setAmbientShowDate(_ enabled: Bool) {
        ambientShowDate = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showDate.\(serverID)")
        }
    }

    func setAmbientShowWeather(_ enabled: Bool) {
        ambientShowWeather = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showWeather.\(serverID)")
        }
    }

    func setAmbientShowStatusPills(_ enabled: Bool) {
        ambientShowStatusPills = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showStatusPills.\(serverID)")
        }
    }

    func setAmbientShowPeople(_ enabled: Bool) {
        ambientShowPeople = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showPeople.\(serverID)")
        }
    }

    func setAmbientShowTimers(_ enabled: Bool) {
        ambientShowTimers = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showTimers.\(serverID)")
        }
    }

    func setAmbientShowNowPlaying(_ enabled: Bool) {
        ambientShowNowPlaying = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.ambient.showNowPlaying.\(serverID)")
        }
    }

    func presentCameraPiP(cameraEntityID: String, triggerName: String) {
        // Don't show PiP on top of an already-fullscreen camera or mosaic
        if case .camera = activeOverlay { return }
        if case .mosaic = activeOverlay { return }
        let alert = CameraPiPAlert(cameraEntityID: cameraEntityID, triggerName: triggerName, triggeredAt: Date())
        activeCameraPiP = alert
        let alertID = alert.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, self?.activeCameraPiP?.id == alertID else { return }
            self?.activeCameraPiP = nil
        }
    }

    func dismissCameraPiP() {
        activeCameraPiP = nil
    }

    func checkDoorbellAndMotionPiPTriggers(
        previous: [String: HAEntitySnapshot],
        updated: [String: HAEntitySnapshot]
    ) {
        guard pipAlertsEnabled, !previous.isEmpty, !visibleCameras.isEmpty else { return }
        for (entityID, newSnap) in updated where newSnap.domain == .binarySensor && newSnap.isActive {
            guard let oldSnap = previous[entityID], !oldSnap.isActive else { continue }
            let dc = newSnap.deviceClass?.lowercased() ?? ""
            let lowerID = entityID.lowercased()
            let isDoorbellOrPerson = lowerID.contains("doorbell")
                || lowerID.contains("sonnette")
                || lowerID.contains("person")
                || lowerID.contains("visitor")
                || dc == "motion"
                || dc == "occupancy"
            guard isDoorbellOrPerson else { continue }

            // Match camera by shared deviceID first, then shared areaID, then name similarity
            let sensorReg = entityRegistry[entityID]
            let matchedCamera: HAEntitySnapshot? = visibleCameras.first { cam in
                if let devID = sensorReg?.deviceID, !devID.isEmpty, entityRegistry[cam.entityID]?.deviceID == devID {
                    return true
                }
                if let sensorArea = areaID(for: entityID), areaID(for: cam.entityID) == sensorArea {
                    return true
                }
                let camSlug = cam.entityID.replacingOccurrences(of: "camera.", with: "").lowercased()
                return !camSlug.isEmpty && lowerID.contains(camSlug)
            }

            if let cam = matchedCamera {
                presentCameraPiP(cameraEntityID: cam.entityID, triggerName: newSnap.friendlyName)
                return
            }
        }
    }

    func setDashboardRenderStyle(_ style: DashboardRenderStyle) {
        dashboardRenderStyle = style
        if let serverID = activeServer?.id {
            defaults.set(style.rawValue, forKey: "hatv.dashboard.style.\(serverID)")
        }
    }

    func setBackgroundPreset(_ preset: HATVBackgroundPreset) {
        backgroundPreset = preset
        if let serverID = activeServer?.id {
            defaults.set(preset.rawValue, forKey: "hatv.theme.bg.\(serverID)")
        }
    }

    func setColorThemePreset(_ preset: HATVColorThemePreset) {
        colorThemePreset = preset
        // Selecting an explicit Apple TV palette switches server theme override to Apple TV palette
        setServerThemeSelection(Self.appleTVPaletteSentinel)
        if let serverID = activeServer?.id {
            defaults.set(preset.rawValue, forKey: "hatv.theme.color.\(serverID)")
        }
    }

    func setServerThemeSelection(_ selection: String) {
        selectedServerThemeName = selection
        if let serverID = activeServer?.id {
            defaults.set(selection, forKey: "hatv.theme.server.\(serverID)")
        }
    }

    func setTextScalePreset(_ preset: HATVTextScalePreset) {
        HATypography.setScalePreset(preset)
        textScalePreset = preset
        defaults.set(preset.rawValue, forKey: "hatv.theme.textscale.global")
        if let serverID = activeServer?.id {
            defaults.set(preset.rawValue, forKey: "hatv.theme.textscale.\(serverID)")
        }
    }

    func setPinnedGlobalWallpaper(_ source: String?) {
        let trimmed = source?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        pinnedGlobalWallpaperSource = normalized
        if normalized != nil {
            setBackgroundPreset(.haDefault)
            recordDiscoveredWallpaper(normalized)
        }
        if let serverID = activeServer?.id {
            if let normalized {
                defaults.set(normalized, forKey: "hatv.theme.pinnedWallpaper.\(serverID)")
            } else {
                defaults.removeObject(forKey: "hatv.theme.pinnedWallpaper.\(serverID)")
            }
        }
    }

    func recordDiscoveredWallpaper(_ raw: String?) {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
        guard !discoveredWallpapers.contains(raw) else { return }
        discoveredWallpapers.insert(raw, at: 0)
        if discoveredWallpapers.count > 12 {
            discoveredWallpapers = Array(discoveredWallpapers.prefix(12))
        }
        if let serverID = activeServer?.id {
            defaults.set(discoveredWallpapers, forKey: "hatv.theme.discoveredWallpapers.\(serverID)")
        }
    }

    /// Scans all available background images from installed HA Themes, Lovelace Dashboards/Views,
    /// HA Image Uploads (`image/list`), and HA Media folders (`media_source/browse_media`) for visual selection in Settings.
    func refreshBackgroundGallery(force: Bool = false) async {
        if isLoadingBackgroundGallery { return }
        if !force && !serverBackgroundGallery.isEmpty { return }
        isLoadingBackgroundGallery = true
        defer { isLoadingBackgroundGallery = false }

        var items: [HABackgroundImageItem] = []
        var seen: Set<String> = []

        func addUnique(_ item: HABackgroundImageItem) {
            let clean = item.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, seen.insert(clean).inserted else { return }
            items.append(item)
        }

        // 1. Installed Home Assistant Themes with `lovelace-background` / `background-image`
        for theme in themesCatalog.themes {
            if let rawBG = theme.lovelaceBackground,
               let path = LovelaceViewConfig.cleanCSSURL(rawBG),
               !path.isEmpty {
                addUnique(HABackgroundImageItem(
                    title: theme.name,
                    source: path,
                    category: .theme,
                    folderLabel: "Theme · \(theme.name)"
                ))
            }
        }

        // 2. Current Lovelace Dashboard & View backgrounds
        if let rootBG = lovelaceConfig?.backgroundImagePath, !rootBG.isEmpty {
            addUnique(HABackgroundImageItem(
                title: displayTitle(for: selectedDashboard),
                source: rootBG,
                category: .dashboard,
                folderLabel: "Dashboard · \(displayTitle(for: selectedDashboard))"
            ))
        }
        for view in lovelaceConfig?.views ?? [] {
            if let bg = view.backgroundImagePath, !bg.isEmpty {
                addUnique(HABackgroundImageItem(
                    title: view.title,
                    source: bg,
                    category: .dashboard,
                    folderLabel: "View · \(view.title)"
                ))
            }
        }

        // 3. Previously discovered dashboard/theme wallpapers
        for raw in discoveredWallpapers {
            let filename = URL(fileURLWithPath: raw).deletingPathExtension().lastPathComponent
            let title = filename.isEmpty ? raw : filename.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
            addUnique(HABackgroundImageItem(
                title: title,
                source: raw,
                category: raw.contains("/api/image/serve/") ? .imageUpload : .dashboard,
                folderLabel: raw.contains("/local/") ? "www (/local)" : "Dashboard"
            ))
        }

        // 4. Live Home Assistant server scan (`image/list` + `media_source/browse_media`)
        if !isDemoMode && connectionStatus.isConnected {
            let serverItems = await session.discoverServerBackgroundImages(limit: 48)
            for item in serverItems {
                addUnique(item)
            }
        }

        serverBackgroundGallery = items
    }

    func setCardGlassOpacity(_ opacity: Double?) {
        cardGlassOpacityOverride = opacity
        if let serverID = activeServer?.id {
            defaults.set(opacity ?? 0, forKey: "hatv.theme.glassOpacity.\(serverID)")
        }
    }

    func setCardAppearance(_ appearance: HATVCardAppearance) {
        cardAppearance = appearance
        if let serverID = activeServer?.id {
            defaults.set(appearance.rawValue, forKey: "hatv.theme.cardAppearance.\(serverID)")
        }
    }

    /// True when cards should draw light (Light, or Auto over a bright wallpaper).
    var usesLightCards: Bool {
        let visible = wallpaperLuminance.map { $0 * (1 - wallpaperDimming) }
        return cardAppearance.usesLightCards(wallpaperLuminance: visible)
    }

    /// The visible (dimmed) wallpaper is bright enough that text drawn on it needs a backdrop.
    var hasBrightWallpaper: Bool {
        guard let lum = wallpaperLuminance else { return false }
        return lum * (1 - wallpaperDimming) >= 0.45
    }

    /// Measures the wallpaper's average brightness for the Auto card style.
    func updateWallpaperLuminance(for source: String?) async {
        guard let source, !source.isEmpty else {
            wallpaperLuminance = nil
            return
        }
        guard let image = await fetchAuthenticatedImage(for: source), let cgImage = image.cgImage else {
            return
        }
        // A 16×16 downsample takes a few milliseconds, once per wallpaper change.
        wallpaperLuminance = Self.averageLuminance(of: cgImage)
    }

    /// Relative luminance (0…1) of an image, sampled by drawing it into a 16×16 sRGB bitmap.
    nonisolated static func averageLuminance(of cgImage: CGImage) -> Double? {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            total += 0.2126 * r + 0.7152 * g + 0.0722 * b
        }
        return total / Double(side * side)
    }

    func setWallpaperDimming(_ dimming: Double) {
        wallpaperDimming = min(max(dimming, 0.0), 0.65)
        if let serverID = activeServer?.id {
            defaults.set(wallpaperDimming, forKey: "hatv.theme.dimming.\(serverID)")
        }
    }

    func setCameraDefaultLiveMode(_ enabled: Bool) {
        cameraDefaultLiveMode = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.camera.defaultLive.\(serverID)")
        }
    }

    func setCameraSnapshotInterval(_ seconds: Double) {
        cameraSnapshotInterval = max(2.0, min(seconds, 15.0))
        if let serverID = activeServer?.id {
            defaults.set(cameraSnapshotInterval, forKey: "hatv.camera.snapInterval.\(serverID)")
        }
    }

    func setCameraHighRes1080p(_ enabled: Bool) {
        cameraHighRes1080p = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.camera.highRes1080p.\(serverID)")
        }
    }

    func clearMediaAndHistoryCaches() {
        imageCache.removeAllObjects()
        historyCache.removeAll()
        stateSegmentsCache.removeAll()
        weatherForecastCache.removeAll()
        energySeriesCache.removeAll()
        cameraPreviewURLs.removeAll()
    }

    func reloadThemesAndCurrentDashboard() async {
        if let fetchedThemes = try? await session.fetchThemes() {
            themesCatalog = fetchedThemes
            for t in fetchedThemes.themes {
                if let bg = t.lovelaceBackground, let cleaned = LovelaceViewConfig.cleanCSSURL(bg) {
                    recordDiscoveredWallpaper(cleaned)
                }
            }
        }
        await selectDashboard(selectedDashboard, persistSelection: false)
    }

    func resetAppearanceDefaults() {
        setBackgroundPreset(.haDefault)
        setServerThemeSelection(Self.followHAServerThemeSentinel)
        setPinnedGlobalWallpaper(nil)
        setCardGlassOpacity(nil)
        setWallpaperDimming(0.14)
        setCardAppearance(.dark)
        setTextScalePreset(.standard)
    }
}
