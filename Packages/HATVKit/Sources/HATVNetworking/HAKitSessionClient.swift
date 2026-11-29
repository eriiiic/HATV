import Foundation
@preconcurrency import HAKit
import HATVModels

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
            let mapped = Self.convertEntities(cached.all)
            self?.onEntitiesUpdated?(mapped)
        }
    }

    public func reconnect() {
        connection?.connect()
    }

    public func disconnect() {
        statesToken?.cancel()
        statesToken = nil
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
            self?.updateStatus(mapped)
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

    public func callService(
        domain: String,
        service: String,
        entityIDs: [String] = [],
        data serviceData: HAJSONObject = [:]
    ) async throws {
        var payload: [String: Any] = [
            "domain": domain,
            "service": service,
        ]
        if !entityIDs.isEmpty {
            payload["target"] = ["entity_id": entityIDs]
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

    public func fetchSnapshotData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        if let token = currentToken, url.query?.contains("authSig=") != true {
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
        periodOverride: String? = nil,
        preferChange: Bool = false
    ) async throws -> [String: [HAHistoryPoint]] {
        guard !statisticIDs.isEmpty else { return [:] }
        let end = Date()
        let start = end.addingTimeInterval(-Double(max(1, hours)) * 3600)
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
            let points: [HAHistoryPoint] = buckets.compactMap { bucket in
                let ts: Date? = {
                    if let millis = (bucket["start"] as? NSNumber)?.doubleValue {
                        return Date(timeIntervalSince1970: millis > 10_000_000_000 ? millis / 1000.0 : millis)
                    }
                    if let str = bucket["start"] as? String {
                        return Self.parseISODate(str)
                    }
                    return nil
                }()
                let value: Double? = if preferChange {
                    (bucket["change"] as? NSNumber)?.doubleValue
                        ?? (bucket["sum"] as? NSNumber)?.doubleValue
                        ?? (bucket["state"] as? NSNumber)?.doubleValue
                        ?? (bucket["mean"] as? NSNumber)?.doubleValue
                } else {
                    (bucket["mean"] as? NSNumber)?.doubleValue
                        ?? (bucket["change"] as? NSNumber)?.doubleValue
                        ?? (bucket["state"] as? NSNumber)?.doubleValue
                        ?? (bucket["sum"] as? NSNumber)?.doubleValue
                }
                guard let ts, let value else { return nil }
                return HAHistoryPoint(timestamp: ts, value: value)
            }
            if !points.isEmpty {
                output[id] = points
            }
        }
        return output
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

        for source in sources {
            let type = (source["type"] as? String)?.lowercased() ?? ""
            switch type {
            case "grid":
                if let statIn = source["stat_energy_from"] as? String {
                    gridIn.append(statIn)
                }
                if let statOut = source["stat_energy_to"] as? String {
                    gridOut.append(statOut)
                }
                if let flowsFrom = source["flow_from"] as? [[String: Any]] {
                    gridIn.append(contentsOf: flowsFrom.compactMap { $0["stat_energy_from"] as? String })
                }
                if let flowsTo = source["flow_to"] as? [[String: Any]] {
                    gridOut.append(contentsOf: flowsTo.compactMap { $0["stat_energy_to"] as? String })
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
                }
            case "water":
                if let statWater = source["stat_energy_from"] as? String {
                    water.append(statWater)
                }
            default:
                break
            }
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
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let rawArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        let dayFormatter = DateFormatter()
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

    /// Evaluates a Jinja2 template on Home Assistant via `HAKit`'s `HATypedSubscription.renderTemplate`.
    public func renderTemplate(_ template: String) async throws -> String {
        guard let connection else { throw HAKitSessionError.notConnected }
        return try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            connection.subscribe(
                to: .renderTemplate(template),
                initiated: { result in
                    if case .failure(let error) = result, !resumed {
                        resumed = true
                        continuation.resume(throwing: error)
                    }
                },
                handler: { token, event in
                    token.cancel()
                    guard !resumed else { return }
                    resumed = true
                    continuation.resume(returning: String(describing: event.result))
                }
            )
        }
    }

    public func fetchWeatherForecast(entityID: String, type: String = "daily") async throws -> [HAWeatherForecastEntry] {
        guard let baseURL, let token = currentToken else {
            throw HAKitSessionError.notConnected
        }
        let url = HAURLNormalizer.resolve(path: "/api/services/weather/get_forecasts?return_response", relativeTo: baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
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

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let serviceResponse = root["service_response"] as? [String: Any],
              let entityPayload = serviceResponse[entityID] as? [String: Any],
              let forecastArray = entityPayload["forecast"] as? [[String: Any]] else {
            return []
        }

        return forecastArray.compactMap { item in
            guard let dateString = item["datetime"] as? String,
                  let date = Self.parseISODate(dateString) else {
                return nil
            }
            return HAWeatherForecastEntry(
                datetime: date,
                condition: item["condition"] as? String,
                temperature: (item["temperature"] as? NSNumber)?.doubleValue,
                lowTemperature: (item["templow"] as? NSNumber)?.doubleValue,
                precipitationProbability: (item["precipitation_probability"] as? NSNumber)?.intValue,
                windSpeed: (item["wind_speed"] as? NSNumber)?.doubleValue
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
        conversationID: String? = nil
    ) async throws -> (speech: String, conversationID: String?) {
        guard let connection else { throw HAKitSessionError.notConnected }

        var payload: [String: Any] = [
            "start_stage": "intent",
            "end_stage": "intent",
            "input": ["text": text],
        ]
        if let pipelineID {
            payload["pipeline"] = pipelineID
        }
        if let conversationID {
            payload["conversation_id"] = conversationID
        }

        let request = HARequest(type: .webSocket("assist_pipeline/run"), data: payload, shouldRetry: false)

        return try await withCheckedThrowingContinuation { continuation in
            var didResume = false
            var speechResult = "Done."
            var returnedConversationID = conversationID

            connection.subscribe(
                to: request,
                initiated: { result in
                    if case .failure(let error) = result, !didResume {
                        didResume = true
                        continuation.resume(throwing: error)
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
                        if let convID = intentOutput["conversation_id"] as? String {
                            returnedConversationID = convID
                        }
                        if let response = intentOutput["response"] as? [String: Any],
                           let speech = response["speech"] as? [String: Any],
                           let plain = speech["plain"] as? [String: Any],
                           let plainSpeech = plain["speech"] as? String {
                            speechResult = plainSpeech
                        }
                    } else if eventType == "error",
                              let eventData = event["data"] as? [String: Any] {
                        let message = eventData["message"] as? String ?? "Assist pipeline error."
                        token.cancel()
                        if !didResume {
                            didResume = true
                            continuation.resume(throwing: HAKitSessionError.serverError(message))
                        }
                    } else if eventType == "run-end" {
                        token.cancel()
                        if !didResume {
                            didResume = true
                            continuation.resume(returning: (speechResult, returnedConversationID))
                        }
                    }
                }
            )
        }
    }

    // MARK: - Helpers

    private func send(_ request: HARequest) async throws -> HAData {
        guard let connection else { throw HAKitSessionError.notConnected }
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(request) { result in
                switch result {
                case .success(let data):
                    continuation.resume(returning: data)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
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

    nonisolated private static func convertEntities(_ entities: Set<HAEntity>) -> [String: HAEntitySnapshot] {
        var result: [String: HAEntitySnapshot] = [:]
        result.reserveCapacity(entities.count)
        for entity in entities {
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

        // Extend steady numeric sensor reading to `end` so a constant sensor still renders a clear 24h line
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

    nonisolated private static func parseISODate(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) { return date }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }
}
