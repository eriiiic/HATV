import Foundation
@preconcurrency import HAKit
import HATVModels
import os

public enum HAKitSessionError: LocalizedError, Sendable {
    case notConnected
    case invalidURL
    case authenticationRejected
    case invalidResponse
    case serverError(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Not connected to Home Assistant."
        case .invalidURL:
            return "The Home Assistant server URL is invalid."
        case .authenticationRejected:
            return "Home Assistant rejected the access token."
        case .invalidResponse:
            return "Home Assistant returned an unexpected response."
        case .serverError(let message):
            return message
        }
    }
}

public enum HAConnectionStatus: Equatable, Sendable {
    case disconnected
    case connecting
    case authenticating
    case connected(version: String)
    case reconnecting(retryCount: Int)
    case rejected

    public var label: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting…"
        case .authenticating: return "Authenticating…"
        case .connected(let version): return "Connected · HA \(version)"
        case .reconnecting(let retry): return "Reconnecting (\(retry))…"
        case .rejected: return "Authentication Failed"
        }
    }

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// Official `home-assistant/HAKit` wrapper providing async/await requests, automatic WebSocket
/// reconnection, live `HACache` entity state subscriptions, and Assist pipeline execution for tvOS.
@MainActor
public final class HAKitSessionClient: NSObject, HAConnectionDelegate {
    public private(set) var baseURL: URL?
    public private(set) var status: HAConnectionStatus = .disconnected
    public var onStatusChange: ((HAConnectionStatus) -> Void)?
    public var onEntitiesUpdated: (([String: HAEntitySnapshot]) -> Void)?

    private var connection: HAConnection?
    private var statesToken: HACancellable?
    private var currentToken: String?

    /// Last delivered snapshots, reused for entities whose `last_updated` + `state` did not change
    /// so each HAKit cache event no longer deep-converts every attribute of every entity.
    private var snapshotCache: [String: HAEntitySnapshot] = [:]
    /// Latest HAKit state set awaiting conversion; bursts of `state_changed` events collapse into one delivery.
    private var pendingStates: Set<HAEntity>?
    private var statesFlushTask: Task<Void, Never>?
    /// Coalescing window for live entity updates delivered to `onEntitiesUpdated`.
    public var entityUpdateCoalescingInterval: Duration = .milliseconds(150)

    public override init() {
        super.init()
    }

