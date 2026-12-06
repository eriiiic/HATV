import Foundation
import HATVDesignSystem
import HATVLovelace
import HATVModels
import HATVNetworking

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

    func setCardGlassOpacity(_ opacity: Double?) {
        cardGlassOpacityOverride = opacity
        if let serverID = activeServer?.id {
            defaults.set(opacity ?? 0, forKey: "hatv.theme.glassOpacity.\(serverID)")
        }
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
        setTextScalePreset(.standard)
    }
}
