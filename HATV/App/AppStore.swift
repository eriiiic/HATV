import Foundation
import HATVLovelace
import HATVModels
import HATVNetworking
import Observation
import SwiftData
#if canImport(TVServices)
import TVServices
#endif

private let simpleStatesRegex = try? NSRegularExpression(
    pattern: #"\{\{\s*states\(\s*['"]([^'"]+)['"]\s*\)\s*\}\}"#
)

/// Central @MainActor coordinator for the active Home Assistant session, live HAKit state cache,
/// registries, Lovelace dashboards, templates, cameras, mosaic layouts, Assist, and Top Shelf snapshots.
@MainActor
@Observable
final class AppStore {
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

    var phase: Phase = .launching
    var selectedTab: AppTab = .dashboards
    var selectedAreaID: String?
    var connectionStatus: HAConnectionStatus = .disconnected
    var activeServer: ServerProfile?
    var instanceConfig: HAInstanceConfig?

    // Live Home Assistant state & registries
    var entities: [String: HAEntitySnapshot] = [:]
    var areas: [HAArea] = []
    var floors: [HAFloor] = []
    var devices: [HADevice] = []
    var entityRegistry: [String: HAEntityRegistryEntry] = [:]

    // Dashboards, Lovelace, Themes & Subviews
    var dashboards: [HADashboardSummary] = [.defaultOverview]
    var selectedDashboard: HADashboardSummary = .defaultOverview
    var dashboardRenderStyle: DashboardRenderStyle = .haFaithful
    var backgroundPreset: HATVBackgroundPreset = .haDefault
    var colorThemePreset: HATVColorThemePreset = .haClassic
    var lovelaceConfig: LovelaceDashboardConfig?
    var selectedViewIndex: Int = 0
    var subviewIndexStack: [Int] = []
    var isLoadingDashboard = false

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
    var energySeriesCache: [String: [HAHistoryPoint]] = [:]
    var energyPeriodHours: Int = 24
    var isLoadingEnergy = false
    var renderedTemplates: [String: String] = [:]

    // Camera preferences (persisted per server in UserDefaults)
    var hiddenCameraIDs: Set<String> = []
    var orderedCameraIDs: [String] = []
    var preferredMosaicLayout: CameraMosaicLayout = .quad2x2

    // Assist
    var assistPipelines: [HAAssistPipeline] = []
    var selectedPipelineID: String?
    var assistMessages: [HAAssistMessage] = []
    var assistConversationID: String?
    var isRunningAssist = false

    // Presentations & alerts
    var moreInfoPresentation: MoreInfoPresentation?
    var cameraPresentation: CameraPresentation?
    var mosaicPresentation: MosaicPresentation?
    var alertMessage: String?

    private let session: HAKitSessionClient
    private let credentialStore: CredentialStore
    private let defaults = UserDefaults.standard
    private var hasBootstrapped = false
    private var hasLoadedInitialMetadata = false
    private var inFlightTemplates: Set<String> = []
    private var modelContext: ModelContext?
    private var pendingDeepLink: HATVDeepLink?