    /// Probes a server via REST `/api/config` without replacing the active session.
    public func probeServer(baseURL: URL, token: String) async throws -> HAInstanceConfig {
        let endpoint = HAURLNormalizer.resolve(path: "/api/config", relativeTo: baseURL)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw HAKitSessionError.invalidResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw HAKitSessionError.authenticationRejected
        }
        guard (200..<300).contains(http.statusCode) else {
            throw HAKitSessionError.serverError("Server returned HTTP \(http.statusCode).")
        }
        return try JSONDecoder().decode(HAInstanceConfig.self, from: data)
    }

    /// Establishes a managed `HAKit` WebSocket connection with automatic reconnect & live state cache.
    public func connect(baseURL: URL, token: String) throws {
        disconnect()

        let info = try HAConnectionInfo(url: baseURL, userAgent: "HATV/2.0 (tvOS)")
        self.baseURL = info.url
        self.currentToken = token

        let configuration = HAConnectionConfiguration(
            connectionInfo: { info },
            fetchAuthToken: { completion in
                completion(.success(token))
            }
        )

        let connection = HAKit.connection(configuration: configuration, connectAutomatically: true)
        connection.callbackQueue = .main
        connection.delegate = self
        self.connection = connection

        statesToken = connection.caches.states().subscribe { [weak self] _, cached in
            self?.scheduleStatesDelivery(cached.all)
        }
    }

    /// Queues the newest HAKit state set and delivers it at most once per coalescing window.
    /// The first load after connecting is delivered immediately so dashboards populate without delay.
    private func scheduleStatesDelivery(_ all: Set<HAEntity>) {
        pendingStates = all
        if snapshotCache.isEmpty {
            flushPendingStates()
            return
        }
        guard statesFlushTask == nil else { return }
        let interval = entityUpdateCoalescingInterval
        statesFlushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: interval)
            guard let self, !Task.isCancelled else { return }
            self.statesFlushTask = nil
            self.flushPendingStates()
        }
    }

    private func flushPendingStates() {
        guard let all = pendingStates else { return }
        pendingStates = nil
        let mapped = Self.convertEntities(all, reusing: snapshotCache)
        snapshotCache = mapped
        onEntitiesUpdated?(mapped)
    }

    public func reconnect() {
        connection?.connect()
    }

    public func disconnect() {
        statesToken?.cancel()
        statesToken = nil
        statesFlushTask?.cancel()
        statesFlushTask = nil
        pendingStates = nil
        snapshotCache = [:]
        connection?.delegate = nil
        connection?.disconnect()
        connection = nil
        currentToken = nil
        updateStatus(.disconnected)
    }

    // MARK: - HAConnectionDelegate

    nonisolated public func connection(_ connection: HAConnection, didTransitionTo state: HAConnectionState) {
        let mapped: HAConnectionStatus
        switch state {
        case .disconnected(let reason):
            switch reason {
            case .disconnected:
                mapped = .disconnected
            case .rejected:
                mapped = .rejected
            case .waitingToReconnect(_, _, let retryCount):
                mapped = .reconnecting(retryCount: retryCount)
            }
        case .connecting:
            mapped = .connecting
        case .authenticating:
            mapped = .authenticating
        case .ready(let version):
            mapped = .connected(version: version)
        }

        Task { @MainActor [weak self] in
            guard let self, self.connection === connection else { return }
            self.updateStatus(mapped)
        }
    }

    private func updateStatus(_ newStatus: HAConnectionStatus) {
        guard status != newStatus else { return }
        status = newStatus
        onStatusChange?(newStatus)
    }

    // MARK: - Core Requests

    public func fetchConfig() async throws -> HAInstanceConfig {
        let data = try await send(HARequest(type: .getConfig))
        return try decode(HAInstanceConfig.self, from: data)
    }

    public func fetchDashboards() async throws -> [HADashboardSummary] {
        let data = try await send(HARequest(type: .webSocket("lovelace/dashboards/list")))
        let list = try decode([HADashboardSummary].self, from: data)
        return [HADashboardSummary.defaultOverview] + list
    }

    /// Queries Home Assistant's user & system frontend preferences (`frontend/get_user_data` and
    /// `frontend/get_system_data` with `key: "core"`) to resolve the exact `default_panel` dashboard
    /// configured on Home Assistant (matching `getDefaultPanelUrlPath` in `home-assistant/frontend`).
    public func fetchDefaultPanelURLPath() async -> String? {
        for wsType in ["frontend/get_user_data", "frontend/get_system_data"] {
            if let data = try? await send(HARequest(type: .webSocket(wsType), data: ["key": "core"])),
               case .dictionary(let dict) = data,
               let valueObj = dict["value"] as? [String: Any],
               let panel = (valueObj["default_panel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !panel.isEmpty {
                return panel
            }
        }
        return nil
    }

    public func fetchLovelaceConfig(urlPath: String?) async throws -> HAJSONObject {
        var payload: [String: Any] = ["force": false]
        if let urlPath, !urlPath.isEmpty {
            payload["url_path"] = urlPath
        }
        let data = try await send(HARequest(type: .webSocket("lovelace/config"), data: payload))
        guard case .dictionary(let dict) = data else {
            throw HAKitSessionError.invalidResponse
        }
        return dict.mapValues { HAJSONValue(any: $0) }
    }

    public func fetchAreas() async throws -> [HAArea] {
        let data = try await send(HARequest(type: .webSocket("config/area_registry/list")))
        return try decode([HAArea].self, from: data)
    }

    public func fetchFloors() async throws -> [HAFloor] {
        let data = try await send(HARequest(type: .webSocket("config/floor_registry/list")))
        return try decode([HAFloor].self, from: data)
    }

    public func fetchDevices() async throws -> [HADevice] {
        let data = try await send(HARequest(type: .webSocket("config/device_registry/list")))
        return try decode([HADevice].self, from: data)
    }

    public func fetchEntityRegistry() async throws -> [HAEntityRegistryEntry] {
        let data = try await send(HARequest(type: .webSocket("config/entity_registry/list")))
        return try decode([HAEntityRegistryEntry].self, from: data)
    }

    public func fetchLabels() async throws -> [HALabel] {
        let data = try await send(HARequest(type: .webSocket("config/label_registry/list")))
        return try decode([HALabel].self, from: data)
    }

    public func fetchCurrentUserID() async -> String? {
        guard let data = try? await send(HARequest(type: .webSocket("auth/current_user"))),
              case .dictionary(let dict) = data else {
            return nil
        }
        return dict["id"] as? String
    }

    public func callService(
        domain: String,
        service: String,
        entityIDs: [String] = [],
        areaIDs: [String] = [],
        deviceIDs: [String] = [],
        data serviceData: HAJSONObject = [:]
    ) async throws {
        var payload: [String: Any] = [
            "domain": domain,
            "service": service,
        ]
        var target: [String: Any] = [:]
        if !entityIDs.isEmpty {
            target["entity_id"] = entityIDs
        }
        if !areaIDs.isEmpty {
            target["area_id"] = areaIDs
        }
        if !deviceIDs.isEmpty {
            target["device_id"] = deviceIDs
        }
        if !target.isEmpty {
            payload["target"] = target
        }
        if !serviceData.isEmpty {
            payload["service_data"] = serviceData.mapValues(\.foundationValue)
        }
        _ = try await send(HARequest(type: .callService, data: payload))
    }

    // MARK: - Media, Cameras & History

    public func signedURL(for path: String, expires: Int = 3600) async throws -> URL {
        guard let baseURL else { throw HAKitSessionError.notConnected }
        let data = try await send(HARequest(
            type: .webSocket("auth/sign_path"),
            data: ["path": path, "expires": expires]
        ))
        guard case .dictionary(let dict) = data,
              let signedPath = dict["path"] as? String else {
            throw HAKitSessionError.invalidResponse
        }
        return HAURLNormalizer.resolve(path: signedPath, relativeTo: baseURL)
    }

    public func resolveMediaSourceURL(mediaContentID: String) async throws -> URL {
        guard let baseURL else { throw HAKitSessionError.notConnected }
        if mediaContentID.hasPrefix("media-source://image_upload/") {
            let id = String(mediaContentID.dropFirst("media-source://image_upload/".count))
            if !id.isEmpty {
                return HAURLNormalizer.resolve(path: "/api/image/serve/\(id)/original", relativeTo: baseURL)
            }
        }
        let data = try await send(HARequest(
            type: .webSocket("media_source/resolve_media"),
            data: ["media_content_id": mediaContentID]
        ))
        guard case .dictionary(let dict) = data,
              let resolvedPath = dict["url"] as? String, !resolvedPath.isEmpty else {
            throw HAKitSessionError.invalidResponse
        }
        return HAURLNormalizer.resolve(path: resolvedPath, relativeTo: baseURL)
    }

    /// Discovers background images stored on Home Assistant across:
    /// 1. Built-in HA Image Uploads (`image/list` → `/api/image/serve/<id>/original`)
    /// 2. Home Assistant Media Source folders (`media_source/browse_media` on `media-source://media_source` & `media-source://image_upload`, up to depth 2).
    public func discoverServerBackgroundImages(limit: Int = 48) async -> [HABackgroundImageItem] {
        var discovered: [HABackgroundImageItem] = []
        var seenSources: Set<String> = []

        func appendIfUnique(_ item: HABackgroundImageItem) {
            guard discovered.count < limit, !item.source.isEmpty else { return }
            if seenSources.insert(item.source).inserted {
                discovered.append(item)
            }
        }

        // 1. Home Assistant Image Uploads (`image/list`)
        if let uploadData = try? await send(HARequest(type: .webSocket("image/list"))),
           case .array(let arr) = uploadData {
            for raw in arr {
                // Elements of an `HAData.array` are `HAData` values, never `[String: Any]`, so the old
                // `as? [String: Any]` cast always failed and uploads never reached the wallpaper picker.
                guard case .dictionary(let dict) = raw,
                      let id = dict["id"] as? String, !id.isEmpty else { continue }
                let name = (dict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = (name?.isEmpty == false) ? name! : "Upload \(id.prefix(6))"
                appendIfUnique(HABackgroundImageItem(
                    title: title,
                    source: "/api/image/serve/\(id)/original",
                    category: .imageUpload,
                    folderLabel: "HA Image Uploads"
                ))
            }
        }

        // 2. Home Assistant Media Source folders (`media_source/browse_media`)
        let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "heic", "avif", "gif"]
        func isImageItem(mediaContentType: String?, contentID: String, title: String) -> Bool {
            if let ct = mediaContentType?.lowercased(), ct.hasPrefix("image/") || ct == "image" {
                return true
            }
            let ext = URL(fileURLWithPath: contentID).pathExtension.lowercased()
            if imageExtensions.contains(ext) { return true }
            let titleExt = URL(fileURLWithPath: title).pathExtension.lowercased()
            return imageExtensions.contains(titleExt)
        }

        func browse(mediaContentID: String?, folderPath: String, depth: Int) async {
            guard depth <= 2, discovered.count < limit else { return }
            var reqData: [String: Any] = [:]
            if let mediaContentID, !mediaContentID.isEmpty {
                reqData["media_content_id"] = mediaContentID
            }
            guard let response = try? await send(HARequest(type: .webSocket("media_source/browse_media"), data: reqData)),
                  case .dictionary(let dict) = response,
                  let children = dict["children"] as? [[String: Any]] else {
                return
            }

            var subFolders: [(id: String, name: String)] = []
            for child in children {
                guard discovered.count < limit else { break }
                let childID = child["media_content_id"] as? String ?? ""
                let childTitle = (child["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Image"
                let canExpand = (child["can_expand"] as? Bool) ?? false
                let contentType = child["media_content_type"] as? String

                if canExpand && !childID.isEmpty {
                    // Prioritize folders likely to hold wallpapers/backgrounds/local media
                    let lower = (childID + " " + childTitle).lowercased()
                    if depth == 0 || lower.contains("local") || lower.contains("media") || lower.contains("wall") || lower.contains("back") || lower.contains("img") || lower.contains("image") || lower.contains("photo") || lower.contains("theme") || lower.contains("upload") {
                        subFolders.append((id: childID, name: childTitle))
                    }
                } else if !childID.isEmpty && isImageItem(mediaContentType: contentType, contentID: childID, title: childTitle) {
                    let isUpload = childID.hasPrefix("media-source://image_upload/")
                    let cleanSource: String = {
                        if isUpload {
                            let id = String(childID.dropFirst("media-source://image_upload/".count))
                            return id.isEmpty ? childID : "/api/image/serve/\(id)/original"
                        }
                        return childID
                    }()
                    appendIfUnique(HABackgroundImageItem(
                        title: childTitle,
                        source: cleanSource,
                        category: isUpload ? .imageUpload : .mediaFolder,
                        folderLabel: folderPath.isEmpty ? "HA Media" : folderPath
                    ))
                }
            }

            for folder in subFolders.prefix(8) {
                guard discovered.count < limit else { break }
                let nextPath = folderPath.isEmpty ? folder.name : "\(folderPath) / \(folder.name)"
                await browse(mediaContentID: folder.id, folderPath: nextPath, depth: depth + 1)
            }
        }

        await browse(mediaContentID: "media-source://media_source", folderPath: "Media", depth: 0)
        await browse(mediaContentID: "media-source://image_upload", folderPath: "HA Image Uploads", depth: 1)

        return discovered
    }

    public func fetchThemes() async throws -> HAThemesCatalog {
        let data = try await send(HARequest(type: .webSocket("frontend/get_themes")))
        guard case .dictionary(let dict) = data else {
            return HAThemesCatalog()
        }
        let defaultTheme = (dict["default_theme"] as? String) ?? "default"
        let defaultDark = dict["default_dark_theme"] as? String
        let rawThemesDict = dict["themes"] as? [String: Any] ?? [:]

        func stringified(_ anyVal: Any) -> String? {
            if let s = anyVal as? String { return s }
            if let n = anyVal as? NSNumber { return n.stringValue }
            return nil
        }

        let cssVarRegex = try? NSRegularExpression(pattern: #"var\(\s*--([a-zA-Z0-9_-]+)(?:\s*,\s*([^)]+))?\)"#)

        let parsedThemes: [HAServerTheme] = rawThemesDict.keys.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }.compactMap { themeName in
            guard let themeObj = rawThemesDict[themeName] as? [String: Any] else { return nil }
            // Seed with Home Assistant core dark-mode CSS defaults so theme expressions like
            // `rgba(var(--rgb-card-background-color), 0.7)` resolve cleanly instead of returning nil.
            var mergedVars: [String: String] = [
                "rgb-primary-background-color": "17, 17, 17",
                "rgb-secondary-background-color": "32, 32, 32",
                "rgb-card-background-color": "28, 28, 28",
                "rgb-primary-color": "3, 169, 244",
                "rgb-accent-color": "255, 152, 0",
                "rgb-primary-text-color": "225, 225, 225",
                "rgb-secondary-text-color": "155, 155, 155",
            ]
            for (k, v) in themeObj where k != "modes" {
                if let s = stringified(v) { mergedVars[k] = s }
            }
            // Match `apply_themes_on_element.ts` in dark mode: merge `modes.dark` directly over top-level vars
            // without polluting dark mode with `modes.light` variables!
            if let modes = themeObj["modes"] as? [String: Any] {
                if let darkVars = modes["dark"] as? [String: Any] {
                    for (k, v) in darkVars {
                        if let s = stringified(v) { mergedVars[k] = s }
                    }
                } else if let lightVars = modes["light"] as? [String: Any] {
                    for (k, v) in lightVars where mergedVars[k] == nil {
                        if let s = stringified(v) { mergedVars[k] = s }
                    }
                }
            }

            func resolveVar(_ key: String) -> String? {
                guard var val = mergedVars[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !val.isEmpty else {
                    return nil
                }
                if let cssVarRegex {
                    for _ in 0..<4 {
                        guard val.contains("var(--") else { break }
                        let ns = val as NSString
                        let matches = cssVarRegex.matches(in: val, range: NSRange(location: 0, length: ns.length))
                        guard !matches.isEmpty else { break }
                        var updated = val
                        var changed = false
                        for match in matches.reversed() {
                            let refKey = ns.substring(with: match.range(at: 1))
                            let fallback: String? = match.range(at: 2).location != NSNotFound
                                ? ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                                : nil
                            if let replacement = mergedVars[refKey]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? fallback,
                               let swiftRange = Range(match.range, in: updated) {
                                updated.replaceSubrange(swiftRange, with: replacement)
                                changed = true
                            }
                        }
                        val = updated
                        if !changed { break }
                    }
                }
                return val.contains("var(--") ? nil : val
            }

            let radiusRaw = resolveVar("ha-card-border-radius")?
                .replacingOccurrences(of: "px", with: "")
                .trimmingCharacters(in: .whitespaces)
            let radius = radiusRaw.flatMap(Double.init)

            return HAServerTheme(
                name: themeName,
                primaryColor: resolveVar("primary-color"),
                accentColor: resolveVar("accent-color"),
                primaryBackgroundColor: resolveVar("primary-background-color"),
                cardBackgroundColor: resolveVar("ha-card-background") ?? resolveVar("card-background-color"),
                cardBorderRadius: radius,
                lovelaceBackground: resolveVar("lovelace-background")
                    ?? resolveVar("ha-panel-background")
                    ?? resolveVar("ha-view-background")
                    ?? resolveVar("background-image")
            )
        }

        // Also fetch the user's personal Home Assistant profile theme (`frontend/get_user_data` key: "core"),
        // matching how HA Web/iOS/Android resolve the active theme on dashboards without an explicit `theme:`.
        var userSelectedTheme: String?
        if let userData = try? await send(
            HARequest(type: .webSocket("frontend/get_user_data"), data: ["key": "core"])
        ), case .dictionary(let userDict) = userData,
           let valueObj = userDict["value"] as? [String: Any] {
            if let selectedThemeObj = valueObj["selectedTheme"] as? [String: Any],
               let themeName = selectedThemeObj["theme"] as? String,
               !themeName.isEmpty {
                userSelectedTheme = themeName
            } else if let themeName = valueObj["selectedTheme"] as? String, !themeName.isEmpty {
                userSelectedTheme = themeName
            }
        }

        return HAThemesCatalog(
            defaultTheme: defaultTheme,
            defaultDarkTheme: defaultDark,
            userSelectedTheme: userSelectedTheme,
            themes: parsedThemes
        )
    }

    public func signedCameraPreviewURL(entityID: String) async throws -> URL {
        try await signedURL(for: "/api/camera_proxy/\(entityID)")
    }

    public func cameraHLSStreamURL(entityID: String) async throws -> URL {
        guard let baseURL else { throw HAKitSessionError.notConnected }
        let data = try await send(HARequest(
            type: .webSocket("camera/stream"),
            data: ["entity_id": entityID, "format": "hls"]
        ))
        guard case .dictionary(let dict) = data,
              let rawPath = dict["url"] as? String else {
            throw HAKitSessionError.invalidResponse
        }
        return HAURLNormalizer.resolve(path: rawPath, relativeTo: baseURL)
    }

    // MARK: - Home Assistant WebRTC Camera Signaling (`camera/webrtc/*`)

    public struct HAWebRTCICEServer: Equatable, Sendable {
        public let urls: [String]
        public let username: String?
        public let credential: String?

        public init(urls: [String], username: String? = nil, credential: String? = nil) {
            self.urls = urls
            self.username = username
            self.credential = credential
        }
    }

    public enum HAWebRTCOfferEvent: Sendable {
        case session(id: String)
        case answer(sdp: String)
        case candidate(candidate: String, sdpMid: String?, sdpMLineIndex: Int32)
        case error(message: String)
    }

    public func fetchWebRTCICEServers(entityID: String) async -> [HAWebRTCICEServer] {
        guard let data = try? await send(
            HARequest(
                type: .webSocket("camera/webrtc/get_client_config"),
                data: ["entity_id": entityID]
            )
        ),
        case .dictionary(let dict) = data,
        let config = dict["configuration"] as? [String: Any],
        let rawServers = config["iceServers"] as? [[String: Any]] else {
            return [HAWebRTCICEServer(urls: ["stun:stun.l.google.com:19302"])]
        }

        let parsed: [HAWebRTCICEServer] = rawServers.compactMap { entry in
            var urls: [String] = []
            if let single = entry["urls"] as? String, !single.isEmpty {
                urls = [single]
            } else if let many = entry["urls"] as? [String] {
                urls = many.filter { !$0.isEmpty }
            }
            guard !urls.isEmpty else { return nil }
            return HAWebRTCICEServer(
                urls: urls,
                username: entry["username"] as? String,
                credential: entry["credential"] as? String
            )
        }
        return parsed.isEmpty ? [HAWebRTCICEServer(urls: ["stun:stun.l.google.com:19302"])] : parsed
    }

    public func subscribeWebRTCOffer(
        entityID: String,
        offerSDP: String,
        onEvent: @escaping @Sendable (HAWebRTCOfferEvent) -> Void
    ) -> (@Sendable () -> Void)? {
        guard let connection else { return nil }
        let request = HARequest(
            type: .webSocket("camera/webrtc/offer"),
            data: [
                "entity_id": entityID,
                "offer": offerSDP,
            ]
        )
        let token = connection.subscribe(
            to: request,
            initiated: { result in
                if case .failure(let error) = result {
                    onEvent(.error(message: error.localizedDescription))
                }
            },
            handler: { _, data in
                guard case .dictionary(let dict) = data,
                      let eventType = dict["type"] as? String else {
                    return
                }
                switch eventType {
                case "session":
                    if let sid = dict["session_id"] as? String, !sid.isEmpty {
                        onEvent(.session(id: sid))
                    }
                case "answer":
                    if let sdp = dict["answer"] as? String, !sdp.isEmpty {
                        onEvent(.answer(sdp: sdp))
                    }
                case "candidate":
                    if let candObj = dict["candidate"] as? [String: Any],
                       let candStr = candObj["candidate"] as? String, !candStr.isEmpty {
                        let sdpMid = candObj["sdpMid"] as? String
                        let mLine = (candObj["sdpMLineIndex"] as? NSNumber)?.int32Value ?? 0
                        onEvent(.candidate(candidate: candStr, sdpMid: sdpMid, sdpMLineIndex: mLine))
                    }
                case "error":
                    let msg = (dict["message"] as? String) ?? (dict["code"] as? String) ?? "WebRTC offer failed"
                    onEvent(.error(message: msg))
                default:
                    break
                }
            }
        )
        return {
            token.cancel()
        }
    }

    public func sendWebRTCCandidate(
        entityID: String,
        sessionID: String,
        candidate: String,
        sdpMid: String?,
        sdpMLineIndex: Int32
    ) async {
        var candPayload: [String: Any] = [
            "candidate": candidate,
            "sdpMLineIndex": Int(sdpMLineIndex),
        ]
        if let sdpMid {
            candPayload["sdpMid"] = sdpMid
        }
        _ = try? await send(
            HARequest(
                type: .webSocket("camera/webrtc/candidate"),
                data: [
                    "entity_id": entityID,
                    "session_id": sessionID,
                    "candidate": candPayload,
                ]
            )
        )
    }

    // MARK: - Mobile App Device Registration (`mobile_app` integration)

    /// Registers this Apple TV as a `mobile_app` device and returns its webhook ID.
    /// See https://developers.home-assistant.io/docs/api/native-app-integration/setup
    public func registerMobileAppDevice(_ registration: HAMobileAppRegistration) async throws -> String {
        let json = try await postJSON(path: "/api/mobile_app/registrations", body: registration.payload)
        guard let webhookID = json["webhook_id"] as? String, !webhookID.isEmpty else {
            throw HAKitSessionError.invalidResponse
        }
        return webhookID
    }

    /// Sends one webhook command (`register_sensor`, `update_sensor_states`, `update_registration`…).
    /// Webhooks need no auth header; the webhook ID is the secret.
    public func sendMobileAppWebhook(webhookID: String, type: String, data: Any) async throws {
        _ = try await postJSON(
            path: "/api/webhook/\(webhookID)",
            body: ["type": type, "data": data],
            authorized: false
        )
    }

    /// Opens Home Assistant's local push channel so `notify.mobile_app_*` messages reach the TV while
    /// the app is connected. HAKit re-subscribes on reconnect. Returns a cancel closure.
    public func subscribeMobileAppPushChannel(
        webhookID: String,
        onNotification: @escaping @Sendable (HAMobileAppNotification) -> Void
    ) -> (@Sendable () -> Void)? {
        guard let connection else { return nil }
        let request = HARequest(
            type: .webSocket("mobile_app/push_notification_channel"),
            data: ["webhook_id": webhookID, "support_confirm": false]
        )
        let token = connection.subscribe(
            to: request,
            initiated: { _ in },
            handler: { _, data in
                guard case .dictionary(let dict) = data else { return }
                let message = (dict["message"] as? String) ?? ""
                guard !message.isEmpty else { return }
                onNotification(HAMobileAppNotification(title: dict["title"] as? String, message: message))
            }
        )
        return { token.cancel() }
    }

    private func postJSON(path: String, body: [String: Any], authorized: Bool = true) async throws -> [String: Any] {
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        var request = URLRequest(url: HAURLNormalizer.resolve(path: path, relativeTo: baseURL))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        if authorized {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw HAKitSessionError.invalidResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw HAKitSessionError.authenticationRejected
        }
        guard (200..<300).contains(http.statusCode) else {
            throw HAKitSessionError.serverError("Home Assistant returned HTTP \(http.statusCode).")
        }
        if data.isEmpty { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    public func isSameOriginAsServer(_ url: URL) -> Bool {
        guard let baseURL,
              let targetScheme = url.scheme?.lowercased(),
              let baseScheme = baseURL.scheme?.lowercased(),
              targetScheme == baseScheme,
              let targetHost = url.host?.lowercased(),
              let baseHost = baseURL.host?.lowercased(),
              targetHost == baseHost else {
            return false
        }
        let defaultPort: (String) -> Int = { $0 == "https" ? 443 : 80 }
        let targetPort = url.port ?? defaultPort(targetScheme)
        let basePort = baseURL.port ?? defaultPort(baseScheme)
        return targetPort == basePort
    }

    public func fetchSnapshotData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12
        if let token = currentToken,
           isSameOriginAsServer(url),
           url.query?.contains("authSig=") != true {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
            throw HAKitSessionError.invalidResponse
        }
        return data
    }

    /// Fetches both numeric points and categorical state timeline segments over Home Assistant's
    /// authenticated WebSocket (`history/history_during_period`), with `recorder/statistics_during_period`
    /// and REST `/api/history/period` fallbacks so graphs always populate reliably.
    public func fetchEntityHistory(
        entityID: String,
        hours: Int = 24
    ) async throws -> (points: [HAHistoryPoint], segments: [HAStateHistorySegment]) {
        let end = Date()
        let start = end.addingTimeInterval(-Double(max(1, hours)) * 3600)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        // 1. Primary path: Home Assistant WebSocket `history/history_during_period`
        if let wsData = try? await send(HARequest(
            type: .webSocket("history/history_during_period"),
            data: [
                "start_time": iso.string(from: start),
                "end_time": iso.string(from: end),
                "entity_ids": [entityID],
                "include_start_time_state": true,
                "significant_changes_only": false,
                "minimal_response": true,
                "no_attributes": true,
            ]
        )),
           case .dictionary(let dict) = wsData,
           let rawEntries = dict[entityID] as? [[String: Any]],
           !rawEntries.isEmpty {
            var parsed = Self.parseWebSocketHistoryEntries(rawEntries, start: start, end: end)
            if parsed.points.count < 2,
               let statPoints = try? await fetchStatistics(statisticIDs: [entityID], hours: hours)[entityID],
               statPoints.count >= 2 {
                parsed.points = statPoints
            }
            return parsed
        }

        // 2. Fallback: Long-term recorder statistics (`recorder/statistics_during_period`)
        if let stats = try? await fetchStatistics(statisticIDs: [entityID], hours: hours)[entityID],
           !stats.isEmpty {
            return (stats, [])
        }

        // 3. Fallback: REST `/api/history/period`
        let restPoints = try await fetchRESTHistory(entityID: entityID, start: start, end: end)
        return (restPoints, [])
    }

    public func fetchHistory(entityID: String, hours: Int = 24) async throws -> [HAHistoryPoint] {
        try await fetchEntityHistory(entityID: entityID, hours: hours).points
    }

    private func fetchRESTHistory(entityID: String, start: Date, end: Date) async throws -> [HAHistoryPoint] {
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let encodedStart = iso.string(from: start)
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? iso.string(from: start)
        let baseEndpoint = HAURLNormalizer.resolve(path: "/api/history/period/\(encodedStart)", relativeTo: baseURL)
        var components = URLComponents(url: baseEndpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "filter_entity_id", value: entityID),
            URLQueryItem(name: "end_time", value: iso.string(from: end)),
            URLQueryItem(name: "minimal_response", value: "1"),
            URLQueryItem(name: "significant_changes_only", value: "0"),
        ]
        guard let url = components?.url else {
            throw HAKitSessionError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HAKitSessionError.invalidResponse
        }

        return Self.parseHistory(data: data)
    }

    public func fetchStatistics(
        statisticIDs: [String],
        hours: Int = 24,
        startDateOverride: Date? = nil,
        periodOverride: String? = nil,
        preferChange: Bool = false
    ) async throws -> [String: [HAHistoryPoint]] {
        guard !statisticIDs.isEmpty else { return [:] }
        let end = Date()
        let start = startDateOverride ?? end.addingTimeInterval(-Double(max(1, hours)) * 3600)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let period = periodOverride ?? (hours <= 24 ? "5minute" : (hours <= 168 ? "hour" : "day"))

        var payload: [String: Any] = [
            "start_time": iso.string(from: start),
            "end_time": iso.string(from: end),
            "statistic_ids": statisticIDs,
            "period": period,
        ]
        if preferChange {
            payload["types"] = ["change", "sum", "state", "mean"]
        }

        let data = try await send(HARequest(
            type: .webSocket("recorder/statistics_during_period"),
            data: payload
        ))

        guard case .dictionary(let dict) = data else { return [:] }
        var output: [String: [HAHistoryPoint]] = [:]

        for id in statisticIDs {
            guard let buckets = dict[id] as? [[String: Any]] else { continue }
            if preferChange {
                // Prefer explicit `change` deltas; if absent and only cumulative `sum`/`state` exists, compute consecutive diffs!
                let hasExplicitChange = buckets.contains { ($0["change"] as? NSNumber) != nil }
                if hasExplicitChange {
                    let points: [HAHistoryPoint] = buckets.compactMap { bucket in
                        guard let ts = Self.bucketStartDate(bucket),
                              let changeVal = (bucket["change"] as? NSNumber)?.doubleValue else { return nil }
                        return HAHistoryPoint(timestamp: ts, value: changeVal)
                    }
                    if !points.isEmpty { output[id] = points }
                } else {
                    let rawCumulative: [(Date, Double)] = buckets.compactMap { bucket in
                        guard let ts = Self.bucketStartDate(bucket),
                              let val = (bucket["sum"] as? NSNumber)?.doubleValue ?? (bucket["state"] as? NSNumber)?.doubleValue else {
                            return nil
                        }
                        return (ts, val)
                    }
                    if rawCumulative.count >= 2 {
                        var deltas: [HAHistoryPoint] = []
                        for (prev, curr) in zip(rawCumulative, rawCumulative.dropFirst()) {
                            deltas.append(HAHistoryPoint(timestamp: curr.0, value: max(0, curr.1 - prev.1)))
                        }
                        output[id] = deltas
                    }
                }
            } else {
                let points: [HAHistoryPoint] = buckets.compactMap { bucket in
                    guard let ts = Self.bucketStartDate(bucket),
                          let value = (bucket["mean"] as? NSNumber)?.doubleValue
                            ?? (bucket["state"] as? NSNumber)?.doubleValue
                            ?? (bucket["change"] as? NSNumber)?.doubleValue
                            ?? (bucket["sum"] as? NSNumber)?.doubleValue else {
                        return nil
                    }
                    return HAHistoryPoint(timestamp: ts, value: value)
                }
                if !points.isEmpty { output[id] = points }
            }
        }
        return output
    }

    nonisolated private static func bucketStartDate(_ bucket: [String: Any]) -> Date? {
        if let millis = (bucket["start"] as? NSNumber)?.doubleValue {
            return Date(timeIntervalSince1970: millis > 10_000_000_000 ? millis / 1000.0 : millis)
        }
        if let str = bucket["start"] as? String {
            return parseISODate(str)
        }
        return nil
    }

    public func fetchEnergyPreferences() async throws -> HAEnergyPrefs {
        let data = try await send(HARequest(type: .webSocket("energy/get_prefs")))
        guard case .dictionary(let dict) = data else {
            return HAEnergyPrefs()
        }

        let sources = dict["energy_sources"] as? [[String: Any]] ?? []
        var gridIn: [String] = []
        var gridOut: [String] = []
        var solar: [String] = []
        var batteryFrom: [String] = []
        var batteryTo: [String] = []
        var gas: [String] = []
        var water: [String] = []
        var gridCosts: [String] = []
        var gridCompensations: [String] = []
        var gasCosts: [String] = []
        var waterCosts: [String] = []
        var priceEntityIDs: [String: String] = [:]
        var staticPrices: [String: Double] = [:]
        var co2SignalEntity: String?

        func recordPrice(_ item: [String: Any], statID: String?) {
            guard let statID, !statID.isEmpty else { return }
            if let priceEntity = item["entity_energy_price"] as? String, !priceEntity.isEmpty {
                priceEntityIDs[statID] = priceEntity
            }
            if let numPrice = (item["number_energy_price"] as? NSNumber)?.doubleValue {
                staticPrices[statID] = numPrice
            }
        }

        for source in sources {
            let type = (source["type"] as? String)?.lowercased() ?? ""
            switch type {
            case "grid":
                if let statIn = source["stat_energy_from"] as? String {
                    gridIn.append(statIn)
                    recordPrice(source, statID: statIn)
                }
                if let statCost = source["stat_cost"] as? String, !statCost.isEmpty {
                    gridCosts.append(statCost)
                }
                if let statOut = source["stat_energy_to"] as? String {
                    gridOut.append(statOut)
                    recordPrice(source, statID: statOut)
                }
                if let statComp = source["stat_compensation"] as? String, !statComp.isEmpty {
                    gridCompensations.append(statComp)
                }
                if let flowsFrom = source["flow_from"] as? [[String: Any]] {
                    for flow in flowsFrom {
                        let statIn = flow["stat_energy_from"] as? String
                        if let statIn {
                            gridIn.append(statIn)
                            recordPrice(flow, statID: statIn)
                        }
                        if let statCost = flow["stat_cost"] as? String, !statCost.isEmpty {
                            gridCosts.append(statCost)
                        }
                    }
                }
                if let flowsTo = source["flow_to"] as? [[String: Any]] {
                    for flow in flowsTo {
                        let statOut = flow["stat_energy_to"] as? String
                        if let statOut {
                            gridOut.append(statOut)
                            recordPrice(flow, statID: statOut)
                        }
                        if let statComp = flow["stat_compensation"] as? String, !statComp.isEmpty {
                            gridCompensations.append(statComp)
                        }
                    }
                }
            case "solar":
                if let statSolar = source["stat_energy_from"] as? String {
                    solar.append(statSolar)
                }
            case "battery":
                if let statFrom = source["stat_energy_from"] as? String {
                    batteryFrom.append(statFrom)
                }
                if let statTo = source["stat_energy_to"] as? String {
                    batteryTo.append(statTo)
                }
            case "gas":
                if let statGas = source["stat_energy_from"] as? String {
                    gas.append(statGas)
                    recordPrice(source, statID: statGas)
                }
                if let statCost = source["stat_cost"] as? String, !statCost.isEmpty {
                    gasCosts.append(statCost)
                }
            case "water":
                if let statWater = source["stat_energy_from"] as? String {
                    water.append(statWater)
                    recordPrice(source, statID: statWater)
                }
                if let statCost = source["stat_cost"] as? String, !statCost.isEmpty {
                    waterCosts.append(statCost)
                }
            case "co2_signal", "fossil_fuel_percentage":
                if let entity = (source["stat_energy_from"] as? String) ?? (source["entity_id"] as? String), !entity.isEmpty {
                    co2SignalEntity = entity
                }
            default:
                break
            }
        }

        if co2SignalEntity == nil, let co2Entry = dict["co2_signal"] as? [String: Any] {
            co2SignalEntity = (co2Entry["entity_id"] as? String) ?? (co2Entry["stat_id"] as? String)
        }

        let rawDevices = dict["device_consumption"] as? [[String: Any]] ?? []
        let devices = rawDevices.compactMap { item -> HAEnergyDeviceSource? in
            guard let stat = item["stat_consumption"] as? String, !stat.isEmpty else { return nil }
            return HAEnergyDeviceSource(statConsumption: stat, name: item["name"] as? String)
        }

        return HAEnergyPrefs(
            gridConsumptionIDs: gridIn,
            gridReturnIDs: gridOut,
            solarIDs: solar,
            batteryFromIDs: batteryFrom,
            batteryToIDs: batteryTo,
            gasIDs: gas,
            waterIDs: water,
            gridCostIDs: gridCosts,
            gridCompensationIDs: gridCompensations,
            gasCostIDs: gasCosts,
            waterCostIDs: waterCosts,
            energyPriceEntityIDs: priceEntityIDs,
            staticEnergyPrices: staticPrices,
            co2SignalEntityID: co2SignalEntity,
            deviceConsumption: devices
        )
    }

    public func fetchCalendarEvents(entityID: String, days: Int = 14) async throws -> [HACalendarEvent] {
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        let start = Date()
        let end = start.addingTimeInterval(Double(max(1, days)) * 86_400)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let endpoint = HAURLNormalizer.resolve(path: "/api/calendars/\(entityID)", relativeTo: baseURL)
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "start", value: iso.string(from: start)),
            URLQueryItem(name: "end", value: iso.string(from: end)),
        ]
        guard let url = components?.url else {
            throw HAKitSessionError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let rawArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.timeZone = .current
        dayFormatter.dateFormat = "yyyy-MM-dd"

        return rawArray.compactMap { item in
            guard let summary = item["summary"] as? String else { return nil }
            let startObj = item["start"] as? [String: Any]
            let endObj = item["end"] as? [String: Any]

            var isAllDay = false
            let startDate: Date? = {
                if let dt = startObj?["dateTime"] as? String {
                    return Self.parseISODate(dt)
                }
                if let d = startObj?["date"] as? String {
                    isAllDay = true
                    return dayFormatter.date(from: d)
                }
                return nil
            }()
            let endDate: Date? = {
                if let dt = endObj?["dateTime"] as? String {
                    return Self.parseISODate(dt)
                }
                if let d = endObj?["date"] as? String {
                    return dayFormatter.date(from: d)
                }
                return nil
            }()
            guard let startDate else { return nil }
            return HACalendarEvent(
                id: item["uid"] as? String,
                summary: summary,
                start: startDate,
                end: endDate ?? startDate.addingTimeInterval(3600),
                location: item["location"] as? String,
                isAllDay: isAllDay
            )
        }
        .sorted { $0.start < $1.start }
    }

    public func fetchLogbook(entityIDs: [String], hours: Int = 24) async throws -> [HALogbookEntry] {
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        let start = Date().addingTimeInterval(-Double(max(1, hours)) * 3600)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let encodedStart = iso.string(from: start)
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? iso.string(from: start)
        let baseEndpoint = HAURLNormalizer.resolve(path: "/api/logbook/\(encodedStart)", relativeTo: baseURL)
        var components = URLComponents(url: baseEndpoint, resolvingAgainstBaseURL: false)
        if !entityIDs.isEmpty {
            components?.queryItems = [URLQueryItem(name: "entity", value: entityIDs.joined(separator: ","))]
        }
        guard let url = components?.url else {
            throw HAKitSessionError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let rawArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return rawArray.compactMap { item in
            guard let whenStr = item["when"] as? String,
                  let when = Self.parseISODate(whenStr),
                  let name = item["name"] as? String else {
                return nil
            }
            return HALogbookEntry(
                when: when,
                name: name,
                message: item["message"] as? String,
                state: item["state"] as? String,
                entityID: item["entity_id"] as? String
            )
        }
        .sorted { $0.when > $1.when }
    }

    public func fetchTodoItems(entityID: String) async throws -> [HATodoItem] {
        let data = try await send(HARequest(
            type: .webSocket("todo/item/list"),
            data: ["entity_id": entityID]
        ))
        guard case .dictionary(let dict) = data,
              let rawItems = dict["items"] as? [[String: Any]] else {
            return []
        }
        return rawItems.compactMap { item in
            guard let uid = item["uid"] as? String,
                  let summary = item["summary"] as? String else {
                return nil
            }
            let status = (item["status"] as? String)?.lowercased() ?? "needs_action"
            return HATodoItem(uid: uid, summary: summary, isCompleted: status == "completed")
        }
    }

    public func setTodoItemCompleted(entityID: String, uid: String, completed: Bool) async throws {
        try await callService(
            domain: "todo",
            service: "update_item",
            entityIDs: [entityID],
            data: [
                "item": .string(uid),
                "status": .string(completed ? "completed" : "needs_action"),
            ]
        )
    }

    nonisolated public static func stringifyTemplateResult(_ result: Any) -> String {
        if result is NSNull {
            return ""
        }
        if let str = result as? String {
            return str
        }
        // JSON numbers arrive as NSNumber, and `as? Bool` also matches NSNumber 0 and 1.
        // Only a real JSON boolean (CFBoolean) is rendered as true/false.
        if let num = result as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return num.boolValue ? "true" : "false"
            }
            return num.stringValue
        }
        if let boolVal = result as? Bool {
            return boolVal ? "true" : "false"
        }
        let described = String(describing: result)
        return described == "<null>" ? "" : described
    }

    /// Subscribes continuously to a Home Assistant Jinja2 template (`render_template`) so template cards
    /// update automatically whenever any referenced entity state changes.
    public func subscribeTemplate(
        _ template: String,
        onUpdate: @escaping @MainActor (String) -> Void
    ) -> (@Sendable () -> Void)? {
        guard let connection else { return nil }
        let token = connection.subscribe(
            to: .renderTemplate(template),
            initiated: { _ in },
            handler: { _, event in
                let rendered = Self.stringifyTemplateResult(event.result)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                Task { @MainActor in
                    onUpdate(rendered)
                }
            }
        )
        return {
            token.cancel()
        }
    }

    private final class CancellationBag: @unchecked Sendable {
        private let lock = OSAllocatedUnfairLock<(token: HACancellable?, timeout: Task<Void, Never>?, cancelled: Bool)>(
            initialState: (nil, nil, false)
        )

        func set(token: HACancellable?, timeout: Task<Void, Never>?) {
            let shouldCancelNow = lock.withLock { state -> Bool in
                state.token = token
                state.timeout = timeout
                return state.cancelled
            }
            if shouldCancelNow {
                token?.cancel()
                timeout?.cancel()
            }
        }

        func cancelAll() {
            let (token, timeout) = lock.withLock { state -> (HACancellable?, Task<Void, Never>?) in
                state.cancelled = true
                let t = state.token
                let to = state.timeout
                state.token = nil
                state.timeout = nil
                return (t, to)
            }
            token?.cancel()
            timeout?.cancel()
        }
    }

    /// Evaluates a Jinja2 template on Home Assistant via `HAKit`'s `HATypedSubscription.renderTemplate`
    /// with timeout & Swift Task cancellation safety.
    public func renderTemplate(_ template: String) async throws -> String {
        guard let connection else { throw HAKitSessionError.notConnected }
        let bag = CancellationBag()
        let resumeLock = OSAllocatedUnfairLock<CheckedContinuation<String, Error>?>(initialState: nil)

        @Sendable func finish(_ result: Result<String, Error>) {
            let cont = resumeLock.withLock { c -> CheckedContinuation<String, Error>? in
                let existing = c
                c = nil
                return existing
            }
            bag.cancelAll()
            cont?.resume(with: result)
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                resumeLock.withLock { $0 = continuation }
                if Task.isCancelled {
                    finish(.failure(CancellationError()))
                    return
                }

                let token = connection.subscribe(
                    to: .renderTemplate(template),
                    initiated: { result in
                        if case .failure(let error) = result {
                            finish(.failure(error))
                        }
                    },
                    handler: { token, event in
                        token.cancel()
                        finish(.success(Self.stringifyTemplateResult(event.result)))
                    }
                )

                let timeout = Task {
                    try? await Task.sleep(for: .seconds(12))
                    guard !Task.isCancelled else { return }
                    finish(.failure(HAKitSessionError.invalidResponse))
                }
                bag.set(token: token, timeout: timeout)
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    /// Fetches weather forecasts primarily over HAKit's authenticated WebSocket (`call_service` with `return_response: true`),
    /// with automatic fallback to `weather/subscribe_forecast` and REST `/api/services/weather/get_forecasts?return_response`.
    public func fetchWeatherForecast(entityID: String, type: String = "daily") async throws -> [HAWeatherForecastEntry] {
        // 1. Primary: WebSocket `call_service` with `return_response: true`
        if let wsData = try? await send(HARequest(
            type: .callService,
            data: [
                "domain": "weather",
                "service": "get_forecasts",
                "target": ["entity_id": entityID],
                "service_data": ["type": type],
                "return_response": true,
            ]
        )), case .dictionary(let dict) = wsData {
            let responseDict = (dict["response"] as? [String: Any]) ?? dict
            if let entityPayload = responseDict[entityID] as? [String: Any],
               let rawArray = entityPayload["forecast"] as? [[String: Any]],
               !rawArray.isEmpty {
                let parsed = Self.parseForecastItems(rawArray)
                if !parsed.isEmpty { return parsed }
            }
        }

        // 2. Fallback: WebSocket `weather/subscribe_forecast` (one-shot)
        if let subscribed = try? await fetchWeatherForecastViaSubscribe(entityID: entityID, forecastType: type),
           !subscribed.isEmpty {
            return subscribed
        }

        // 3. Fallback: REST `/api/services/weather/get_forecasts?return_response`
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        let url = HAURLNormalizer.resolve(path: "/api/services/weather/get_forecasts?return_response", relativeTo: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "entity_id": entityID,
            "type": type,
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HAKitSessionError.invalidResponse
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let serviceResponse = (root["service_response"] as? [String: Any]) ?? root
        guard let entityPayload = serviceResponse[entityID] as? [String: Any],
              let forecastArray = entityPayload["forecast"] as? [[String: Any]] else {
            return []
        }

        return Self.parseForecastItems(forecastArray)
    }

    private func fetchWeatherForecastViaSubscribe(entityID: String, forecastType: String) async throws -> [HAWeatherForecastEntry] {
        guard let connection else { throw HAKitSessionError.notConnected }
        let req = HARequest(
            type: .webSocket("weather/subscribe_forecast"),
            data: ["entity_id": entityID, "forecast_type": forecastType]
        )
        let bag = CancellationBag()
        let resumeLock = OSAllocatedUnfairLock<CheckedContinuation<[HAWeatherForecastEntry], Error>?>(initialState: nil)

        @Sendable func finish(_ result: Result<[HAWeatherForecastEntry], Error>) {
            let cont = resumeLock.withLock { c -> CheckedContinuation<[HAWeatherForecastEntry], Error>? in
                let existing = c
                c = nil
                return existing
            }
            bag.cancelAll()
            cont?.resume(with: result)
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                resumeLock.withLock { $0 = continuation }
                if Task.isCancelled {
                    finish(.failure(CancellationError()))
                    return
                }

                let token = connection.subscribe(
                    to: req,
                    initiated: { result in
                        if case .failure(let error) = result {
                            finish(.failure(error))
                        }
                    },
                    handler: { token, data in
                        token.cancel()
                        if case .dictionary(let dict) = data,
                           let rawArray = dict["forecast"] as? [[String: Any]] {
                            finish(.success(Self.parseForecastItems(rawArray)))
                        } else {
                            finish(.success([]))
                        }
                    }
                )

                let timeout = Task {
                    try? await Task.sleep(for: .seconds(8))
                    guard !Task.isCancelled else { return }
                    finish(.success([]))
                }
                bag.set(token: token, timeout: timeout)
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    nonisolated public static func parseForecastItems(_ forecastArray: [[String: Any]]) -> [HAWeatherForecastEntry] {
        forecastArray.compactMap { item in
            guard let dateString = item["datetime"] as? String,
                  let date = parseISODate(dateString) else {
                return nil
            }
            return HAWeatherForecastEntry(
                datetime: date,
                condition: item["condition"] as? String,
                temperature: (item["temperature"] as? NSNumber)?.doubleValue,
                lowTemperature: (item["templow"] as? NSNumber)?.doubleValue,
                precipitation: (item["precipitation"] as? NSNumber)?.doubleValue,
                precipitationProbability: (item["precipitation_probability"] as? NSNumber)?.intValue,
                windSpeed: (item["wind_speed"] as? NSNumber)?.doubleValue,
                windBearing: (item["wind_bearing"] as? NSNumber)?.doubleValue,
                isDaytime: item["is_daytime"] as? Bool
            )
        }
    }

    // MARK: - Home Assistant Assist Pipeline

    public func fetchAssistPipelines() async throws -> [HAAssistPipeline] {
        let data = try await send(HARequest(type: .webSocket("assist_pipeline/pipeline/list")))
        guard case .dictionary(let dict) = data else { return [] }
        let preferredID = dict["preferred_pipeline"] as? String
        let rawList = dict["pipelines"] as? [[String: Any]] ?? []
        return rawList.compactMap { entry in
            guard let id = entry["id"] as? String,
                  let name = entry["name"] as? String else {
                return nil
            }
            let language = entry["language"] as? String ?? "en"
            return HAAssistPipeline(id: id, name: name, language: language, isPreferred: id == preferredID)
        }
    }

    public func runAssistText(
        _ text: String,
        pipelineID: String? = nil,
        conversationID: String? = nil,
        enableTTS: Bool = false
    ) async throws -> (speech: String, conversationID: String?, ttsAudioURL: URL?) {
        guard let connection else { throw HAKitSessionError.notConnected }
        let serverBaseURL = self.baseURL

        var payload: [String: Any] = [
            "start_stage": "intent",
            "end_stage": enableTTS ? "tts" : "intent",
            "input": ["text": text],
        ]
        if let pipelineID {
            payload["pipeline"] = pipelineID
        }
        if let conversationID {
            payload["conversation_id"] = conversationID
        }

        let request = HARequest(type: .webSocket("assist_pipeline/run"), data: payload, shouldRetry: false)
        let bag = CancellationBag()
        let stateLock = OSAllocatedUnfairLock<(
            continuation: CheckedContinuation<(speech: String, conversationID: String?, ttsAudioURL: URL?), Error>?,
            speech: String,
            convID: String?,
            ttsURL: URL?
        )>(initialState: (nil, "Done.", conversationID, nil))

        @Sendable func finish(_ result: Result<(speech: String, conversationID: String?, ttsAudioURL: URL?), Error>) {
            let cont = stateLock.withLock { s -> CheckedContinuation<(speech: String, conversationID: String?, ttsAudioURL: URL?), Error>? in
                let existing = s.continuation
                s.continuation = nil
                return existing
            }
            bag.cancelAll()
            cont?.resume(with: result)
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                stateLock.withLock { $0.continuation = continuation }
                if Task.isCancelled {
                    finish(.failure(CancellationError()))
                    return
                }

                let token = connection.subscribe(
                    to: request,
                    initiated: { result in
                        if case .failure(let error) = result {
                            finish(.failure(error))
                        }
                    },
                    handler: { token, data in
                        guard case .dictionary(let event) = data,
                              let eventType = event["type"] as? String else {
                            return
                        }

                        if eventType == "intent-end",
                           let eventData = event["data"] as? [String: Any],
                           let intentOutput = eventData["intent_output"] as? [String: Any] {
                            let convID = intentOutput["conversation_id"] as? String
                            let plainSpeech = ((intentOutput["response"] as? [String: Any])?["speech"] as? [String: Any])?["plain"] as? [String: Any]
                            let speechText = plainSpeech?["speech"] as? String
                            stateLock.withLock { s in
                                if let convID { s.convID = convID }
                                if let speechText { s.speech = speechText }
                            }
                        } else if eventType == "tts-end",
                                  let eventData = event["data"] as? [String: Any],
                                  let ttsOutput = eventData["tts_output"] as? [String: Any],
                                  let serverBaseURL {
                            if let urlPath = (ttsOutput["url_path"] as? String) ?? (ttsOutput["url"] as? String),
                               !urlPath.isEmpty {
                                let resolved = HAURLNormalizer.resolve(path: urlPath, relativeTo: serverBaseURL)
                                stateLock.withLock { $0.ttsURL = resolved }
                            }
                        } else if eventType == "error",
                                  let eventData = event["data"] as? [String: Any] {
                            let message = eventData["message"] as? String ?? "Assist pipeline error."
                            let snapshot = stateLock.withLock { ($0.speech, $0.convID) }
                            token.cancel()
                            if enableTTS && snapshot.0 != "Done." {
                                finish(.success((snapshot.0, snapshot.1, nil)))
                            } else {
                                finish(.failure(HAKitSessionError.serverError(message)))
                            }
                        } else if eventType == "run-end" {
                            let snapshot = stateLock.withLock { ($0.speech, $0.convID, $0.ttsURL) }
                            token.cancel()
                            finish(.success(snapshot))
                        }
                    }
                )

                let timeout = Task {
                    try? await Task.sleep(for: .seconds(25))
                    guard !Task.isCancelled else { return }
                    finish(.failure(HAKitSessionError.serverError("Assist timed out waiting for Home Assistant.")))
                }
                bag.set(token: token, timeout: timeout)
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    // MARK: - Helpers

    private struct UncheckedSendableHAData: @unchecked Sendable {
        let value: HAData
    }

    private final class SendContinuationBox: @unchecked Sendable {
        private let lock = OSAllocatedUnfairLock<Bool>(initialState: false)
        private let continuation: CheckedContinuation<UncheckedSendableHAData, Error>

        init(continuation: CheckedContinuation<UncheckedSendableHAData, Error>) {
            self.continuation = continuation
        }

        func resume(with result: Result<UncheckedSendableHAData, Error>) {
            let canResume = lock.withLock { resumed -> Bool in
                guard !resumed else { return false }
                resumed = true
                return true
            }
            if canResume {
                continuation.resume(with: result)
            }
        }
    }

    private func send(_ request: HARequest) async throws -> HAData {
        guard let connection else { throw HAKitSessionError.notConnected }
        let boxHolder = OSAllocatedUnfairLock<SendContinuationBox?>(initialState: nil)
        let bag = CancellationBag()

        let wrapped = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let box = SendContinuationBox(continuation: continuation)
                boxHolder.withLock { $0 = box }

                if Task.isCancelled {
                    bag.cancelAll()
                    box.resume(with: .failure(CancellationError()))
                    return
                }

                let timeoutTask = Task {
                    try? await Task.sleep(for: .seconds(20))
                    guard !Task.isCancelled else { return }
                    bag.cancelAll()
                    box.resume(with: .failure(HAKitSessionError.serverError("Home Assistant request timed out.")))
                }

                let token = connection.send(request) { result in
                    bag.cancelAll()
                    switch result {
                    case .success(let data):
                        box.resume(with: .success(UncheckedSendableHAData(value: data)))
                    case .failure(let error):
                        box.resume(with: .failure(error))
                    }
                }
                bag.set(token: token, timeout: timeoutTask)
            }
        } onCancel: {
            bag.cancelAll()
            let box = boxHolder.withLock { $0 }
            box?.resume(with: .failure(CancellationError()))
        }
        return wrapped.value
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: HAData) throws -> T {
        let foundationObject: Any
        switch data {
        case .dictionary(let dict):
            foundationObject = dict
        case .array(let array):
            foundationObject = array.map(Self.foundationObject(from:))
        case .primitive(let value):
            foundationObject = value
        case .empty:
            throw HAKitSessionError.invalidResponse
        }

        let jsonData = try JSONSerialization.data(withJSONObject: foundationObject)
        return try JSONDecoder().decode(T.self, from: jsonData)
    }

    nonisolated private static func foundationObject(from data: HAData) -> Any {
        switch data {
        case .dictionary(let dict): return dict
        case .array(let array): return array.map(foundationObject(from:))
        case .primitive(let value): return value
        case .empty: return NSNull()
        }
    }

    /// Maps HAKit entities to snapshots. An entity whose `last_updated` and `state` match the previous
    /// snapshot is reused as-is (Home Assistant bumps `last_updated` on every state or attribute change,
    /// which is also how `HAEntity` defines equality), so only changed entities pay for attribute conversion.
    nonisolated private static func convertEntities(
        _ entities: Set<HAEntity>,
        reusing previous: [String: HAEntitySnapshot] = [:]
    ) -> [String: HAEntitySnapshot] {
        var result: [String: HAEntitySnapshot] = [:]
        result.reserveCapacity(entities.count)
        for entity in entities {
            if let cached = previous[entity.entityId],
               cached.lastUpdated == entity.lastUpdated,
               cached.state == entity.state {
                result[entity.entityId] = cached
                continue
            }
            let attributes = entity.attributes.dictionary.mapValues { HAJSONValue(any: $0) }
            result[entity.entityId] = HAEntitySnapshot(
                entityID: entity.entityId,
                state: entity.state,
                attributes: attributes,
                lastChanged: entity.lastChanged,
                lastUpdated: entity.lastUpdated
            )
        }
        return result
    }

    nonisolated public static func parseWebSocketHistoryEntries(
        _ entries: [[String: Any]],
        start: Date,
        end: Date
    ) -> (points: [HAHistoryPoint], segments: [HAStateHistorySegment]) {
        var rawTimeline: [(date: Date, state: String)] = []
        rawTimeline.reserveCapacity(entries.count)

        for entry in entries {
            guard let rawState = (entry["s"] as? String) ?? (entry["state"] as? String) else { continue }
            let timestamp: Date? = {
                if let epoch = (entry["lu"] as? NSNumber)?.doubleValue ?? (entry["lc"] as? NSNumber)?.doubleValue {
                    return Date(timeIntervalSince1970: epoch > 10_000_000_000 ? epoch / 1000.0 : epoch)
                }
                if let dateStr = (entry["last_changed"] as? String) ?? (entry["last_updated"] as? String) {
                    return parseISODate(dateStr)
                }
                return nil
            }()
            if let timestamp {
                rawTimeline.append((max(start, timestamp), rawState))
            }
        }

        rawTimeline.sort { $0.date < $1.date }

        var points: [HAHistoryPoint] = []
        for item in rawTimeline {
            let normalized = item.state.replacingOccurrences(of: ",", with: ".")
            if let value = Double(normalized) {
                points.append(HAHistoryPoint(timestamp: item.date, value: value))
            }
        }

        if let lastPoint = points.last, end.timeIntervalSince(lastPoint.timestamp) > 60 {
            points.append(HAHistoryPoint(timestamp: end, value: lastPoint.value))
        }

        var segments: [HAStateHistorySegment] = []
        for idx in rawTimeline.indices {
            let current = rawTimeline[idx]
            let nextStart = (idx + 1 < rawTimeline.count) ? rawTimeline[idx + 1].date : end
            if nextStart > current.date {
                segments.append(HAStateHistorySegment(state: current.state, start: current.date, end: nextStart))
            }
        }

        return (points, segments)
    }

    nonisolated public static func parseHistory(data: Data) -> [HAHistoryPoint] {
        guard let outer = try? JSONSerialization.jsonObject(with: data) as? [[[String: Any]]] else {
            return []
        }

        return outer
            .flatMap { $0 }
            .compactMap { entry in
                guard let rawState = entry["state"] as? String,
                      let dateString = (entry["last_changed"] as? String) ?? (entry["last_updated"] as? String),
                      let timestamp = parseISODate(dateString),
                      let numeric = historyNumericValue(for: rawState) else {
                    return nil
                }
                return HAHistoryPoint(timestamp: timestamp, value: numeric)
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    nonisolated private static func historyNumericValue(for rawState: String) -> Double? {
        if let value = Double(rawState) { return value }
        switch rawState.lowercased() {
        case "on", "open", "playing", "home", "heat", "cool", "active", "detected":
            return 1
        case "off", "closed", "idle", "paused", "not_home", "inactive", "clear":
            return 0
        default:
            return nil
        }
    }

    nonisolated private static let isoFractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    nonisolated private static let isoStandardStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    nonisolated public static func parseISODate(_ string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let d = try? isoFractionalStyle.parse(trimmed) { return d }
        if let d = try? isoStandardStyle.parse(trimmed) { return d }

        // Handle local date-only ("2026-11-29") and timezone-naive local ISO strings ("2026-11-29T14:00:00") in TimeZone.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current

        if trimmed.count == 10, trimmed.contains("-") {
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.date(from: trimmed)
        }
        if trimmed.count >= 16,
           trimmed.contains("T"),
           !trimmed.hasSuffix("Z"),
           !trimmed.dropFirst(10).contains("+"),
           !trimmed.dropFirst(10).contains("-") {
            for pattern in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
                formatter.dateFormat = pattern
                if let parsed = formatter.date(from: trimmed) {
                    return parsed
                }
            }
        }
        return nil
    }
}
