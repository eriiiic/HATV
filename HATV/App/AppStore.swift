import Foundation
import HATVLovelace
import HATVModels
import HATVNetworking
import Observation
import SwiftData
#if canImport(TVServices)
import TVServices
#endif

/// Central @MainActor coordinator for the active Home Assistant session, live HAKit state cache,
/// registries, Lovelace dashboards, cameras, Assist pipeline, and Top Shelf snapshots.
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

    // Dashboards & Lovelace
    var dashboards: [HADashboardSummary] = [.defaultOverview]
    var selectedDashboard: HADashboardSummary = .defaultOverview
    var lovelaceConfig: LovelaceDashboardConfig?
    var selectedViewIndex: Int = 0
    var isLoadingDashboard = false

    // On-demand feature caches
    var cameraPreviewURLs: [String: URL] = [:]
    var historyCache: [String: [HAHistoryPoint]] = [:]
    var weatherForecastCache: [String: [HAWeatherForecastEntry]] = [:]

    // Assist
    var assistPipelines: [HAAssistPipeline] = []
    var selectedPipelineID: String?
    var assistMessages: [HAAssistMessage] = []
    var assistConversationID: String?
    var isRunningAssist = false

    // Presentations & alerts
    var moreInfoPresentation: MoreInfoPresentation?
    var cameraPresentation: CameraPresentation?
    var alertMessage: String?

    private let session: HAKitSessionClient
    private let credentialStore: CredentialStore
    private var hasBootstrapped = false
    private var hasLoadedInitialMetadata = false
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
        entities.values
            .filter { $0.domain == .camera }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    var favoriteCameraIDs: Set<String> {
        Set(activeServer?.favoriteCameraIDs ?? [])
    }

    var favoriteCameras: [HAEntitySnapshot] {
        let favs = favoriteCameraIDs
        return allCameras.filter { favs.contains($0.entityID) }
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

    var currentLovelaceView: LovelaceViewConfig? {
        guard let views = lovelaceConfig?.views, !views.isEmpty else { return nil }
        if views.indices.contains(selectedViewIndex) {
            return views[selectedViewIndex]
        }
        return views.first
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
        hasLoadedInitialMetadata = false
        entities = [:]
        areas = []
        floors = []
        devices = []
        entityRegistry = [:]
        cameraPreviewURLs = [:]
        historyCache = [:]
        weatherForecastCache = [:]
        lovelaceConfig = nil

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

    // MARK: - Dashboards & Lovelace

    func selectDashboard(_ dashboard: HADashboardSummary) async {
        selectedDashboard = dashboard
        selectedViewIndex = 0
        isLoadingDashboard = true
        defer { isLoadingDashboard = false }

        if let activeServer {
            activeServer.selectedDashboardPath = dashboard.normalizedURLPath
            activeServer.selectedDashboardTitle = dashboard.title
            try? modelContext?.save()
        }

        do {
            let rawConfig = try await session.fetchLovelaceConfig(urlPath: dashboard.normalizedURLPath)
            lovelaceConfig = LovelaceDashboardConfig(json: rawConfig)
        } catch {
            lovelaceConfig = nil
        }

        syncTopShelfSnapshot()
    }

    func navigateToLovelacePath(_ path: String) {
        let cleaned = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        guard let views = lovelaceConfig?.views else { return }
        if let index = views.firstIndex(where: {
            ($0.path?.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == cleaned)
                || $0.title.lowercased() == cleaned
        }) {
            selectedViewIndex = index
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

    // MARK: - Cameras, History & Weather

    func refreshCameraPreviewURL(for entityID: String) async {
        if let url = try? await session.signedCameraPreviewURL(entityID: entityID) {
            cameraPreviewURLs[entityID] = url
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

    func presentCamera(entityID: String, within cameraList: [String]? = nil, autoCycle: Bool = false) {
        let ids = cameraList ?? allCameras.map(\.entityID)
        let list = ids.contains(entityID) ? ids : [entityID] + ids
        let index = list.firstIndex(of: entityID) ?? 0
        cameraPresentation = CameraPresentation(cameraIDs: list, initialIndex: index, autoCycle: autoCycle)
    }

    func loadHistoryIfNeeded(for entityID: String, hours: Int = 24) async {
        let key = "\(entityID)#\(hours)"
        if historyCache[key] != nil { return }
        if let points = try? await session.fetchHistory(entityID: entityID, hours: hours) {
            historyCache[key] = points
        }
    }

    func loadWeatherForecastIfNeeded(for entityID: String) async {
        if weatherForecastCache[entityID] != nil { return }
        if let entries = try? await session.fetchWeatherForecast(entityID: entityID, type: "daily") {
            weatherForecastCache[entityID] = entries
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
        let preferredCameras = favoriteCameras.isEmpty ? Array(allCameras.prefix(4)) : Array(favoriteCameras.prefix(4))
        let snapshot = HATVTopShelfSnapshot(
            locationName: instanceConfig?.locationName ?? server.name,
            dashboardTitle: selectedDashboard.title,
            lightsOnCount: lightsOnCount,
            activeClimateCount: activeClimateCount,
            activeMediaCount: activeMediaCount,
            totalCamerasCount: allCameras.count,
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