    init(
        session: HAKitSessionClient? = nil,
        credentialStore: CredentialStore = KeychainCredentialStore()
    ) {
        self.session = session ?? HAKitSessionClient()
        self.credentialStore = credentialStore

        self.session.onStatusChange = { [weak self] status in
            self?.handleConnectionStatusChange(status)
        }
        self.session.onEntitiesUpdated = { [weak self] updated in
            self?.entities = updated
            self?.syncTopShelfSnapshot()
        }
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

    var activeLovelaceBackgroundURL: URL? {
        guard selectedTab == .dashboards,
              dashboardRenderStyle != .tvCurated,
              let bgPath = currentLovelaceView?.backgroundImagePath ?? lovelaceConfig?.backgroundImagePath else {
            return nil
        }
        return resolvedMediaURL(for: bgPath)
    }

    func entity(for id: String) -> HAEntitySnapshot? {
        entities[id]
    }

    func areaID(for entityID: String) -> String? {
        if let entry = entityRegistry[entityID] {
            if let direct = entry.areaID, !direct.isEmpty {
                return direct
            }
            if let deviceID = entry.deviceID,
               let deviceArea = devices.first(where: { $0.id == deviceID })?.areaID,
               !deviceArea.isEmpty {
                return deviceArea
            }
        }
        return nil
    }

    func areaName(for entityID: String) -> String? {
        guard let id = areaID(for: entityID) else { return nil }
        return areas.first(where: { $0.areaID == id })?.name
    }

    func deviceName(for entityID: String) -> String? {
        guard let deviceID = entityRegistry[entityID]?.deviceID,
              let device = devices.first(where: { $0.id == deviceID }) else {
            return nil
        }
        return device.nameByUser ?? device.name
    }

    /// Resolves an `HAArea` by ID, slug, or diacritic-insensitive display name (used by `area` and `custom:room-summary-card`).
    func resolveArea(matching identifier: String?) -> HAArea? {
        guard let raw = identifier?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let exact = areas.first(where: { $0.areaID.caseInsensitiveCompare(raw) == .orderedSame }) {
            return exact
        }
        let slug = Self.slugify(raw)
        return areas.first { area in
            Self.slugify(area.areaID) == slug || Self.slugify(area.name) == slug
        }
    }

    private static func slugify(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    func entities(in area: HAArea) -> [HAEntitySnapshot] {
        entities.values
            .filter { snapshot in
                if let entry = entityRegistry[snapshot.entityID], !entry.isVisible {
                    return false
                }
                return areaID(for: snapshot.entityID) == area.areaID
            }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    func resolvedMediaURL(for path: String) -> URL? {
        guard let baseURL = session.baseURL else { return nil }
        return HAURLNormalizer.resolve(path: path, relativeTo: baseURL)
    }

    // MARK: - Live Jinja2 Template Resolution

    func resolveTemplateText(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard raw.contains("{{") || raw.contains("{%") else {
            return raw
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
                    let replacement = entities[entityID]?.formattedState ?? "…"
                    if let swiftRange = Range(match.range, in: result) {
                        result.replaceSubrange(swiftRange, with: replacement)
                    }
                }
                if !result.contains("{{") {
                    return result
                }
            }
        }

        requestServerTemplateEvaluation(raw)
        return nil
    }

    func requestServerTemplateEvaluation(_ template: String) {
        guard (template.contains("{{") || template.contains("{%")),
              renderedTemplates[template] == nil,
              !inFlightTemplates.contains(template),
              connectionStatus.isConnected else {
            return
        }

        inFlightTemplates.insert(template)
        Task {
            defer { inFlightTemplates.remove(template) }
            if let rendered = try? await session.renderTemplate(template) {
                renderedTemplates[template] = rendered.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    // MARK: - Lifecycle & Server Management

    func bootstrap(profiles: [ServerProfile], modelContext: ModelContext) async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        self.modelContext = modelContext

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

    func activateServer(
        _ profile: ServerProfile,
        in allProfiles: [ServerProfile],
        modelContext: ModelContext
    ) async {
        self.modelContext = modelContext
        for item in allProfiles {
            item.isActive = (item.id == profile.id)
        }
        profile.updatedAt = .now
        try? modelContext.save()

        activeServer = profile
        loadServerScopedPreferences(for: profile.id)
        hasLoadedInitialMetadata = false
        entities = [:]
        areas = []
        floors = []
        devices = []
        entityRegistry = [:]
        cameraPreviewURLs = [:]
        historyCache = [:]
        stateSegmentsCache = [:]
        weatherForecastCache = [:]
        logbookCache = [:]
        todoCache = [:]
        energyPrefs = nil
        energySeriesCache = [:]
        renderedTemplates = [:]
        lovelaceConfig = nil
        subviewIndexStack = []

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
        try? credentialStore.deleteToken(for: profile.id)
        let wasActive = activeServer?.id == profile.id
        modelContext.delete(profile)
        try? modelContext.save()

        if wasActive {
            session.disconnect()
            activeServer = nil
            HATVTopShelfStore.clear()
            if let next = remainingProfiles.first(where: { $0.id != profile.id }) {
                await activateServer(next, in: remainingProfiles, modelContext: modelContext)
            } else {
                phase = .onboarding
            }
        }
    }

    func reconnect() {
        session.reconnect()
    }

    private func loadServerScopedPreferences(for serverID: String) {
        let hidden = defaults.stringArray(forKey: "hatv.cameras.hidden.\(serverID)") ?? []
        hiddenCameraIDs = Set(hidden)
        orderedCameraIDs = defaults.stringArray(forKey: "hatv.cameras.order.\(serverID)") ?? []
        if let mosaicRaw = defaults.string(forKey: "hatv.cameras.mosaic.\(serverID)") {
            preferredMosaicLayout = CameraMosaicLayout(rawValue: mosaicRaw)
        }
        if let styleRaw = defaults.string(forKey: "hatv.dashboard.style.\(serverID)") {
            dashboardRenderStyle = DashboardRenderStyle(rawValue: styleRaw)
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
        if let serverID = activeServer?.id {
            defaults.set(preset.rawValue, forKey: "hatv.theme.color.\(serverID)")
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

        if newStatus.isConnected, !hasLoadedInitialMetadata {
            hasLoadedInitialMetadata = true
            Task {
                await loadMetadataAndInitialDashboard()
                applyPendingDeepLinkIfNeeded()
            }
        } else if newStatus == .rejected {
            alertMessage = "Home Assistant rejected the access token for \(activeServer?.name ?? "this server")."
        }
    }

    private func loadMetadataAndInitialDashboard() async {
        async let configTask = try? session.fetchConfig()
        async let dashboardsTask = try? session.fetchDashboards()
        async let areasTask = try? session.fetchAreas()
        async let floorsTask = try? session.fetchFloors()
        async let devicesTask = try? session.fetchDevices()
        async let registryTask = try? session.fetchEntityRegistry()
        async let pipelinesTask = try? session.fetchAssistPipelines()

        if let config = await configTask {
            instanceConfig = config
        }
        if let fetchedDashboards = await dashboardsTask, !fetchedDashboards.isEmpty {
            dashboards = fetchedDashboards
        }
        if let fetchedAreas = await areasTask {
            areas = fetchedAreas.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        if let fetchedFloors = await floorsTask {
            floors = fetchedFloors.sorted { ($0.level ?? 0) < ($1.level ?? 0) }
        }
        if let fetchedDevices = await devicesTask {
            devices = fetchedDevices
        }
        if let fetchedRegistry = await registryTask {
            entityRegistry = Dictionary(uniqueKeysWithValues: fetchedRegistry.map { ($0.entityID, $0) })
        }
        if let fetchedPipelines = await pipelinesTask {
            assistPipelines = fetchedPipelines
            if selectedPipelineID == nil {
                selectedPipelineID = fetchedPipelines.first(where: \.isPreferred)?.id ?? fetchedPipelines.first?.id
            }
        }

        let preferredPath = activeServer?.selectedDashboardPath
        let initialDashboard = dashboards.first(where: { $0.normalizedURLPath == preferredPath })
            ?? dashboards.first
            ?? .defaultOverview
        await selectDashboard(initialDashboard)
        syncTopShelfSnapshot()
    }

    // MARK: - Dashboards, Lovelace & Subviews

    func selectDashboard(_ dashboard: HADashboardSummary) async {
        selectedDashboard = dashboard
        selectedViewIndex = 0
        subviewIndexStack = []
        renderedTemplates = [:]
        isLoadingDashboard = true
        defer { isLoadingDashboard = false }

        if let activeServer {
            activeServer.selectedDashboardPath = dashboard.normalizedURLPath
            activeServer.selectedDashboardTitle = dashboard.title
            try? modelContext?.save()
        }

        do {
            let rawConfig = try await session.fetchLovelaceConfig(urlPath: dashboard.normalizedURLPath)
            let parsed = LovelaceDashboardConfig(json: rawConfig)
            lovelaceConfig = parsed
            if let firstPrimary = parsed.primaryViews.first {
                selectedViewIndex = firstPrimary.index
            }
        } catch {
            lovelaceConfig = nil
        }

        syncTopShelfSnapshot()
    }

    func selectPrimaryView(index: Int) {
        subviewIndexStack = []
        selectedViewIndex = index
    }

    func navigateBackFromSubview() {
        if !subviewIndexStack.isEmpty {
            subviewIndexStack.removeLast()
        }
    }

    func navigateToLovelacePath(_ path: String) {
        let segments = path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/")
            .map { String($0).lowercased() }

        guard let targetSegment = segments.last else { return }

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

    private func navigateToViewInCurrentDashboard(_ cleaned: String) {
        guard let views = lovelaceConfig?.views else { return }
        if let index = views.firstIndex(where: {
            ($0.path?.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == cleaned)
                || $0.title.lowercased() == cleaned
        }) {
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
        default:
            moreInfoPresentation = MoreInfoPresentation(entityID: entity.entityID)
        }
    }

    func executeLovelaceAction(_ action: LovelaceAction?, fallbackEntityID: String?) async {
        guard let action else {
            if let fallbackEntityID, let snapshot = entities[fallbackEntityID] {
                await performPrimaryAction(for: snapshot)
            }
            return
        }

        switch action {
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
        case .performAction(let service, let targetIDs, let data):
            let parts = service.split(separator: ".", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return }
            await callService(domain: parts[0], service: parts[1], entityIDs: targetIDs, data: data)
        case .openURL, .none, .unknown:
            break
        }
    }

    func callService(
        domain: String,
        service: String,
        entityIDs: [String] = [],
        data: HAJSONObject = [:]
    ) async {
        do {
            try await session.callService(domain: domain, service: service, entityIDs: entityIDs, data: data)
        } catch {
            alertMessage = error.localizedDescription
        }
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
            return data
        }
        // Refresh signed URL once if signature expired
        await refreshCameraPreviewURL(for: entityID)
        guard let refreshed = cameraPreviewURLs[entityID] else { return nil }
        return try? await session.fetchSnapshotData(from: refreshed)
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
        if hiddenCameraIDs.contains(entityID) {
            hiddenCameraIDs.remove(entityID)
        } else {
            hiddenCameraIDs.insert(entityID)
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
        if !force, historyCache[key] != nil || loadingHistoryKeys.contains(key) {
            return
        }
        loadingHistoryKeys.insert(key)
        defer { loadingHistoryKeys.remove(key) }

        do {
            var fetched = try await session.fetchEntityHistory(entityID: entityID, hours: hours)
            // If entity has a current numeric reading and history returned <= 1 sample, synthesize a clean flat line
            if fetched.points.count < 2, let currentVal = entities[entityID]?.numericState {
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
        } catch {
            if let currentVal = entities[entityID]?.numericState {
                let now = Date()
                let start = now.addingTimeInterval(-Double(max(1, hours)) * 3600)
                historyCache[key] = [
                    HAHistoryPoint(timestamp: start, value: currentVal),
                    HAHistoryPoint(timestamp: now, value: currentVal),
                ]
            }
        }
    }

    func loadWeatherForecastIfNeeded(for entityID: String, type: String = "daily") async {
        let key = "\(entityID)#\(type)"
        if weatherForecastCache[key] != nil { return }
        if let entries = try? await session.fetchWeatherForecast(entityID: entityID, type: type) {
            weatherForecastCache[key] = entries
            if type == "daily" {
                weatherForecastCache[entityID] = entries
            }
        }
    }

    func loadLogbookIfNeeded(for entityIDs: [String], hours: Int = 24) async {
        let key = entityIDs.sorted().joined(separator: ",") + "#\(hours)"
        if logbookCache[key] != nil { return }
        if let entries = try? await session.fetchLogbook(entityIDs: entityIDs, hours: hours) {
            logbookCache[key] = entries
        }
    }

    func loadTodoItemsIfNeeded(for entityID: String, force: Bool = false) async {
        if !force, todoCache[entityID] != nil { return }
        if let items = try? await session.fetchTodoItems(entityID: entityID) {
            todoCache[entityID] = items
        }
    }

    func toggleTodoItem(entityID: String, item: HATodoItem) async {
        try? await session.setTodoItemCompleted(entityID: entityID, uid: item.uid, completed: !item.isCompleted)
        await loadTodoItemsIfNeeded(for: entityID, force: true)
    }

    func energySeries(for statisticID: String, hours: Int) -> [HAHistoryPoint] {
        energySeriesCache["\(statisticID)#\(hours)"] ?? energySeriesCache[statisticID] ?? []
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

        let allCached = !force && ids.allSatisfy { energySeriesCache["\($0)#\(hours)"] != nil }
        if allCached { return }

        let bucketPeriod = hours <= 48 ? "hour" : "day"
        if let stats = try? await session.fetchStatistics(
            statisticIDs: ids,
            hours: hours,
            periodOverride: bucketPeriod,
            preferChange: true
        ) {
            for (k, v) in stats {
                energySeriesCache["\(k)#\(hours)"] = v
                if hours == 24 {
                    energySeriesCache[k] = v
                }
            }
        }
    }

    func loadCalendarEventsIfNeeded(for entityID: String) async {
        if calendarCache[entityID] != nil { return }
        if let events = try? await session.fetchCalendarEvents(entityID: entityID) {
            calendarCache[entityID] = events
        }
    }

    // MARK: - Assist

    func sendAssistPrompt(_ rawText: String) async {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isRunningAssist else { return }

        assistMessages.append(HAAssistMessage(role: .user, text: text))
        isRunningAssist = true
        defer { isRunningAssist = false }

        do {
            let result = try await session.runAssistText(
                text,
                pipelineID: selectedPipelineID,
                conversationID: assistConversationID
            )
            assistConversationID = result.conversationID
            assistMessages.append(HAAssistMessage(role: .assistant, text: result.speech))
        } catch {
            assistMessages.append(HAAssistMessage(role: .error, text: error.localizedDescription))
        }
    }

    func clearAssistConversation() {
        assistMessages = []
        assistConversationID = nil
    }

    // MARK: - Deep Links & Top Shelf

    func handleIncomingURL(
        _ url: URL,
        existingProfiles: [ServerProfile] = [],
        modelContext: ModelContext? = nil
    ) {
        #if DEBUG
        if let credentials = DebugLaunchConfig.credentialsFromDebugPairURL(url),
           let context = modelContext ?? self.modelContext {
            Task {
                do {
                    try await addAndConnectServer(
                        credentials: credentials,
                        existingProfiles: existingProfiles,
                        modelContext: context
                    )
                } catch {
                    alertMessage = error.localizedDescription
                }
            }
            return
        }
        #endif

        guard let link = HATVDeepLink(url: url) else { return }
        pendingDeepLink = link
        applyPendingDeepLinkIfNeeded()
    }

    private func applyPendingDeepLinkIfNeeded() {
        guard phase == .ready, let link = pendingDeepLink else { return }
        pendingDeepLink = nil

        switch link {
        case .dashboards:
            selectedTab = .dashboards
        case .energy:
            selectedTab = .energy
        case .areas:
            selectedTab = .areas
        case .area(let areaID):
            selectedTab = .areas
            selectedAreaID = areaID
        case .cameras:
            selectedTab = .cameras
        case .camera(let entityID):
            selectedTab = .cameras
            presentCamera(entityID: entityID)
        case .assist:
            selectedTab = .assist
        }
    }

    private func syncTopShelfSnapshot() {
        guard let server = activeServer else { return }
        let preferredCameras = favoriteCameras.isEmpty ? Array(visibleCameras.prefix(4)) : Array(favoriteCameras.prefix(4))
        let snapshot = HATVTopShelfSnapshot(
            locationName: instanceConfig?.locationName ?? server.name,
            dashboardTitle: selectedDashboard.title,
            lightsOnCount: lightsOnCount,
            activeClimateCount: activeClimateCount,
            activeMediaCount: activeMediaCount,
            totalCamerasCount: visibleCameras.count,
            favoriteCameras: preferredCameras.map { cam in
                HATVTopShelfCameraItem(
                    entityID: cam.entityID,
                    title: cam.friendlyName,
                    areaName: areaName(for: cam.entityID)
                )
            }
        )
        HATVTopShelfStore.write(snapshot)
        #if canImport(TVServices)
        TVTopShelfContentProvider.topShelfContentDidChange()
        #endif
    }
}
