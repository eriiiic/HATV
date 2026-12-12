import AVFAudio
import AVFoundation
import Foundation
import HATVDesignSystem
import HATVLovelace
import HATVModels
import HATVNetworking
import Observation
import SwiftData
import UIKit
#if canImport(TVServices)
import TVServices
#endif

private let simpleStatesRegex = try? NSRegularExpression(
    pattern: #"\{\{\s*states\(\s*['"]([^'"]+)['"]\s*\)\s*\}\}"#
)

/// Central @MainActor coordinator for the active Home Assistant session, live HAKit state cache,
/// registries, Lovelace dashboards, server themes, templates, cameras, mosaic layouts, Assist, and Top Shelf snapshots.
@MainActor
@Observable
final class AppStore {
    static let followHAServerThemeSentinel = "__follow_ha__"
    static let appleTVPaletteSentinel = "__none__"

    enum Phase: Equatable {
        case launching
        case onboarding
        case ready
    }

    struct CameraPresentation: Identifiable, Equatable {
        let cameraIDs: [String]
        let initialIndex: Int
        let autoCycle: Bool

        var id: String { "\(cameraIDs.joined(separator: ","))#\(initialIndex)" }
    }

    struct MosaicPresentation: Identifiable, Equatable {
        let id = UUID()
        let cameraIDs: [String]
        let initialLayout: CameraMosaicLayout
    }

    struct MoreInfoPresentation: Identifiable, Equatable {
        let entityID: String
        var id: String { entityID }
    }

    struct BubblePopupPresentation: Identifiable, Equatable {
        let hash: String
        let card: LovelaceCardConfig
        var id: String { hash }
    }

    enum ActiveOverlay: Identifiable, Equatable {
        case moreInfo(MoreInfoPresentation)
        case camera(CameraPresentation)
        case mosaic(MosaicPresentation)
        case bubblePopup(BubblePopupPresentation)
        case quickSearch
        case themePicker
        case cameraManage
        case advancedSetup
        case ambientDisplay
        case notifications
        case securityManage

        var id: String {
            switch self {
            case .moreInfo(let p): "moreInfo:\(p.id)"
            case .camera(let p): "camera:\(p.id)"
            case .mosaic(let p): "mosaic:\(p.id.uuidString)"
            case .bubblePopup(let p): "bubble:\(p.id)"
            case .quickSearch: "quickSearch"
            case .themePicker: "themePicker"
            case .cameraManage: "cameraManage"
            case .advancedSetup: "advancedSetup"
            case .ambientDisplay: "ambientDisplay"
            case .notifications: "notifications"
            case .securityManage: "securityManage"
            }
        }
    }

    struct CameraPiPAlert: Identifiable, Equatable {
        let id = UUID()
        let cameraEntityID: String
        let triggerName: String
        let triggeredAt: Date
    }

    struct PendingPINServiceAction: Identifiable {
        let id = UUID()
        let title: String
        let domain: String
        let service: String
        let entityIDs: [String]
        let areaIDs: [String]
        let deviceIDs: [String]
        let data: HAJSONObject
    }

    var securityDashboardConfig = HATVSecurityDashboardConfig()
    var activeSecurityAlert: SecurityAlertBanner?
    /// Latest notification Home Assistant sent to this Apple TV (`notify.mobile_app_*`), shown as a banner.
    var activeDeviceNotification: HAMobileAppNotification?
    /// Webhook ID once this Apple TV is registered as a Home Assistant device for the active server.
    var mobileAppWebhookID: String?
    var isRegisteringMobileApp = false
    @ObservationIgnored var mobileAppPushCancel: (@Sendable () -> Void)?
    @ObservationIgnored var mobileAppSensorTask: Task<Void, Never>?
    @ObservationIgnored var lastReportedMobileAppSensors: [String: String] = [:]
    var pendingPINServiceAction: PendingPINServiceAction?

    var phase: Phase = .launching
    var selectedTab: AppTab = .dashboards
    var selectedAreaID: String?
    var connectionStatus: HAConnectionStatus = .disconnected
    var activeServer: ServerProfile?
    var instanceConfig: HAInstanceConfig?

    // Live Home Assistant state & registries
    /// Full live state map. Views that need *all* entities (search, filters, auto-entities) read this and
    /// re-render on any change; views that need specific entities should call `entity(for:)`, which only
    /// re-renders them when those entities change.
    var entities: [String: HAEntitySnapshot] = [:] {
        didSet {
            syncEntityObservationBoxes()
            refreshEnergySensorPresenceIfNeeded()
        }
    }
    var entitiesRevision: Int = 1
    var areas: [HAArea] = [] {
        didSet {
            entitiesRevision &+= 1
            rebuildRegistryIndexesUnlessBatching()
        }
    }
    var floors: [HAFloor] = []
    var labels: [HALabel] = []
    var currentUserID: String?
    var devices: [HADevice] = [] {
        didSet { rebuildRegistryIndexesUnlessBatching() }
    }
    var entityRegistry: [String: HAEntityRegistryEntry] = [:] {
        didSet { rebuildRegistryIndexesUnlessBatching() }
    }

    // Dashboards, Lovelace, Server Themes, Typography & Subviews
    var dashboards: [HADashboardSummary] = [.defaultOverview]
    var selectedDashboard: HADashboardSummary = .defaultOverview
    var dashboardRenderStyle: DashboardRenderStyle = .haFaithful
    var backgroundPreset: HATVBackgroundPreset = .haDefault
    var colorThemePreset: HATVColorThemePreset = .haClassic
    var textScalePreset: HATVTextScalePreset = .standard
    var themesCatalog: HAThemesCatalog = .init()
    var selectedServerThemeName: String = AppStore.followHAServerThemeSentinel
    var pinnedGlobalWallpaperSource: String?
    var discoveredWallpapers: [String] = []
    var serverBackgroundGallery: [HABackgroundImageItem] = []
    var isLoadingBackgroundGallery: Bool = false
    var cardGlassOpacityOverride: Double?
    var wallpaperDimming: Double = 0.14
    /// Card style preference (Settings › Appearance). Persisted per server.
    var cardAppearance: HATVCardAppearance = .dark
    /// Average brightness of the visible wallpaper (after dimming), measured when it loads; nil without a wallpaper.
    var wallpaperLuminance: Double?
    var cameraDefaultLiveMode: Bool = true
    var cameraPreferWebRTC: Bool = true
    var cameraSnapshotInterval: Double = 4.0
    var cameraHighRes1080p: Bool = false
    var pipAlertsEnabled: Bool = true
    var activeCameraPiP: CameraPiPAlert?
    var ambientShowCameras: Bool = true
    var ambientPureBlack: Bool = false
    var ambientShowDate: Bool = true
    var ambientShowWeather: Bool = true
    var ambientShowStatusPills: Bool = true
    var ambientShowPeople: Bool = true
    var ambientShowTimers: Bool = true
    var ambientShowNowPlaying: Bool = true
    var ambientIdleTimeoutMinutes: Int = 0
    /// Ordered favourite entities (scenes, scripts, lights, switches…) for the Favorites row and Top Shelf.
    var favoriteEntityIDs: [String] = []
    /// TV Layout arrangement chosen on this Apple TV: room and scene order, and items hidden from it.
    var tvLayoutAreaOrder: [String] = []
    var tvLayoutSceneOrder: [String] = []
    var tvLayoutHiddenIDs: Set<String> = []
    var showsAmbientTab: Bool = UserDefaults.standard.bool(forKey: AppStore.showAmbientTabDefaultsKey)
    var topShelfDisplayStyle: HATVTopShelfDisplayStyle = .sectioned
    var securityAllowUnlocking: Bool = false
    var securityViewOnlyMode: Bool = false
    var appPasscodePIN: String?
    var isAppLocked: Bool = false
    var isDemoMode: Bool = false
    var lastEntitiesUpdatedAt: Date?
    var lastInteractionRevision: Int = 0
    var lovelaceConfig: LovelaceDashboardConfig?
    var selectedViewIndex: Int = 0
    var subviewIndexStack: [Int] = []
    var isLoadingDashboard = false

    // Global hardware video decoder budget coordinator (max 4 simultaneous live streams)
    let cameraCoordinator = CameraStreamCoordinator(maxSimultaneousStreams: 4)

    // On-demand feature caches
    var cameraPreviewURLs: [String: URL] = [:]
    var historyCache: [String: [HAHistoryPoint]] = [:]
    var stateSegmentsCache: [String: [HAStateHistorySegment]] = [:]
    var loadingHistoryKeys: Set<String> = []
    var weatherForecastCache: [String: [HAWeatherForecastEntry]] = [:]
    var logbookCache: [String: [HALogbookEntry]] = [:]
    var todoCache: [String: [HATodoItem]] = [:]
    var calendarCache: [String: [HACalendarEvent]] = [:]
    var energyPrefs: HAEnergyPrefs?
    /// True once any energy or power sensor exists. Drives whether Energy appears in the main menu.
    private(set) var hasEnergySensors = false
    @ObservationIgnored private var energyScanEntityCount = -1
    var energySeriesCache: [String: [HAHistoryPoint]] = [:]
    var energyPeriodHours: Int = 24
    var isLoadingEnergy = false
    var renderedTemplates: [String: String] = [:]

    // Camera preferences (persisted per server in UserDefaults)
    var hiddenCameraIDs: Set<String> = []
    var orderedCameraIDs: [String] = []
    var preferredMosaicLayout: CameraMosaicLayout = .quad2x2

