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
            Task { @MainActor in
                switch state {
                case .ready:
                    self?.isSearching = true
                case .failed, .cancelled:
                    self?.isSearching = false
                default:
                    break
                }
            }
        }

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let servers = results.compactMap(Self.parseBrowseResult)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            Task { @MainActor in
                self?.discoveredServers = servers
            }
        }

        browser.start(queue: queue)
    }

    public func stop() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    nonisolated private static func parseBrowseResult(_ result: NWBrowser.Result) -> DiscoveredServer? {
        var txtValues: [String: String] = [:]
        if case .bonjour(let txtRecord) = result.metadata {
            for key in ["base_url", "internal_url", "external_url", "location_name", "version", "uuid"] {
                if let entry = txtRecord.getEntry(for: key),
                   case .string(let value) = entry {
                    txtValues[key] = value
                }
            }
        }

        let serviceName: String
        if case .service(let name, _, _, _) = result.endpoint {
            serviceName = name
        } else {
            serviceName = "Home Assistant"
        }

        let urlCandidate = txtValues["internal_url"]
            ?? txtValues["base_url"]
            ?? txtValues["external_url"]
            ?? "http://\(serviceName).local:8123"

        guard let baseURL = HAURLNormalizer.normalize(urlCandidate) else {
            return nil
        }

        let displayName = txtValues["location_name"]?.isEmpty == false
            ? txtValues["location_name"]!
            : serviceName
        let id = txtValues["uuid"] ?? baseURL.absoluteString

        return DiscoveredServer(
            id: id,
            name: displayName,
            baseURL: baseURL,
            version: txtValues["version"],
            uuid: txtValues["uuid"]
        )
    }
}
