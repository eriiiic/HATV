import Foundation
import HATVModels
import Network
import Observation

/// Discovers Home Assistant servers on the local network using Bonjour (`_home-assistant._tcp`),
/// matching the automatic local discovery behavior of the official Home Assistant iOS app.
@MainActor
@Observable
public final class BonjourDiscoveryService {
    public private(set) var discoveredServers: [DiscoveredServer] = []
    public private(set) var isSearching = false

    private var browser: NWBrowser?
    private var resolutionConnections: [String: NWConnection] = [:]
    private var resolvedEndpointURLs: [String: URL] = [:]
    private let queue = DispatchQueue(label: "app.delattre.me.HATV.bonjour")

    public init() {}

    public func start() {
        stop()

        let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(
            type: "_home-assistant._tcp",
            domain: "local."
        )
        let parameters = NWParameters()
        parameters.includePeerToPeer = true

        let browser = NWBrowser(for: descriptor, using: parameters)
        self.browser = browser
        isSearching = true

        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, self.browser === browser else { return }
                switch state {
                case .ready:
                    self.isSearching = true
                case .failed, .cancelled:
                    self.isSearching = false
                default:
                    break
                }
            }
        }

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let servers = results.compactMap(Self.parseBrowseResult)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            Task { @MainActor [weak self] in
                guard let self, self.browser === browser else { return }
                self.discoveredServers = servers.map { item in
                    guard let cachedURL = self.resolvedEndpointURLs[item.id] else { return item }
                    return DiscoveredServer(
                        id: item.id,
                        name: item.name,
                        baseURL: cachedURL,
                        version: item.version,
                        uuid: item.uuid
                    )
                }
                for result in results where Self.needsEndpointResolution(result) {
                    self.resolveServiceEndpoint(result)
                }
            }
        }

        browser.start(queue: queue)
    }

    public func stop() {
        browser?.cancel()
        browser = nil
        for conn in resolutionConnections.values {
            conn.cancel()
        }
        resolutionConnections.removeAll()
        isSearching = false
    }

    nonisolated private static func needsEndpointResolution(_ result: NWBrowser.Result) -> Bool {
        if case .bonjour(let txtRecord) = result.metadata {
            for key in ["internal_url", "base_url", "external_url"] {
                if let entry = txtRecord.getEntry(for: key),
                   case .string(let value) = entry,
                   !value.isEmpty {
                    return false
                }
            }
        }
        return true
    }

    private func resolveServiceEndpoint(_ result: NWBrowser.Result) {
        guard case .service = result.endpoint,
              let baseServer = Self.parseBrowseResult(result) else { return }
        let serviceID = baseServer.id
        guard resolvedEndpointURLs[serviceID] == nil,
              resolutionConnections[serviceID] == nil else { return }

        let connection = NWConnection(to: result.endpoint, using: .tcp)
        resolutionConnections[serviceID] = connection
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                var resolvedURL: URL?
                if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                   case .hostPort(let host, let port) = remoteEndpoint {
                    let hostString = Self.cleanResolvedHost("\(host)")
                    resolvedURL = HAURLNormalizer.normalize("http://\(hostString):\(port.rawValue)")
                }
                connection.cancel()
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.resolutionConnections.removeValue(forKey: serviceID)
                    guard let resolvedURL else { return }
                    self.resolvedEndpointURLs[serviceID] = resolvedURL
                    if let idx = self.discoveredServers.firstIndex(where: { $0.id == serviceID }) {
                        let existing = self.discoveredServers[idx]
                        self.discoveredServers[idx] = DiscoveredServer(
                            id: existing.id,
                            name: existing.name,
                            baseURL: resolvedURL,
                            version: existing.version,
                            uuid: existing.uuid
                        )
                    }
                }
            case .failed, .cancelled:
                connection.cancel()
                Task { @MainActor [weak self] in
                    self?.resolutionConnections.removeValue(forKey: serviceID)
                }
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    nonisolated private static func cleanResolvedHost(_ rawHost: String) -> String {
        // Strip interface scope suffix like `%en0` on IPv4/mDNS hostnames
        let withoutScope = rawHost.split(separator: "%", maxSplits: 1).first.map(String.init) ?? rawHost
        if withoutScope.contains(":"), !withoutScope.hasPrefix("[") {
            return "[\(withoutScope)]"
        }
        return withoutScope
    }

    nonisolated public static func sanitizeMDNSHostLabel(_ raw: String) -> String {
        let folded = raw
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "[^a-z0-9-]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return folded.isEmpty ? "homeassistant" : folded
    }

    nonisolated private static func parseBrowseResult(_ result: NWBrowser.Result) -> DiscoveredServer? {
        var txtValues: [String: String] = [:]
        if case .bonjour(let txtRecord) = result.metadata {
            for key in ["base_url", "internal_url", "external_url", "location_name", "version", "uuid"] {
                if let entry = txtRecord.getEntry(for: key),
                   case .string(let value) = entry,
                   !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    txtValues[key] = value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }

        let serviceName: String
        if case .service(let name, _, _, _) = result.endpoint {
            serviceName = name
        } else {
            serviceName = "Home Assistant"
        }

        let sanitizedHost = sanitizeMDNSHostLabel(serviceName)
        let fallbackURL = sanitizedHost == "home-assistant"
            ? "http://homeassistant.local:8123"
            : "http://\(sanitizedHost).local:8123"

        let urlCandidate = txtValues["internal_url"]
            ?? txtValues["base_url"]
            ?? txtValues["external_url"]
            ?? fallbackURL

        guard let baseURL = HAURLNormalizer.normalize(urlCandidate) else {
            return nil
        }

        let displayName = txtValues["location_name"] ?? serviceName
        let id = txtValues["uuid"] ?? "mdns:\(serviceName)"

        return DiscoveredServer(
            id: id,
            name: displayName,
            baseURL: baseURL,
            version: txtValues["version"],
            uuid: txtValues["uuid"]
        )
    }
}