    struct PendingConfirmation: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        let confirmTitle: String
        let isDestructive: Bool
        let onConfirm: @MainActor () async -> Void
    }

    // Assist
    var assistPipelines: [HAAssistPipeline] = []
    var selectedPipelineID: String?
    var assistMessages: [HAAssistMessage] = []
    var assistConversationID: String?
    var isRunningAssist = false
    var assistTTSEnabled = false

    // Unified presentation & alerts (prevents tvOS fullScreenCover dismiss/present races)
    var activeOverlay: ActiveOverlay?
    var alertMessage: String?
    var pendingConfirmation: PendingConfirmation?

    var moreInfoPresentation: MoreInfoPresentation? {
        get {
            if case .moreInfo(let p) = activeOverlay { return p }
            return nil
        }
        set {
            if let newValue {
                activeOverlay = .moreInfo(newValue)
            } else if case .moreInfo = activeOverlay {
                activeOverlay = nil
            }
        }
    }

    var cameraPresentation: CameraPresentation? {
        get {
            if case .camera(let p) = activeOverlay { return p }
            return nil
        }
        set {
            if let newValue {
                activeOverlay = .camera(newValue)
            } else if case .camera = activeOverlay {
                activeOverlay = nil
            }
        }
    }

    var mosaicPresentation: MosaicPresentation? {
        get {
            if case .mosaic(let p) = activeOverlay { return p }
            return nil
        }
        set {
            if let newValue {
                activeOverlay = .mosaic(newValue)
            } else if case .mosaic = activeOverlay {
                activeOverlay = nil
            }
        }
    }

    @ObservationIgnored let session: HAKitSessionClient
    @ObservationIgnored let credentialStore: CredentialStore
    @ObservationIgnored let defaults = UserDefaults.standard
    @ObservationIgnored let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()
    @ObservationIgnored private var hasBootstrapped = false
    @ObservationIgnored private var hasLoadedInitialMetadata = false
    @ObservationIgnored private var hadDisconnectedAfterLoad = false
    @ObservationIgnored private var inFlightTemplates: Set<String> = []
    @ObservationIgnored private var templateSubscriptionCancels: [String: @Sendable () -> Void] = [:]
    @ObservationIgnored private var inFlightForecastKeys: Set<String> = []
    @ObservationIgnored private var inFlightImages: [String: Task<UIImage?, Never>] = [:]
    @ObservationIgnored private var cacheTimestamps: [String: Date] = [:]
    @ObservationIgnored var topShelfSyncTask: Task<Void, Never>?
    @ObservationIgnored var topShelfThumbnailRevision: Int = 0
    @ObservationIgnored var lastSyncedTopShelfSnapshot: HATVTopShelfSnapshot?
    @ObservationIgnored var modelContext: ModelContext?
    @ObservationIgnored var pendingDeepLink: HATVDeepLink?
    @ObservationIgnored private var ttsPlayer: AVPlayer?
    @ObservationIgnored private var ttsEndObserver: Any?

    // Precomputed O(1) registry lookup indexes rebuilt when areas/devices/entityRegistry change
    /// Untracked mirror of `entities`, so `entity(for:)` can read without subscribing to the whole map.
    @ObservationIgnored private var untrackedEntities: [String: HAEntitySnapshot] = [:]
    /// One observable box per entity a view has looked up; only boxes whose entity changed notify.
    @ObservationIgnored private var entityBoxes: [String: EntityObservationBox] = [:]
    /// Set while several registries are assigned together, so the indexes are rebuilt once at the end.
    @ObservationIgnored private var isBatchingRegistryUpdates = false
    @ObservationIgnored private var areaByID: [String: HAArea] = [:]
    @ObservationIgnored private var deviceByID: [String: HADevice] = [:]
    @ObservationIgnored private var resolvedAreaIDByEntityID: [String: String] = [:]
    @ObservationIgnored private var registryEntityIDsByAreaID: [String: [String]] = [:]

    init(
        session: HAKitSessionClient? = nil,
        credentialStore: CredentialStore = KeychainCredentialStore()
    ) {
        self.session = session ?? HAKitSessionClient()
        self.credentialStore = credentialStore
        self.assistTTSEnabled = defaults.bool(forKey: "hatv.assist.tts.enabled")

        if let globalScaleRaw = defaults.string(forKey: "hatv.theme.textscale.global") {
            let initialScale = HATVTextScalePreset(rawValue: globalScaleRaw)
            self.textScalePreset = initialScale
            HATypography.setScalePreset(initialScale)
        }
        if let storedPIN = self.loadSavedAppPasscodePIN() {
            self.appPasscodePIN = storedPIN
            self.isAppLocked = true
        }

        self.session.onStatusChange = { [weak self] status in
            self?.handleConnectionStatusChange(status)
        }
        // HAKitSessionClient already coalesces bursts of state_changed events (150 ms) and reuses
        // unchanged snapshots, so updates are applied directly instead of adding a second delay layer.
        self.session.onEntitiesUpdated = { [weak self] updated in
            self?.applyEntitiesUpdate(updated)
        }
    }

    /// Cheap change test matching HAKit's own `HAEntity` equality: Home Assistant bumps `last_updated`
    /// whenever state or attributes change, so a full attribute-tree comparison is unnecessary.
    private static func snapshotChanged(_ old: HAEntitySnapshot?, _ new: HAEntitySnapshot) -> Bool {
        guard let old else { return true }
        if old.lastUpdated != nil || new.lastUpdated != nil {
            return old.lastUpdated != new.lastUpdated || old.state != new.state
        }
        return old != new
    }

    private func applyEntitiesUpdate(_ updated: [String: HAEntitySnapshot]) {
        let previous = self.entities

        // Compute the delta once (for change detection and incremental JavaScriptCore `__states` patching)
        var changed: [HAEntitySnapshot] = []
        var removed: [String] = []
        for (eid, snap) in updated where Self.snapshotChanged(previous[eid], snap) {
            changed.append(snap)
        }
        for eid in previous.keys where updated[eid] == nil {
            removed.append(eid)
        }
        guard !changed.isEmpty || !removed.isEmpty else { return }

        self.entities = updated
        self.entitiesRevision &+= 1
        self.lastEntitiesUpdatedAt = .now
        if !previous.isEmpty {
            ButtonCardJSEvaluator.patchCachedStates(
                changed: changed,
                removed: removed,
                totalEntityCount: updated.count,
                revision: self.entitiesRevision
            )
        }
        // Trigger detectors only compare old vs new per entity, so hand them just the changed snapshots
        // instead of re-scanning every entity in the home on each update.
        let changedByID = Dictionary(changed.map { ($0.entityID, $0) }, uniquingKeysWith: { _, new in new })
        self.checkDoorbellAndMotionPiPTriggers(previous: previous, updated: changedByID)
        self.checkSecurityAlertsAndPiPTriggers(previous: previous, updated: changedByID)
        self.scheduleTopShelfSync()
    }

    // MARK: - Computed Helpers

    var allCameras: [HAEntitySnapshot] {
        let cameras = entities.values.filter { $0.domain == .camera }
        let orderIndex = Dictionary(uniqueKeysWithValues: orderedCameraIDs.enumerated().map { ($0.element, $0.offset) })
        return cameras.sorted { lhs, rhs in
            switch (orderIndex[lhs.entityID], orderIndex[rhs.entityID]) {
            case let (l?, r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil):
                return lhs.friendlyName.localizedCaseInsensitiveCompare(rhs.friendlyName) == .orderedAscending
            }
        }
    }

    var visibleCameras: [HAEntitySnapshot] {
        allCameras.filter { !hiddenCameraIDs.contains($0.entityID) }
    }

    var hiddenCameras: [HAEntitySnapshot] {
        allCameras.filter { hiddenCameraIDs.contains($0.entityID) }
    }

    var favoriteCameraIDs: Set<String> {
        Set(activeServer?.favoriteCameraIDs ?? [])
    }

    var favoriteCameras: [HAEntitySnapshot] {
        let favs = favoriteCameraIDs
        return visibleCameras.filter { favs.contains($0.entityID) }
    }

    var lightsOnCount: Int {
        entities.values.filter { $0.domain == .light && $0.isActive }.count
    }

    var activeClimateCount: Int {
        entities.values.filter { $0.domain == .climate && $0.isActive }.count
    }

    var activeMediaCount: Int {
        entities.values.filter { $0.domain == .mediaPlayer && $0.isActive }.count
    }

    var activeViewIndex: Int {
        subviewIndexStack.last ?? selectedViewIndex
    }

    var isShowingSubview: Bool {
        !subviewIndexStack.isEmpty
    }

    var currentLovelaceView: LovelaceViewConfig? {
        guard let views = lovelaceConfig?.views, !views.isEmpty else { return nil }
        let idx = activeViewIndex
        if views.indices.contains(idx) {
            return views[idx]
        }
        return views.first
    }

    /// Active Home Assistant server theme resolved from explicit user selection, Lovelace view/dashboard `theme:`,
    /// or Home Assistant's global `default_dark_theme` / `default_theme`.
    var effectiveServerTheme: HAServerTheme? {
        if selectedServerThemeName == Self.appleTVPaletteSentinel {
            return nil
        }
        if selectedServerThemeName == Self.followHAServerThemeSentinel {
            if let viewTheme = themesCatalog.theme(named: currentLovelaceView?.themeName) {
                return viewTheme
            }
            if let dashTheme = themesCatalog.theme(named: lovelaceConfig?.themeName) {
                return dashTheme
            }
            return themesCatalog.activeDefaultTheme
        }
        return themesCatalog.theme(named: selectedServerThemeName)
    }

    /// Disambiguates duplicate dashboard titles (e.g. multiple `"Matemale"` dashboards) by appending `(<urlPath>)`.
    func displayTitle(for dashboard: HADashboardSummary) -> String {
        guard let urlPath = dashboard.normalizedURLPath else {
            return dashboard.title
        }
        let sameTitleCount = dashboards.filter {
            $0.title.caseInsensitiveCompare(dashboard.title) == .orderedSame
        }.count
        return sameTitleCount > 1 ? "\(dashboard.title) (\(urlPath))" : dashboard.title
    }

    /// Raw background image path or `media-source://` URI from the current Lovelace view, dashboard, active HA server theme,
    /// or user-pinned global wallpaper (e.g. reused from `TV Dashboard` across all dashboards).
    var effectiveBackgroundImageSource: String? {
        if let viewBG = currentLovelaceView?.backgroundImagePath, !viewBG.isEmpty {
            return resolveEntityMediaSourceIfNeeded(viewBG)
        }
        if let dashBG = lovelaceConfig?.backgroundImagePath, !dashBG.isEmpty {
            return resolveEntityMediaSourceIfNeeded(dashBG)
        }
        if let themeBG = effectiveServerTheme?.lovelaceBackground,
           let cleaned = LovelaceViewConfig.cleanCSSURL(themeBG) {
            return resolveEntityMediaSourceIfNeeded(cleaned)
        }
        if let pinned = pinnedGlobalWallpaperSource?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pinned.isEmpty {
            return resolveEntityMediaSourceIfNeeded(pinned)
        }
        return nil
    }

    var effectiveBackgroundOpacity: Double {
        currentLovelaceView?.backgroundOpacity ?? lovelaceConfig?.backgroundOpacity ?? 1.0
    }

    private func resolveEntityMediaSourceIfNeeded(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.hasPrefix("media-source://image/") {
            let entityID = String(raw.dropFirst("media-source://image/".count))
            if let pic = entity(for: entityID)?.entityPicturePath, !pic.isEmpty {
                return pic
            }
        } else if lower.hasPrefix("media-source://camera/") {
            let entityID = String(raw.dropFirst("media-source://camera/".count))
            if let pic = entity(for: entityID)?.entityPicturePath, !pic.isEmpty {
                return pic
            }
        }
        return raw
    }

    func cachedAuthenticatedImage(for rawSource: String) -> UIImage? {
        let key = rawSource.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        return imageCache.object(forKey: key as NSString)
    }

    /// Resolves and downloads any Home Assistant wallpaper, `media-source://...` upload, `/api/image/serve/...`,
    /// `/local/...` asset, or external HTTPS artwork URL, attaching HA credentials strictly to the HA server origin.
    func fetchAuthenticatedImage(for rawSource: String?) async -> UIImage? {
        guard let rawSource = rawSource?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawSource.isEmpty else {
            return nil
        }
        if let cached = imageCache.object(forKey: rawSource as NSString) {
            return cached
        }
        if let existing = inFlightImages[rawSource] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> { [weak self] in
            guard let self else { return nil }
            guard let data = await self.loadImageData(for: rawSource) else {
                return nil
            }
            let uiImage = await Task.detached(priority: .userInitiated) {
                UIImage(data: data)?.preparingForDisplay() ?? UIImage(data: data)
            }.value
            guard let uiImage else { return nil }
            let pixelCost = max(1, Int(uiImage.size.width * uiImage.scale * uiImage.size.height * uiImage.scale * 4))
            self.imageCache.setObject(uiImage, forKey: rawSource as NSString, cost: pixelCost)
            return uiImage
        }
        inFlightImages[rawSource] = task
        let image = await task.value
        inFlightImages.removeValue(forKey: rawSource)
        return image
    }

    private func loadImageData(for rawSource: String) async -> Data? {
        let entityResolved = resolveEntityMediaSourceIfNeeded(rawSource)
        let cleaned = LovelaceViewConfig.cleanCSSURL(entityResolved) ?? entityResolved

        // 1. External http(s) URL: only send HA Bearer token if it matches our active HA host
        if cleaned.lowercased().hasPrefix("http://") || cleaned.lowercased().hasPrefix("https://") {
            guard let url = URL(string: cleaned) else { return nil }
            if let haHost = session.baseURL?.host?.lowercased(),
               url.host?.lowercased() == haHost {
                return try? await session.fetchSnapshotData(from: url)
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty else {
                return nil
            }
            return data
        }

        // 2. Home Assistant `media-source://...` URI
        if cleaned.lowercased().hasPrefix("media-source://") {
            if let resolvedURL = try? await session.resolveMediaSourceURL(mediaContentID: cleaned),
               let data = try? await session.fetchSnapshotData(from: resolvedURL) {
                return data
            }
            return nil
        }

        // 3. Server-relative path (`/api/image/serve/...`, `/local/...`, `/hacsfiles/...`, `/media/...`, `/api/image_proxy/...`)
        // Try direct Bearer-authenticated fetch first (since `auth/sign_path` is only needed for browser `<img>` tags),
        // then fall back to `signedURL(for:)`.
        let normalizedPath = cleaned.hasPrefix("/") ? cleaned : "/" + cleaned
        if let directURL = resolvedMediaURL(for: normalizedPath),
           let data = try? await session.fetchSnapshotData(from: directURL) {
            return data
        }
        if let signed = try? await session.signedURL(for: normalizedPath),
           let data = try? await session.fetchSnapshotData(from: signed) {
            return data
        }
        return nil
    }

    /// Per-entity observed lookup: a view calling this re-renders only when *this* entity changes,
    /// not on every state change in the home.
    func entity(for id: String) -> HAEntitySnapshot? {
        if let box = entityBoxes[id] {
            return box.snapshot
        }
        let box = EntityObservationBox(snapshot: untrackedEntities[id])
        entityBoxes[id] = box
        return box.snapshot
    }

    /// Re-scans for energy / power sensors only when the entity set grows or shrinks, so live state
    /// updates (same entity count) never pay for a full scan or re-render the main menu.
    private func refreshEnergySensorPresenceIfNeeded() {
        guard entities.count != energyScanEntityCount else { return }
        energyScanEntityCount = entities.count
        let found = entities.values.contains {
            $0.domain == .sensor && ["energy", "power"].contains($0.deviceClass ?? "")
        }
        if found != hasEnergySensors { hasEnergySensors = found }
    }

    private func syncEntityObservationBoxes() {
        untrackedEntities = entities
        for (id, box) in entityBoxes {
            let latest = untrackedEntities[id]
            switch (box.snapshot, latest) {
            case (nil, nil):
                continue
            case (let old?, let new?):
                if Self.snapshotChanged(old, new) { box.snapshot = new }
            default:
                box.snapshot = latest
            }
        }
    }

    private func rebuildRegistryIndexesUnlessBatching() {
        guard !isBatchingRegistryUpdates else { return }
        rebuildRegistryIndexes()
    }

    /// Assigns areas / devices / entity registry together and rebuilds the lookup indexes exactly once.
    func performRegistryUpdates(_ updates: () -> Void) {
        let wasBatching = isBatchingRegistryUpdates
        isBatchingRegistryUpdates = true
        updates()
        isBatchingRegistryUpdates = wasBatching
        if !wasBatching { rebuildRegistryIndexes() }
    }

    func rebuildRegistryIndexes() {
        areaByID = Dictionary(uniqueKeysWithValues: areas.map { ($0.areaID, $0) })
        deviceByID = Dictionary(uniqueKeysWithValues: devices.map { ($0.id, $0) })

        var resolvedAreaMap: [String: String] = [:]
        resolvedAreaMap.reserveCapacity(entityRegistry.count)
        var groupedByArea: [String: [String]] = [:]

        for (entityID, entry) in entityRegistry {
            let resolvedArea: String?
            if let direct = entry.areaID, !direct.isEmpty {
                resolvedArea = direct
            } else if let deviceID = entry.deviceID,
                      let devArea = deviceByID[deviceID]?.areaID,
                      !devArea.isEmpty {
                resolvedArea = devArea
            } else {
                resolvedArea = nil
            }

            if let resolvedArea {
                resolvedAreaMap[entityID] = resolvedArea
                groupedByArea[resolvedArea, default: []].append(entityID)
            }
        }

        resolvedAreaIDByEntityID = resolvedAreaMap
        registryEntityIDsByAreaID = groupedByArea
    }

    func areaID(for entityID: String) -> String? {
        if let cached = resolvedAreaIDByEntityID[entityID] {
            return cached
        }
        if let entry = entityRegistry[entityID] {
            if let direct = entry.areaID, !direct.isEmpty {
                return direct
            }
            if let deviceID = entry.deviceID,
               let deviceArea = (deviceByID[deviceID] ?? devices.first(where: { $0.id == deviceID }))?.areaID,
               !deviceArea.isEmpty {
                return deviceArea
            }
        }
        return nil
    }

    func areaName(for entityID: String) -> String? {
        guard let id = areaID(for: entityID) else { return nil }
        return areaByID[id]?.name ?? areas.first(where: { $0.areaID == id })?.name
    }

    func deviceName(for entityID: String) -> String? {
        guard let deviceID = entityRegistry[entityID]?.deviceID,
              let device = deviceByID[deviceID] ?? devices.first(where: { $0.id == deviceID }) else {
            return nil
        }
        return device.nameByUser ?? device.name
    }

    /// Resolves an `HAArea` by ID, slug, or diacritic-insensitive display name (used by `area` and `custom:room-summary-card`).
    func resolveArea(matching identifier: String?) -> HAArea? {
        guard let raw = identifier?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let direct = areaByID[raw] {
            return direct
        }
        if let exact = areas.first(where: { $0.areaID.caseInsensitiveCompare(raw) == .orderedSame }) {
            return exact
        }
        let slug = Self.slugify(raw)
        return areas.first { area in
            Self.slugify(area.areaID) == slug || Self.slugify(area.name) == slug
        }
    }

    nonisolated private static func slugify(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    /// Returns true if the entity is not disabled, hidden, diagnostic, or configuration in the entity registry.
    func isPrimaryVisibleEntity(_ entityID: String) -> Bool {
        guard let entry = entityRegistry[entityID] else { return true }
        return entry.isPrimaryUserEntity
    }

    func entities(in area: HAArea) -> [HAEntitySnapshot] {
        if let indexedIDs = registryEntityIDsByAreaID[area.areaID] {
            return indexedIDs
                .compactMap { id -> HAEntitySnapshot? in
                    guard isPrimaryVisibleEntity(id) else { return nil }
                    return entity(for: id)
                }
                .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        }
        if !resolvedAreaIDByEntityID.isEmpty {
            return []
        }
        return entities.values
            .filter { snapshot in
                guard isPrimaryVisibleEntity(snapshot.entityID) else { return false }
                return areaID(for: snapshot.entityID) == area.areaID
            }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    func resolvedMediaURL(for path: String) -> URL? {
        guard let baseURL = session.baseURL else { return nil }
        return HAURLNormalizer.resolve(path: path, relativeTo: baseURL)
    }

    // MARK: - Live Jinja2 Template Resolution

    nonisolated static func containsJinjaTemplate(_ raw: String?) -> Bool {
        guard let raw, !raw.isEmpty else { return false }
        return raw.contains("{{") || raw.contains("{%")
    }

    /// Safe display helper for card titles, subtitles, and badges: never returns raw `{{ ... }}` or `{% ... %}` source.
    func displayTemplateText(_ raw: String?, placeholder: String = "…") -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard Self.containsJinjaTemplate(raw) else { return raw }
        return resolveTemplateText(raw) ?? placeholder
    }

    func resolveTemplateText(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard Self.containsJinjaTemplate(raw) else {
            return raw
        }

        // Schedule live subscription outside synchronous SwiftUI View.body evaluation
        if templateSubscriptionCancels[raw] == nil,
           !inFlightTemplates.contains(raw),
           connectionStatus.isConnected {
            Task { @MainActor [weak self] in
                self?.ensureTemplateSubscription(raw)
            }
        }

        if let cached = renderedTemplates[raw] {
            return cached
        }

        // Fast client-side substitution for simple `{{ states('entity.id') }}` while server evaluates
        if let regex = simpleStatesRegex, !raw.contains("{%") {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            if !matches.isEmpty {
                var result = raw
                for match in matches.reversed() where match.numberOfRanges > 1 {
                    let entityID = ns.substring(with: match.range(at: 1))
                    let replacement = entity(for: entityID)?.formattedState ?? "…"
                    if let swiftRange = Range(match.range, in: result) {
                        result.replaceSubrange(swiftRange, with: replacement)
                    }
                }
                if !result.contains("{{") {
                    return result
                }
            }
        }

        return nil
    }

    func requestServerTemplateEvaluation(_ template: String) {
        ensureTemplateSubscription(template)
    }

    private func ensureTemplateSubscription(_ template: String) {
        guard Self.containsJinjaTemplate(template),
              templateSubscriptionCancels[template] == nil,
              !inFlightTemplates.contains(template),
              connectionStatus.isConnected else {
            return
        }

        if let cancel = session.subscribeTemplate(template, onUpdate: { [weak self] rendered in
            guard let self else { return }
            if self.renderedTemplates[template] != rendered {
                self.renderedTemplates[template] = rendered
            }
        }) {
            templateSubscriptionCancels[template] = cancel
            return
        }

        inFlightTemplates.insert(template)
        Task {
            defer { inFlightTemplates.remove(template) }
            if let rendered = try? await session.renderTemplate(template) {
                let trimmed = rendered.trimmingCharacters(in: .whitespacesAndNewlines)
                if renderedTemplates[template] != trimmed {
                    renderedTemplates[template] = trimmed
                }
            }
        }
    }

    private func cancelAllTemplateSubscriptions() {
        for cancel in templateSubscriptionCancels.values {
            cancel()
        }
        templateSubscriptionCancels.removeAll()
        inFlightTemplates.removeAll()
    }

    private func isCacheFresh(_ key: String, ttl: TimeInterval = 300) -> Bool {
        guard let ts = cacheTimestamps[key] else { return false }
        return Date().timeIntervalSince(ts) < ttl
    }

    private func markCacheFresh(_ key: String) {
        cacheTimestamps[key] = Date()
        pruneFeatureCachesIfNeeded()
    }

    private func pruneFeatureCachesIfNeeded() {
        let maxEntries = 64
        if historyCache.count > maxEntries {
            let excess = historyCache.count - maxEntries
            for k in Array(historyCache.keys.prefix(excess)) { historyCache.removeValue(forKey: k) }
        }
        if stateSegmentsCache.count > maxEntries {
            let excess = stateSegmentsCache.count - maxEntries
            for k in Array(stateSegmentsCache.keys.prefix(excess)) { stateSegmentsCache.removeValue(forKey: k) }
        }
        if weatherForecastCache.count > maxEntries {
            let excess = weatherForecastCache.count - maxEntries
            for k in Array(weatherForecastCache.keys.prefix(excess)) { weatherForecastCache.removeValue(forKey: k) }
        }
        if logbookCache.count > maxEntries {
            let excess = logbookCache.count - maxEntries
            for k in Array(logbookCache.keys.prefix(excess)) { logbookCache.removeValue(forKey: k) }
        }
        if todoCache.count > maxEntries {
            let excess = todoCache.count - maxEntries
            for k in Array(todoCache.keys.prefix(excess)) { todoCache.removeValue(forKey: k) }
        }
        if calendarCache.count > maxEntries {
            let excess = calendarCache.count - maxEntries
            for k in Array(calendarCache.keys.prefix(excess)) { calendarCache.removeValue(forKey: k) }
        }
        if cacheTimestamps.count > 256 {
            let sortedOldest = cacheTimestamps.sorted { $0.value < $1.value }.prefix(cacheTimestamps.count - 200)
            for (k, _) in sortedOldest { cacheTimestamps.removeValue(forKey: k) }
        }
    }

    // MARK: - Lifecycle & Server Management

    func bootstrap(profiles: [ServerProfile], modelContext: ModelContext) async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        self.modelContext = modelContext

        if defaults.bool(forKey: HATVApp.storeResetNoticeKey) {
            defaults.removeObject(forKey: HATVApp.storeResetNoticeKey)
            alertMessage = "Your saved server list couldn't be read and was reset. Add your Home Assistant server again. A backup of the old data was kept on this Apple TV."
        }

        if let target = profiles.first(where: \.isActive) ?? profiles.first {
            await activateServer(target, in: profiles, modelContext: modelContext)
            return
        }

        #if DEBUG
        if let debugCredentials = DebugLaunchConfig.credentialsFromEnvironment() {
            do {
                try await addAndConnectServer(
                    credentials: debugCredentials,
                    existingProfiles: profiles,
                    modelContext: modelContext
                )
                return
            } catch {
                alertMessage = error.localizedDescription
            }
        }
        #endif

        phase = .onboarding
    }

    func probeServer(urlString: String, token: String) async throws -> HAInstanceConfig {
        guard let url = HAURLNormalizer.normalize(urlString) else {
            throw HAKitSessionError.invalidURL
        }
        return try await session.probeServer(baseURL: url, token: token)
    }

    func addAndConnectServer(
        credentials: PairedCredentials,
        existingProfiles: [ServerProfile],
        modelContext: ModelContext
    ) async throws {
        self.modelContext = modelContext
        let config = try await session.probeServer(baseURL: credentials.baseURL, token: credentials.accessToken)

        for profile in existingProfiles {
            profile.isActive = false
        }

        let name = credentials.serverName == "Home Assistant" && !config.locationName.isEmpty
            ? config.locationName
            : credentials.serverName

        let profile = ServerProfile(
            name: name,
            localURLString: credentials.baseURL.absoluteString,
            remoteURLString: credentials.remoteURL?.absoluteString,
            isActive: true
        )
        modelContext.insert(profile)
        try credentialStore.save(token: credentials.accessToken, for: profile.id)
        try modelContext.save()

        self.instanceConfig = config
        await activateServer(profile, in: existingProfiles + [profile], modelContext: modelContext)
    }

    func updateServerCredentials(
        profile: ServerProfile,
        name: String,
        localURL: URL,
        remoteURL: URL?,
        newToken: String?,
        allProfiles: [ServerProfile],
        modelContext: ModelContext
    ) async throws {
        self.modelContext = modelContext
        let tokenToVerify: String
        if let newToken, !newToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tokenToVerify = newToken.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let existing = try credentialStore.loadToken(for: profile.id), !existing.isEmpty {
            tokenToVerify = existing
        } else {
            throw HAKitSessionError.authenticationRejected
        }

        let config = try await session.probeServer(baseURL: localURL, token: tokenToVerify)
        profile.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? config.locationName : name
        profile.localURLString = localURL.absoluteString
        profile.remoteURLString = remoteURL?.absoluteString
        profile.updatedAt = .now
        try credentialStore.save(token: tokenToVerify, for: profile.id)
        try modelContext.save()

        if activeServer?.id == profile.id {
            self.instanceConfig = config
            await activateServer(profile, in: allProfiles, modelContext: modelContext)
        }
    }

    func reloadMetadataAndClearCaches() async {
        cancelAllTemplateSubscriptions()
        imageCache.removeAllObjects()
        cameraPreviewURLs = [:]
        historyCache = [:]
        stateSegmentsCache = [:]
        weatherForecastCache = [:]
        logbookCache = [:]
        todoCache = [:]
        calendarCache = [:]
        energyPrefs = nil
        energySeriesCache = [:]
        renderedTemplates = [:]
        cacheTimestamps = [:]
        await loadMetadataAndInitialDashboard()
    }

    func activateServer(
        _ profile: ServerProfile,
        in allProfiles: [ServerProfile],
        modelContext: ModelContext
    ) async {
        self.modelContext = modelContext
        stopMobileAppPushChannel()
        for item in allProfiles {
            item.isActive = (item.id == profile.id)
        }
        profile.updatedAt = .now
        try? modelContext.save()

        cancelAllTemplateSubscriptions()
        activeServer = profile
        loadServerScopedPreferences(for: profile.id)
        hasLoadedInitialMetadata = false
        hadDisconnectedAfterLoad = false
        imageCache.removeAllObjects()
        cacheTimestamps = [:]
        entities = [:]
        performRegistryUpdates {
            areas = []
            devices = []
            entityRegistry = [:]
        }
        floors = []
        themesCatalog = .init()
        cameraPreviewURLs = [:]
        historyCache = [:]
        stateSegmentsCache = [:]
        weatherForecastCache = [:]
        logbookCache = [:]
        todoCache = [:]
        calendarCache = [:]
        energyPrefs = nil
        energySeriesCache = [:]
        renderedTemplates = [:]
        lovelaceConfig = nil
        subviewIndexStack = []
        activeOverlay = nil

        do {
            guard let token = try credentialStore.loadToken(for: profile.id), !token.isEmpty else {
                phase = .onboarding
                alertMessage = "Missing saved token for \(profile.name). Please pair again."
                return
            }

            let targetURL = await selectReachableURL(for: profile, token: token)
            guard let targetURL else {
                phase = .onboarding
                alertMessage = "Could not resolve a valid URL for \(profile.name)."
                return
            }

            try session.connect(baseURL: targetURL, token: token)
            phase = .ready
        } catch {
            phase = .onboarding
            alertMessage = error.localizedDescription
        }
    }

    func removeServer(
        _ profile: ServerProfile,
        remainingProfiles: [ServerProfile],
        modelContext: ModelContext
    ) async {
        let removedID = profile.id
        try? credentialStore.deleteToken(for: removedID)
        cleanupServerPreferences(for: removedID)
        let wasActive = activeServer?.id == removedID
        modelContext.delete(profile)
        try? modelContext.save()

        if wasActive {
            cancelAllTemplateSubscriptions()
            session.disconnect()
            activeServer = nil
            lastSyncedTopShelfSnapshot = nil
            HATVTopShelfStore.clear()
            if let next = remainingProfiles.first(where: { $0.id != removedID }) {
                await activateServer(next, in: remainingProfiles, modelContext: modelContext)
            } else {
                phase = .onboarding
            }
        }
    }

    private func cleanupServerPreferences(for serverID: String) {
        let prefixes = [
            "hatv.cameras.hidden.",
            "hatv.cameras.order.",
            "hatv.favorites.entities.",
            "hatv.tvlayout.areaOrder.",
            "hatv.tvlayout.sceneOrder.",
            "hatv.tvlayout.hidden.",
            "hatv.mobileapp.webhook.",
            "hatv.cameras.mosaic.",
            "hatv.dashboard.style.",
            "hatv.dashboard.selected.",
            "hatv.theme.bg.",
            "hatv.theme.color.",
            "hatv.theme.server.",
            "hatv.theme.textscale.",
            "hatv.theme.pinnedWallpaper.",
            "hatv.theme.discoveredWallpapers.",
            "hatv.theme.glassOpacity.",
            "hatv.theme.dimming.",
            "hatv.theme.cardAppearance.",
            "hatv.camera.defaultLive.",
            "hatv.camera.snapInterval.",
            "hatv.camera.highRes1080p.",
            "hatv.camera.preferWebRTC.",
            "hatv.pip.enabled.",
            "hatv.ambient.showCameras.",
            "hatv.ambient.pureBlack.",
            "hatv.ambient.showDate.",
            "hatv.ambient.showWeather.",
            "hatv.ambient.showStatusPills.",
            "hatv.ambient.showPeople.",
            "hatv.ambient.showTimers.",
            "hatv.ambient.showNowPlaying.",
            "hatv.ambient.idleMinutes.",
            "hatv.topshelf.style.",
            "hatv.security.allowUnlocking.",
            "hatv.security.viewOnly.",
            "hatv.security.dashboardConfig.",
        ]
        for prefix in prefixes {
            defaults.removeObject(forKey: prefix + serverID)
        }
    }

    func reconnect() {
        session.reconnect()
    }

    private func loadServerScopedPreferences(for serverID: String) {
        let hidden = defaults.stringArray(forKey: "hatv.cameras.hidden.\(serverID)") ?? []
        hiddenCameraIDs = Set(hidden)
        orderedCameraIDs = defaults.stringArray(forKey: "hatv.cameras.order.\(serverID)") ?? []
        favoriteEntityIDs = defaults.stringArray(forKey: AppStore.favoriteEntitiesKeyPrefix + serverID) ?? []
        tvLayoutAreaOrder = defaults.stringArray(forKey: "hatv.tvlayout.areaOrder.\(serverID)") ?? []
        tvLayoutSceneOrder = defaults.stringArray(forKey: "hatv.tvlayout.sceneOrder.\(serverID)") ?? []
        tvLayoutHiddenIDs = Set(defaults.stringArray(forKey: "hatv.tvlayout.hidden.\(serverID)") ?? [])
        mobileAppWebhookID = defaults.string(forKey: AppStore.mobileAppWebhookKeyPrefix + serverID)
        if let mosaicRaw = defaults.string(forKey: "hatv.cameras.mosaic.\(serverID)") {
            preferredMosaicLayout = CameraMosaicLayout(rawValue: mosaicRaw)
        } else {
            preferredMosaicLayout = .quad2x2
        }
        if let styleRaw = defaults.string(forKey: "hatv.dashboard.style.\(serverID)") {
            dashboardRenderStyle = DashboardRenderStyle(rawValue: styleRaw)
        } else {
            dashboardRenderStyle = .haFaithful
        }
        if let bgRaw = defaults.string(forKey: "hatv.theme.bg.\(serverID)") {
            backgroundPreset = HATVBackgroundPreset(rawValue: bgRaw)
        } else {
            backgroundPreset = .haDefault
        }
        if let colorRaw = defaults.string(forKey: "hatv.theme.color.\(serverID)") {
            colorThemePreset = HATVColorThemePreset(rawValue: colorRaw)
        } else {
            colorThemePreset = .haClassic
        }
        if let serverThemeRaw = defaults.string(forKey: "hatv.theme.server.\(serverID)"), !serverThemeRaw.isEmpty {
            selectedServerThemeName = serverThemeRaw
        } else {
            selectedServerThemeName = Self.followHAServerThemeSentinel
        }
        if let scaleRaw = defaults.string(forKey: "hatv.theme.textscale.\(serverID)") {
            textScalePreset = HATVTextScalePreset(rawValue: scaleRaw)
        } else if let globalScaleRaw = defaults.string(forKey: "hatv.theme.textscale.global") {
            textScalePreset = HATVTextScalePreset(rawValue: globalScaleRaw)
        } else {
            textScalePreset = .standard
        }
        HATypography.setScalePreset(textScalePreset)

        let pinnedRaw = defaults.string(forKey: "hatv.theme.pinnedWallpaper.\(serverID)")?.trimmingCharacters(in: .whitespacesAndNewlines)
        pinnedGlobalWallpaperSource = (pinnedRaw?.isEmpty == false) ? pinnedRaw : nil
        discoveredWallpapers = defaults.stringArray(forKey: "hatv.theme.discoveredWallpapers.\(serverID)") ?? []

        if defaults.object(forKey: "hatv.theme.glassOpacity.\(serverID)") != nil {
            let v = defaults.double(forKey: "hatv.theme.glassOpacity.\(serverID)")
            cardGlassOpacityOverride = v > 0 ? v : nil
        } else {
            cardGlassOpacityOverride = nil
        }
        if defaults.object(forKey: "hatv.theme.dimming.\(serverID)") != nil {
            wallpaperDimming = defaults.double(forKey: "hatv.theme.dimming.\(serverID)")
        } else {
            wallpaperDimming = 0.14
        }
        cardAppearance = defaults.string(forKey: "hatv.theme.cardAppearance.\(serverID)")
            .flatMap(HATVCardAppearance.init(rawValue:)) ?? .dark
        if defaults.object(forKey: "hatv.camera.defaultLive.\(serverID)") != nil {
            cameraDefaultLiveMode = defaults.bool(forKey: "hatv.camera.defaultLive.\(serverID)")
        } else {
            cameraDefaultLiveMode = true
        }
        if defaults.object(forKey: "hatv.camera.snapInterval.\(serverID)") != nil {
            cameraSnapshotInterval = max(2.0, defaults.double(forKey: "hatv.camera.snapInterval.\(serverID)"))
        } else {
            cameraSnapshotInterval = 4.0
        }
        cameraHighRes1080p = defaults.bool(forKey: "hatv.camera.highRes1080p.\(serverID)")
        if defaults.object(forKey: "hatv.camera.preferWebRTC.\(serverID)") != nil {
            cameraPreferWebRTC = defaults.bool(forKey: "hatv.camera.preferWebRTC.\(serverID)")
        } else {
            cameraPreferWebRTC = true
        }
        if defaults.object(forKey: "hatv.pip.enabled.\(serverID)") != nil {
            pipAlertsEnabled = defaults.bool(forKey: "hatv.pip.enabled.\(serverID)")
        } else {
            pipAlertsEnabled = true
        }
        if defaults.object(forKey: "hatv.ambient.showCameras.\(serverID)") != nil {
            ambientShowCameras = defaults.bool(forKey: "hatv.ambient.showCameras.\(serverID)")
        } else {
            ambientShowCameras = true
        }
        ambientPureBlack = defaults.bool(forKey: "hatv.ambient.pureBlack.\(serverID)")
        ambientShowDate = defaults.object(forKey: "hatv.ambient.showDate.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showDate.\(serverID)")
            : true
        ambientShowWeather = defaults.object(forKey: "hatv.ambient.showWeather.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showWeather.\(serverID)")
            : true
        ambientShowStatusPills = defaults.object(forKey: "hatv.ambient.showStatusPills.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showStatusPills.\(serverID)")
            : true
        ambientShowPeople = defaults.object(forKey: "hatv.ambient.showPeople.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showPeople.\(serverID)")
            : true
        ambientShowTimers = defaults.object(forKey: "hatv.ambient.showTimers.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showTimers.\(serverID)")
            : true
        ambientShowNowPlaying = defaults.object(forKey: "hatv.ambient.showNowPlaying.\(serverID)") != nil
            ? defaults.bool(forKey: "hatv.ambient.showNowPlaying.\(serverID)")
            : true
        ambientIdleTimeoutMinutes = defaults.integer(forKey: "hatv.ambient.idleMinutes.\(serverID)")
        if let styleRaw = defaults.string(forKey: "hatv.topshelf.style.\(serverID)"),
           let style = HATVTopShelfDisplayStyle(rawValue: styleRaw) {
            topShelfDisplayStyle = style
        } else {
            topShelfDisplayStyle = .sectioned
        }
        securityAllowUnlocking = defaults.bool(forKey: "hatv.security.allowUnlocking.\(serverID)")
        securityViewOnlyMode = defaults.bool(forKey: "hatv.security.viewOnly.\(serverID)")
        loadSecurityDashboardConfig(for: serverID)
    }

    func setTopShelfDisplayStyle(_ style: HATVTopShelfDisplayStyle) {
        topShelfDisplayStyle = style
        if let serverID = activeServer?.id {
            defaults.set(style.rawValue, forKey: "hatv.topshelf.style.\(serverID)")
        }
        syncTopShelfSnapshot()
    }

    func setAmbientIdleTimeoutMinutes(_ minutes: Int) {
        ambientIdleTimeoutMinutes = max(0, minutes)
        if let serverID = activeServer?.id {
            defaults.set(ambientIdleTimeoutMinutes, forKey: "hatv.ambient.idleMinutes.\(serverID)")
        }
    }

    private func selectReachableURL(for profile: ServerProfile, token: String) async -> URL? {
        let candidates = [profile.localURLString, profile.remoteURLString ?? ""]
            .compactMap(HAURLNormalizer.normalize)

        guard candidates.count > 1 else {
            return candidates.first
        }

        for candidate in candidates {
            if let config = try? await session.probeServer(baseURL: candidate, token: token) {
                self.instanceConfig = config
                return candidate
            }
        }
        return candidates.first
    }

    private func handleConnectionStatusChange(_ newStatus: HAConnectionStatus) {
        connectionStatus = newStatus

        if newStatus.isConnected {
            startMobileAppPushChannelIfRegistered()
            if !hasLoadedInitialMetadata {
                hasLoadedInitialMetadata = true
                Task {
                    await loadMetadataAndInitialDashboard()
                    applyPendingDeepLinkIfNeeded()
                }
            } else if hadDisconnectedAfterLoad {
                hadDisconnectedAfterLoad = false
                cancelAllTemplateSubscriptions()
                cameraPreviewURLs = [:]
                renderedTemplates = [:]
                weatherForecastCache = [:]
                cacheTimestamps = [:]
                Task {
                    if let fetchedThemes = try? await session.fetchThemes() {
                        themesCatalog = fetchedThemes
                    }
                }
            }
        } else {
            if hasLoadedInitialMetadata {
                hadDisconnectedAfterLoad = true
                cancelAllTemplateSubscriptions()
            }
            if newStatus == .rejected {
                alertMessage = "Home Assistant rejected the access token for \(activeServer?.name ?? "this server")."
            }
        }
    }

    private static let explicitDefaultOverviewSentinel = "__default_overview__"

    private func loadMetadataAndInitialDashboard() async {
        async let configTask = try? session.fetchConfig()
        async let dashboardsTask = try? session.fetchDashboards()
        async let defaultPanelTask = session.fetchDefaultPanelURLPath()
        async let themesTask = try? session.fetchThemes()
        async let areasTask = try? session.fetchAreas()
        async let floorsTask = try? session.fetchFloors()
        async let labelsTask = try? session.fetchLabels()
        async let userTask = session.fetchCurrentUserID()
        async let devicesTask = try? session.fetchDevices()
        async let registryTask = try? session.fetchEntityRegistry()
        async let pipelinesTask = try? session.fetchAssistPipelines()

        if let config = await configTask {
            instanceConfig = config
        }
        if let fetchedDashboards = await dashboardsTask, !fetchedDashboards.isEmpty {
            dashboards = fetchedDashboards
        }
        let defaultPanelRaw = await defaultPanelTask
        if let fetchedThemes = await themesTask {
            themesCatalog = fetchedThemes
        }
        let fetchedAreas = await areasTask
        if let fetchedFloors = await floorsTask {
            floors = fetchedFloors.sorted { ($0.level ?? 0) < ($1.level ?? 0) }
        }
        if let fetchedLabels = await labelsTask {
            labels = fetchedLabels.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        if let uid = await userTask {
            currentUserID = uid
        }
        let fetchedDevices = await devicesTask
        let fetchedRegistry = await registryTask
        performRegistryUpdates {
            if let fetchedAreas {
                areas = fetchedAreas.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            }
            if let fetchedDevices {
                devices = fetchedDevices
            }
            if let fetchedRegistry {
                entityRegistry = Dictionary(fetchedRegistry.map { ($0.entityID, $0) }, uniquingKeysWith: { _, latest in latest })
            }
        }
        if let fetchedPipelines = await pipelinesTask {
            assistPipelines = fetchedPipelines
            if selectedPipelineID == nil {
                selectedPipelineID = fetchedPipelines.first(where: \.isPreferred)?.id ?? fetchedPipelines.first?.id
            }
        }

        // Refresh Top Shelf camera thumbnails in the background even when WebRTC is the primary live player
        Task { [weak self] in
            await self?.refreshTopShelfCameraThumbnails()
        }

        // 1. Honor explicit user dashboard choice saved in HATV
        let serverID = activeServer?.id
        let explicitUserChoice: String? = {
            if let serverID, let stored = defaults.string(forKey: "hatv.dashboard.selected.\(serverID)"), !stored.isEmpty {
                return stored
            }
            if let savedPath = activeServer?.selectedDashboardPath, !savedPath.isEmpty {
                return savedPath
            }
            return nil
        }()

        if let explicitUserChoice {
            if explicitUserChoice == Self.explicitDefaultOverviewSentinel {
                await selectDashboard(.defaultOverview, persistSelection: false)
                return
            }
            if let match = dashboards.first(where: { $0.normalizedURLPath == explicitUserChoice }) {
                await selectDashboard(match, persistSelection: false)
                if lovelaceConfig?.views.contains(where: \.hasContent) == true || lovelaceConfig?.isStrategyGenerated == true {
                    return
                }
            }
        }

        // 2. Honor Home Assistant's `default_panel` (`frontend/get_user_data` / `frontend/get_system_data`)
        if let cleanedPanel = defaultPanelRaw?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")),
           !cleanedPanel.isEmpty,
           cleanedPanel.lowercased() != "lovelace",
           cleanedPanel.lowercased() != "home" {
            let match = dashboards.first(where: { $0.urlPath.caseInsensitiveCompare(cleanedPanel) == .orderedSame })
                ?? HADashboardSummary(id: cleanedPanel, urlPath: cleanedPanel, title: cleanedPanel.capitalized)
            await selectDashboard(match, persistSelection: false)
            if lovelaceConfig?.views.contains(where: \.hasContent) == true || lovelaceConfig?.isStrategyGenerated == true {
                return
            }
        }

        // 3. Check `.defaultOverview` ONLY if it has real user-configured Lovelace views
        await selectDashboard(.defaultOverview, persistSelection: false)
        if lovelaceConfig?.views.contains(where: \.hasContent) == true {
            return
        }

        // 4. When `Overview` is empty/unconfigured (`views: []` or `config_not_found`) — e.g. when the user's real
        // dashboard (`Matemale`) was set per-device on iPhone/Android — probe custom dashboards concurrently and pick
        // the highest-scoring configured dashboard!
        let customCandidates = dashboards.filter { $0.normalizedURLPath != nil }
        guard !customCandidates.isEmpty else {
            syncTopShelfSnapshot()
            return
        }

        let locationName = instanceConfig?.locationName
        let sessionRef = session
        var probed: [(dashboard: HADashboardSummary, config: LovelaceDashboardConfig, score: Int)] = []

        await withTaskGroup(of: (HADashboardSummary, LovelaceDashboardConfig?)?.self) { group in
            for candidate in customCandidates {
                group.addTask {
                    guard let raw = try? await sessionRef.fetchLovelaceConfig(urlPath: candidate.normalizedURLPath) else {
                        return nil
                    }
                    return (candidate, LovelaceDashboardConfig(json: raw))
                }
            }
            for await result in group {
                if let (dash, cfg) = result, let cfg {
                    let score = Self.scoreCandidateDashboard(dash, config: cfg, locationName: locationName)
                    probed.append((dash, cfg, score))
                }
            }
        }

        if let best = probed.max(by: { $0.score < $1.score }), best.score > 0 {
            applyLoadedDashboard(best.dashboard, config: best.config, persistSelection: false)
        }
        syncTopShelfSnapshot()
    }

    /// Scores candidate custom Lovelace dashboards when `Overview` has no configured views and no server `default_panel` is set.
    nonisolated static func scoreCandidateDashboard(
        _ dashboard: HADashboardSummary,
        config: LovelaceDashboardConfig,
        locationName: String?
    ) -> Int {
        var score = 0
        let contentViews = config.views.filter(\.hasContent)
        if !contentViews.isEmpty {
            score += 1000
            score += min(contentViews.count, 12) * 35
        } else if config.isStrategyGenerated {
            score += 80
        }

        if let loc = locationName?.trimmingCharacters(in: .whitespacesAndNewlines), !loc.isEmpty {
            let locSlug = slugify(loc)
            if !locSlug.isEmpty,
               slugify(dashboard.title) == locSlug || slugify(dashboard.urlPath).contains(locSlug) {
                score += 500
            }
        }

        if dashboard.showInSidebar {
            score += 100
        }
        if contentViews.contains(where: { !$0.badges.isEmpty || $0.sections.contains(where: { !$0.badges.isEmpty }) }) {
            score += 40
        }
        if config.backgroundImagePath != nil || contentViews.contains(where: { $0.backgroundImagePath != nil }) {
            score += 40
        }

        let lowerPath = dashboard.urlPath.lowercased()
        let lowerTitle = dashboard.title.lowercased()
        let lowerStrat = config.strategyType?.lowercased() ?? ""
        if lowerPath == "map" || lowerTitle == "map" || lowerStrat.contains("map") {
            score -= 600
        }
        return score
    }

    // MARK: - Dashboards, Lovelace & Subviews

    func selectDashboard(_ dashboard: HADashboardSummary, persistSelection: Bool = true) async {
        cancelAllTemplateSubscriptions()
        selectedDashboard = dashboard
        selectedViewIndex = 0
        subviewIndexStack = []
        renderedTemplates = [:]
        isLoadingDashboard = true
        defer { isLoadingDashboard = false }

        if persistSelection, let activeServer {
            activeServer.selectedDashboardPath = dashboard.normalizedURLPath
            activeServer.selectedDashboardTitle = dashboard.title
            try? modelContext?.save()
            let sentinelOrPath = dashboard.normalizedURLPath ?? Self.explicitDefaultOverviewSentinel
            defaults.set(sentinelOrPath, forKey: "hatv.dashboard.selected.\(activeServer.id)")
        }

        do {
            let rawConfig = try await session.fetchLovelaceConfig(urlPath: dashboard.normalizedURLPath)
            let parsed = LovelaceDashboardConfig(json: rawConfig)
            applyLoadedDashboard(dashboard, config: parsed, persistSelection: false)
        } catch {
            // If default overview (`nil`) failed, also try explicit `"lovelace"` url_path before clearing
            if dashboard.normalizedURLPath == nil,
               let fallbackRaw = try? await session.fetchLovelaceConfig(urlPath: "lovelace") {
                let parsed = LovelaceDashboardConfig(json: fallbackRaw)
                applyLoadedDashboard(dashboard, config: parsed, persistSelection: false)
            } else {
                lovelaceConfig = nil
            }
        }

        syncTopShelfSnapshot()
    }

    private func applyLoadedDashboard(
        _ dashboard: HADashboardSummary,
        config: LovelaceDashboardConfig,
        persistSelection: Bool
    ) {
        selectedDashboard = dashboard
        lovelaceConfig = config
        subviewIndexStack = []
        selectedViewIndex = config.primaryViews.first?.index ?? 0
        recordDiscoveredWallpaper(config.backgroundImagePath)
        for view in config.views {
            recordDiscoveredWallpaper(view.backgroundImagePath)
        }
        if persistSelection, let activeServer {
            activeServer.selectedDashboardPath = dashboard.normalizedURLPath
            activeServer.selectedDashboardTitle = dashboard.title
            try? modelContext?.save()
        }
    }

    func selectPrimaryView(index: Int) {
        if selectedViewIndex != index || !subviewIndexStack.isEmpty {
            cancelAllTemplateSubscriptions()
        }
        subviewIndexStack = []
        selectedViewIndex = index
    }

    func navigateBackFromSubview() {
        if !subviewIndexStack.isEmpty {
            cancelAllTemplateSubscriptions()
            subviewIndexStack.removeLast()
        }
    }

    func navigateToLovelacePath(_ path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Support Bubble Card `#hash` pop-up navigation (`#living-room`, `/lovelace/home#kitchen`, etc.)
        if let hashIdx = trimmed.firstIndex(of: "#") {
            let hashFragment = String(trimmed[hashIdx...])
            if let popup = findBubblePopupCard(matchingHash: hashFragment) {
                activeOverlay = .bubblePopup(BubblePopupPresentation(hash: hashFragment, card: popup))
                return
            }
            if trimmed.hasPrefix("#") {
                return
            }
        }

        // Dismiss any active bubble popup when navigating to a view, tab, or dashboard
        if case .bubblePopup = activeOverlay {
            activeOverlay = nil
        }

        let cleanPathOnly = trimmed.split(separator: "#", maxSplits: 1).first.map(String.init) ?? trimmed
        let segments = cleanPathOnly
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/")
            .map { String($0).lowercased() }

        guard let targetSegment = segments.last else { return }

        // Built-in Home Assistant `/energy` panel
        if segments.count == 1 && segments[0] == "energy" {
            selectedTab = .energy
            return
        }

        // Single-segment dashboard navigation (e.g. `/dashboard-lumieres`)
        if segments.count == 1,
           let matchingDashboard = dashboards.first(where: { $0.urlPath.lowercased() == segments[0] }),
           matchingDashboard.id != selectedDashboard.id {
            Task {
                await selectDashboard(matchingDashboard)
            }
            return
        }

        // Check if navigating to a different dashboard (`/<dashboard_url_path>/<view_path>`)
        if segments.count >= 2,
           let matchingDashboard = dashboards.first(where: { $0.urlPath.lowercased() == segments[0] }),
           matchingDashboard.id != selectedDashboard.id {
            Task {
                await selectDashboard(matchingDashboard)
                navigateToViewInCurrentDashboard(targetSegment)
            }
            return
        }

        navigateToViewInCurrentDashboard(targetSegment)
    }

    private func findBubblePopupCard(matchingHash hash: String) -> LovelaceCardConfig? {
        guard let view = currentLovelaceView else { return nil }
        let normalizedTarget = hash.lowercased()
        let roots = view.cards + view.sections.flatMap(\.cards)
        return Self.searchBubblePopup(in: roots, matchingHash: normalizedTarget)
    }

    private static func searchBubblePopup(in cards: [LovelaceCardConfig], matchingHash normalizedTarget: String) -> LovelaceCardConfig? {
        for card in cards {
            if card.bubblePopupHash?.lowercased() == normalizedTarget {
                return card
            }
            if !card.childCards.isEmpty,
               let found = searchBubblePopup(in: card.childCards, matchingHash: normalizedTarget) {
                return found
            }
        }
        return nil
    }

    private func navigateToViewInCurrentDashboard(_ cleaned: String) {
        guard let views = lovelaceConfig?.views else { return }
        if let index = views.firstIndex(where: {
            ($0.path?.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == cleaned)
                || $0.title.lowercased() == cleaned
        }) {
            cancelAllTemplateSubscriptions()
            if views[index].isSubview {
                if subviewIndexStack.last != index {
                    subviewIndexStack.append(index)
                }
            } else {
                subviewIndexStack = []
                selectedViewIndex = index
            }
            return
        }

        // Fallback: if path matches an Area ID or name, jump straight to that Area
        if let area = resolveArea(matching: cleaned) {
            selectedAreaID = area.areaID
            selectedTab = .areas
        }
    }

    // MARK: - Entity Actions & Service Calls

    func performPrimaryAction(for entity: HAEntitySnapshot) async {
        switch entity.domain {
        case .light, .switch, .fan, .inputBoolean, .humidifier, .automation, .remote, .waterHeater:
            await callService(domain: "homeassistant", service: "toggle", entityIDs: [entity.entityID])
        case .scene:
            await callService(domain: "scene", service: "turn_on", entityIDs: [entity.entityID])
        case .script:
            await callService(domain: "script", service: "turn_on", entityIDs: [entity.entityID])
        case .button:
            await callService(domain: "button", service: "press", entityIDs: [entity.entityID])
        case .inputButton:
            await callService(domain: "input_button", service: "press", entityIDs: [entity.entityID])
        case .camera:
            presentCamera(entityID: entity.entityID)
        case .siren:
            await callService(domain: "homeassistant", service: "toggle", entityIDs: [entity.entityID])
        default:
            moreInfoPresentation = MoreInfoPresentation(entityID: entity.entityID)
        }
    }

    func executeHoldAction(_ holdAction: LovelaceAction?, fallbackEntityID: String?) async {
        if let holdAction {
            await executeLovelaceAction(holdAction, fallbackEntityID: fallbackEntityID)
        } else if let fallbackEntityID {
            moreInfoPresentation = MoreInfoPresentation(entityID: fallbackEntityID)
        }
    }

    func executeLovelaceAction(_ action: LovelaceAction?, fallbackEntityID: String?) async {
        guard let action else {
            if let fallbackEntityID, let snapshot = entity(for: fallbackEntityID) {
                await performPrimaryAction(for: snapshot)
            }
            return
        }

        switch action {
        case .confirmed(let inner, let customText):
            let entityLabel = fallbackEntityID.flatMap { entity(for: $0)?.friendlyName }
            let message = customText
                ?? (entityLabel.map { "Are you sure you want to perform this action on \($0)?" }
                    ?? "Are you sure you want to perform this action?")
            requestConfirmation(
                title: "Confirm Action",
                message: message,
                confirmTitle: "Confirm"
            ) { [weak self] in
                await self?.executeLovelaceAction(inner, fallbackEntityID: fallbackEntityID)
            }

        case .toggle(let entityID):
            let target = entityID ?? fallbackEntityID
            if let target {
                await callService(domain: "homeassistant", service: "toggle", entityIDs: [target])
            }

        case .moreInfo(let entityID):
            if let target = entityID ?? fallbackEntityID {
                moreInfoPresentation = MoreInfoPresentation(entityID: target)
            }

        case .navigate(let path):
            navigateToLovelacePath(path)

        case .performAction(let service, let targetIDs, let areaIDs, let deviceIDs, let data):
            let parts = service.split(separator: ".", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return }
            await callService(
                domain: parts[0],
                service: parts[1],
                entityIDs: targetIDs,
                areaIDs: areaIDs,
                deviceIDs: deviceIDs,
                data: data
            )

        case .assist(let pipelineID, _):
            if let pipelineID, !pipelineID.isEmpty {
                setSelectedAssistPipeline(pipelineID)
            }
            activeOverlay = nil
            selectedTab = .assist

        case .openURL(let url):
            if let deepLink = HATVDeepLink(url: url) {
                pendingDeepLink = deepLink
                applyPendingDeepLinkIfNeeded()
            } else {
                navigateToLovelacePath(url.path)
            }

        case .none, .unknown:
            break
        }
    }

    func callService(
        domain: String,
        service: String,
        entityIDs: [String] = [],
        areaIDs: [String] = [],
        deviceIDs: [String] = [],
        data: HAJSONObject = [:],
        bypassPINCheck: Bool = false
    ) async {
        lastInteractionRevision &+= 1
        if let blockedReason = securityBlockReason(domain: domain, service: service, entityIDs: entityIDs) {
            alertMessage = blockedReason
            return
        }
        if !bypassPINCheck,
           requiresAppPINForAction(domain: domain, service: service, entityIDs: entityIDs) {
            let label = entityIDs.first.flatMap { entity(for: $0)?.friendlyName } ?? service.replacingOccurrences(of: "_", with: " ").capitalized
            pendingPINServiceAction = PendingPINServiceAction(
                title: "Confirm \(label)",
                domain: domain,
                service: service,
                entityIDs: entityIDs,
                areaIDs: areaIDs,
                deviceIDs: deviceIDs,
                data: data
            )
            return
        }
        if isDemoMode {
            handleDemoServiceCall(domain: domain, service: service, entityIDs: entityIDs, data: data)
            return
        }
        do {
            try await session.callService(
                domain: domain,
                service: service,
                entityIDs: entityIDs,
                areaIDs: areaIDs,
                deviceIDs: deviceIDs,
                data: data
            )
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func requestConfirmation(
        title: String,
        message: String,
        confirmTitle: String = "Confirm",
        isDestructive: Bool = false,
        onConfirm: @escaping @MainActor () async -> Void
    ) {
        pendingConfirmation = PendingConfirmation(
            title: title,
            message: message,
            confirmTitle: confirmTitle,
            isDestructive: isDestructive,
            onConfirm: onConfirm
        )
    }

    // MARK: - Cameras, Mosaic, History, Logbook, Todo & Weather

    func refreshCameraPreviewURL(for entityID: String) async {
        if let url = try? await session.signedCameraPreviewURL(entityID: entityID) {
            cameraPreviewURLs[entityID] = url
        }
    }

    func fetchCameraSnapshotData(for entityID: String) async -> Data? {
        if cameraPreviewURLs[entityID] == nil {
            await refreshCameraPreviewURL(for: entityID)
        }
        guard let base = cameraPreviewURLs[entityID],
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "_ts", value: "\(Int(Date().timeIntervalSince1970 * 1000))"))
        components.queryItems = items
        guard let url = components.url else { return nil }

        if let data = try? await session.fetchSnapshotData(from: url) {
            cacheTopShelfCameraThumbnailIfNeeded(data, for: entityID)
            return data
        }
        // Refresh signed URL once if signature expired
        await refreshCameraPreviewURL(for: entityID)
        guard let refreshed = cameraPreviewURLs[entityID] else { return nil }
        if let data = try? await session.fetchSnapshotData(from: refreshed) {
            cacheTopShelfCameraThumbnailIfNeeded(data, for: entityID)
            return data
        }
        return nil
    }

    private func cacheTopShelfCameraThumbnailIfNeeded(_ data: Data, for entityID: String) {
        let topShelfIDs = favoriteCameras.isEmpty
            ? Set(visibleCameras.prefix(4).map(\.entityID))
            : Set(favoriteCameras.prefix(4).map(\.entityID))
        guard topShelfIDs.contains(entityID) else { return }
        let cacheKey = "topshelf-thumb:\(entityID)"
        guard !isCacheFresh(cacheKey, ttl: 120) else { return }
        markCacheFresh(cacheKey)
        HATVTopShelfStore.writeCameraThumbnail(data, for: entityID)
        topShelfThumbnailRevision &+= 1
        scheduleTopShelfSync()
    }

    /// Lightweight background refresh for Top Shelf camera thumbnails so Apple TV's Home Screen
    /// stays fresh even when live views use WebRTC instead of JPEG snapshots.
    func refreshTopShelfCameraThumbnails() async {
        let targetCameras = favoriteCameras.isEmpty ? Array(visibleCameras.prefix(4)) : Array(favoriteCameras.prefix(4))
        for cam in targetCameras {
            guard !Task.isCancelled else { return }
            _ = await fetchCameraSnapshotData(for: cam.entityID)
        }
    }

    func fetchCameraHLSStreamURL(for entityID: String) async -> URL? {
        try? await session.cameraHLSStreamURL(entityID: entityID)
    }

    func toggleFavoriteCamera(_ entityID: String) {
        guard let activeServer else { return }
        var favs = Set(activeServer.favoriteCameraIDs)
        if favs.contains(entityID) {
            favs.remove(entityID)
        } else {
            favs.insert(entityID)
        }
        activeServer.favoriteCameraIDs = Array(favs).sorted()
        try? modelContext?.save()
        syncTopShelfSnapshot()
    }

    func toggleHiddenCamera(_ entityID: String) {
        setCameraHidden(entityID, hidden: !hiddenCameraIDs.contains(entityID))
    }

    func setCameraHidden(_ entityID: String, hidden: Bool) {
        if hidden {
            hiddenCameraIDs.insert(entityID)
        } else {
            hiddenCameraIDs.remove(entityID)
        }
        if let serverID = activeServer?.id {
            defaults.set(Array(hiddenCameraIDs).sorted(), forKey: "hatv.cameras.hidden.\(serverID)")
        }
        syncTopShelfSnapshot()
    }

    func moveCamera(entityID: String, offset: Int) {
        var currentOrder = allCameras.map(\.entityID)
        guard let idx = currentOrder.firstIndex(of: entityID) else { return }
        let destination = max(0, min(currentOrder.count - 1, idx + offset))
        guard destination != idx else { return }
        let item = currentOrder.remove(at: idx)
        currentOrder.insert(item, at: destination)
        orderedCameraIDs = currentOrder
        if let serverID = activeServer?.id {
            defaults.set(orderedCameraIDs, forKey: "hatv.cameras.order.\(serverID)")
        }
    }

    func setPreferredMosaicLayout(_ layout: CameraMosaicLayout) {
        preferredMosaicLayout = layout
        if let serverID = activeServer?.id {
            defaults.set(layout.rawValue, forKey: "hatv.cameras.mosaic.\(serverID)")
        }
    }

    func presentCamera(entityID: String, within cameraList: [String]? = nil, autoCycle: Bool = false) {
        let ids = cameraList ?? visibleCameras.map(\.entityID)
        let list = ids.contains(entityID) ? ids : [entityID] + ids
        let index = list.firstIndex(of: entityID) ?? 0
        cameraPresentation = CameraPresentation(cameraIDs: list, initialIndex: index, autoCycle: autoCycle)
    }

    func presentMosaic(cameraList: [String]? = nil, layout: CameraMosaicLayout? = nil) {
        let ids = cameraList ?? visibleCameras.map(\.entityID)
        guard !ids.isEmpty else { return }
        let chosen = layout ?? preferredMosaicLayout
        setPreferredMosaicLayout(chosen)
        mosaicPresentation = MosaicPresentation(cameraIDs: ids, initialLayout: chosen)
    }

    func loadHistoryIfNeeded(for entityID: String, hours: Int = 24, force: Bool = false) async {
        let key = "\(entityID)#\(hours)"
        let ttlKey = "hist:\(key)"
        if !force, (historyCache[key] != nil && isCacheFresh(ttlKey)) || loadingHistoryKeys.contains(key) {
            return
        }
        if isDemoMode {
            if let current = entity(for: entityID)?.numericState {
                historyCache[key] = SampleHomeProvider.makeHistory(current: current, hours: hours)
                markCacheFresh(ttlKey)
            }
            return
        }
        loadingHistoryKeys.insert(key)
        defer { loadingHistoryKeys.remove(key) }

        do {
            var fetched = try await session.fetchEntityHistory(entityID: entityID, hours: hours)
            // If entity has a current numeric reading and history genuinely returned <= 1 sample, synthesize a clean flat line
            if fetched.points.count < 2, let currentVal = entity(for: entityID)?.numericState {
                let now = Date()
                let start = now.addingTimeInterval(-Double(max(1, hours)) * 3600)
                fetched.points = [
                    HAHistoryPoint(timestamp: start, value: currentVal),
                    HAHistoryPoint(timestamp: now, value: currentVal),
                ]
            }
            historyCache[key] = fetched.points
            if !fetched.segments.isEmpty {
                stateSegmentsCache[key] = fetched.segments
            }
            markCacheFresh(ttlKey)
        } catch {
            // Do not poison historyCache on transient WebSocket/REST errors so subsequent views retry cleanly
        }
    }

    /// Loads long-term recorder statistics (`recorder/statistics_during_period`) for `statistics-graph` and `statistic` cards.
    func loadRecorderStatisticsIfNeeded(
        for entityID: String,
        hours: Int = 168,
        period: String? = nil,
        preferChange: Bool = false,
        force: Bool = false
    ) async {
        let key = "stat:\(entityID)#\(hours)#\(period ?? "auto")#\(preferChange ? "chg" : "mean")"
        let ttlKey = "rec:\(key)"
        if !force, (historyCache[key] != nil && isCacheFresh(ttlKey)) || loadingHistoryKeys.contains(key) {
            return
        }
        loadingHistoryKeys.insert(key)
        defer { loadingHistoryKeys.remove(key) }

        if let stats = try? await session.fetchStatistics(
            statisticIDs: [entityID],
            hours: hours,
            periodOverride: period,
            preferChange: preferChange
        ), let series = stats[entityID], !series.isEmpty {
            historyCache[key] = series
            markCacheFresh(ttlKey)
        } else {
            await loadHistoryIfNeeded(for: entityID, hours: hours, force: force)
            if let fallback = historyCache["\(entityID)#\(hours)"] {
                historyCache[key] = fallback
                markCacheFresh(ttlKey)
            }
        }
    }

    func weatherForecast(for entityID: String, preferredType: String = "daily") -> [HAWeatherForecastEntry] {
        let normalizedType = preferredType.lowercased()
        if let exact = weatherForecastCache["\(entityID)#\(normalizedType)"], !exact.isEmpty {
            return exact
        }
        for alt in ["daily", "hourly", "twice_daily"] where alt != normalizedType {
            if let fallback = weatherForecastCache["\(entityID)#\(alt)"], !fallback.isEmpty {
                return fallback
            }
        }
        return Self.extractLegacyAttributeForecast(from: entity(for: entityID))
    }

    func loadWeatherForecastIfNeeded(for entityID: String, type: String = "daily", force: Bool = false) async {
        let normalizedType = type.lowercased()
        let key = "\(entityID)#\(normalizedType)"
        let ttlKey = "wx:\(key)"
        if !force, let existing = weatherForecastCache[key], !existing.isEmpty, isCacheFresh(ttlKey) {
            return
        }
        guard !inFlightForecastKeys.contains(key) else { return }
        inFlightForecastKeys.insert(key)
        defer { inFlightForecastKeys.remove(key) }

        // Determine candidate types respecting Home Assistant weather `supported_features` bitmask:
        // 1 = FORECAST_DAILY, 2 = FORECAST_HOURLY, 4 = FORECAST_TWICE_DAILY
        var candidateTypes: [String] = [normalizedType]
        if let features = entity(for: entityID)?.attributes["supported_features"]?.intValue, features > 0 {
            let supportsDaily = (features & 1) != 0
            let supportsHourly = (features & 2) != 0
            let supportsTwiceDaily = (features & 4) != 0

            let requestedSupported = (normalizedType == "daily" && supportsDaily)
                || (normalizedType == "hourly" && supportsHourly)
                || (normalizedType == "twice_daily" && supportsTwiceDaily)

            if !requestedSupported {
                candidateTypes = []
            }
            if supportsDaily, !candidateTypes.contains("daily") { candidateTypes.append("daily") }
            if supportsHourly, !candidateTypes.contains("hourly") { candidateTypes.append("hourly") }
            if supportsTwiceDaily, !candidateTypes.contains("twice_daily") { candidateTypes.append("twice_daily") }
            if candidateTypes.isEmpty { candidateTypes = [normalizedType, "daily", "hourly"] }
        } else {
            for fallback in ["daily", "hourly", "twice_daily"] where !candidateTypes.contains(fallback) {
                candidateTypes.append(fallback)
            }
        }

        for candidate in candidateTypes {
            if let entries = try? await session.fetchWeatherForecast(entityID: entityID, type: candidate),
               !entries.isEmpty {
                weatherForecastCache["\(entityID)#\(candidate)"] = entries
                markCacheFresh("wx:\(entityID)#\(candidate)")
                if candidate != normalizedType {
                    weatherForecastCache[key] = entries
                    markCacheFresh(ttlKey)
                }
                return
            }
        }

        let legacy = Self.extractLegacyAttributeForecast(from: entity(for: entityID))
        if !legacy.isEmpty {
            weatherForecastCache[key] = legacy
            markCacheFresh(ttlKey)
        }
    }

    private static func extractLegacyAttributeForecast(from snapshot: HAEntitySnapshot?) -> [HAWeatherForecastEntry] {
        guard let rawItems = snapshot?.attributes["forecast"]?.arrayValue?.compactMap(\.objectValue),
              !rawItems.isEmpty else {
            return []
        }
        return rawItems.compactMap { item in
            guard let dtStr = item["datetime"]?.stringValue,
                  let dt = HAKitSessionClient.parseISODate(dtStr) else {
                return nil
            }
            return HAWeatherForecastEntry(
                datetime: dt,
                condition: item["condition"]?.stringValue,
                temperature: item["temperature"]?.doubleValue,
                lowTemperature: item["templow"]?.doubleValue,
                precipitation: item["precipitation"]?.doubleValue,
                precipitationProbability: item["precipitation_probability"]?.intValue,
                windSpeed: item["wind_speed"]?.doubleValue,
                windBearing: item["wind_bearing"]?.doubleValue,
                isDaytime: item["is_daytime"]?.boolValue
            )
        }
    }

    func loadLogbookIfNeeded(for entityIDs: [String], hours: Int = 24, force: Bool = false) async {
        let key = entityIDs.sorted().joined(separator: ",") + "#\(hours)"
        let ttlKey = "log:\(key)"
        if !force, logbookCache[key] != nil, isCacheFresh(ttlKey) { return }
        if let entries = try? await session.fetchLogbook(entityIDs: entityIDs, hours: hours) {
            logbookCache[key] = entries
            markCacheFresh(ttlKey)
        }
    }

    func loadTodoItemsIfNeeded(for entityID: String, force: Bool = false) async {
        let ttlKey = "todo:\(entityID)"
        if !force, todoCache[entityID] != nil, isCacheFresh(ttlKey) { return }
        if let items = try? await session.fetchTodoItems(entityID: entityID) {
            todoCache[entityID] = items
            markCacheFresh(ttlKey)
        }
    }

    func toggleTodoItem(entityID: String, item: HATodoItem) async {
        try? await session.setTodoItemCompleted(entityID: entityID, uid: item.uid, completed: !item.isCompleted)
        await loadTodoItemsIfNeeded(for: entityID, force: true)
    }

    func energySeries(for statisticID: String, hours: Int) -> [HAHistoryPoint] {
        energySeriesCache["\(statisticID)#\(hours)"] ?? []
    }

    /// Normalizes electrical energy statistics (`Wh`, `kWh`, `MWh`, `GJ`) to `kWh` so summing multi-sensor grids or devices never mixes `Wh` and `kWh`.
    func normalizedEnergyKWhSeries(for statisticID: String, hours: Int) -> [HAHistoryPoint] {
        let raw = energySeries(for: statisticID, hours: hours)
        let multiplier = Self.energyToKWhMultiplier(unit: entity(for: statisticID)?.unitOfMeasurement)
        guard multiplier != 1.0 else { return raw }
        return raw.map { HAHistoryPoint(timestamp: $0.timestamp, value: $0.value * multiplier) }
    }

    nonisolated static func energyToKWhMultiplier(unit: String?) -> Double {
        guard let trimmed = unit?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return 1.0
        }
        // Distinguish SI milli ("mWh") vs Mega ("MWh") before case-insensitive fallback
        if trimmed == "mWh" { return 0.000_001 }
        if trimmed == "MWh" { return 1000.0 }
        if trimmed == "GWh" { return 1_000_000.0 }

        switch trimmed.lowercased() {
        case "wh":
            return 0.001
        case "kwh":
            return 1.0
        case "mwh":
            return 1000.0
        case "gwh":
            return 1_000_000.0
        case "gj":
            return 277.7777778
        case "mj":
            return 0.2777778
        default:
            return 1.0
        }
    }

    nonisolated static func powerToWattsMultiplier(unit: String?) -> Double {
        guard let trimmed = unit?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return 1.0
        }
        // Distinguish SI milli ("mW") vs Mega ("MW") before case-insensitive fallback
        if trimmed == "mW" { return 0.001 }
        if trimmed == "MW" { return 1_000_000.0 }
        if trimmed == "GW" { return 1_000_000_000.0 }

        switch trimmed.lowercased() {
        case "w":
            return 1.0
        case "kw":
            return 1000.0
        case "mw":
            return 1_000_000.0
        case "gw":
            return 1_000_000_000.0
        default:
            return 1.0
        }
    }

    func loadEnergyIfNeeded(hours: Int = 24, force: Bool = false) async {
        isLoadingEnergy = true
        defer { isLoadingEnergy = false }

        if force || energyPrefs == nil {
            energyPrefs = try? await session.fetchEnergyPreferences()
        }

        var ids = energyPrefs?.allStatisticIDs ?? []
        if ids.isEmpty {
            // Auto-discover energy sensors when Energy Dashboard prefs are empty
            ids = entities.values
                .filter { $0.domain == .sensor && $0.deviceClass == "energy" && !$0.isUnavailable }
                .map(\.entityID)
                .sorted()
        }
        guard !ids.isEmpty else { return }

        let ttlKey = "energy:\(hours)"
        let allCached = !force && isCacheFresh(ttlKey) && ids.allSatisfy { energySeriesCache["\($0)#\(hours)"] != nil }
        if allCached { return }

        let startOverride: Date? = hours == 24 ? Calendar.current.startOfDay(for: Date()) : nil
        let bucketPeriod: String = hours <= 48 ? "hour" : (hours > 720 ? "month" : "day")
        if let stats = try? await session.fetchStatistics(
            statisticIDs: ids,
            hours: hours,
            startDateOverride: startOverride,
            periodOverride: bucketPeriod,
            preferChange: true
        ) {
            for id in ids {
                energySeriesCache["\(id)#\(hours)"] = stats[id] ?? []
                if hours == 24 {
                    energySeriesCache[id] = stats[id] ?? []
                }
            }
            markCacheFresh(ttlKey)
        }
    }

    func loadCalendarEventsIfNeeded(for entityID: String, force: Bool = false) async {
        let ttlKey = "cal:\(entityID)"
        if !force, calendarCache[entityID] != nil, isCacheFresh(ttlKey) { return }
        if let events = try? await session.fetchCalendarEvents(entityID: entityID) {
            calendarCache[entityID] = events
            markCacheFresh(ttlKey)
        }
    }

    // MARK: - Assist

    func setSelectedAssistPipeline(_ id: String?) {
        guard selectedPipelineID != id else { return }
        selectedPipelineID = id
        assistConversationID = nil
    }

    func setAssistTTSEnabled(_ enabled: Bool) {
        assistTTSEnabled = enabled
        defaults.set(enabled, forKey: "hatv.assist.tts.enabled")
        if !enabled {
            stopAssistTTSPlayback()
        }
    }

    func sendAssistPrompt(_ rawText: String) async {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isRunningAssist else { return }

        lastInteractionRevision &+= 1
        assistMessages.append(HAAssistMessage(role: .user, text: text))
        isRunningAssist = true
        defer { isRunningAssist = false }

        if isDemoMode {
            let reply = handleDemoAssistPrompt(text)
            assistMessages.append(HAAssistMessage(role: .assistant, text: reply))
            return
        }

        do {
            let result = try await session.runAssistText(
                text,
                pipelineID: selectedPipelineID,
                conversationID: assistConversationID,
                enableTTS: assistTTSEnabled
            )
            assistConversationID = result.conversationID
            assistMessages.append(HAAssistMessage(role: .assistant, text: result.speech))
            if assistTTSEnabled, let ttsURL = result.ttsAudioURL {
                playAssistTTS(from: ttsURL)
            }
        } catch {
            assistMessages.append(HAAssistMessage(role: .error, text: error.localizedDescription))
        }
    }

    private func playAssistTTS(from url: URL) {
        stopAssistTTSPlayback()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        ttsPlayer = player
        ttsEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stopAssistTTSPlayback()
            }
        }
        player.play()
    }

    private func stopAssistTTSPlayback() {
        if let observer = ttsEndObserver {
            NotificationCenter.default.removeObserver(observer)
            ttsEndObserver = nil
        }
        if ttsPlayer != nil {
            ttsPlayer?.pause()
            ttsPlayer = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func clearAssistConversation() {
        stopAssistTTSPlayback()
        assistMessages = []
        assistConversationID = nil
    }
}

/// Observable holder for one entity's snapshot, so SwiftUI tracks dependencies per entity.
@MainActor
@Observable
final class EntityObservationBox {
    var snapshot: HAEntitySnapshot?

    init(snapshot: HAEntitySnapshot?) {
        self.snapshot = snapshot
    }
}
