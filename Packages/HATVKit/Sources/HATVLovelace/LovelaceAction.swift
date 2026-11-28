import Foundation
import HATVModels

/// Typed representation of a Home Assistant Lovelace tap / hold action.
public enum LovelaceAction: Equatable, Hashable, Sendable {
    case toggle(entityID: String?)
    case moreInfo(entityID: String?)
    case navigate(path: String)
    case performAction(service: String, targetEntityIDs: [String], data: HAJSONObject)
    case openURL(URL)
    case none
    case unknown(String)

    public init?(raw: HAJSONObject, defaultEntityID: String? = nil) {
        guard let actionName = raw["action"]?.stringValue?.lowercased() else {
            return nil
        }

        switch actionName {
        case "toggle":
            let entity = raw["entity"]?.stringValue ?? defaultEntityID
            self = .toggle(entityID: entity)
        case "more-info":
            let entity = raw["entity"]?.stringValue ?? defaultEntityID
            self = .moreInfo(entityID: entity)
        case "navigate":
            let path = raw["navigation_path"]?.stringValue ?? raw["path"]?.stringValue ?? ""
            self = .navigate(path: path)
        case "perform-action", "call-service":
            let service = raw["perform_action"]?.stringValue ?? raw["service"]?.stringValue ?? ""
            var targetIDs: [String] = []
            if let targetObj = raw["target"]?.objectValue {
                if let single = targetObj["entity_id"]?.stringValue {
                    targetIDs.append(single)
                } else if let array = targetObj["entity_id"]?.arrayValue {
                    targetIDs.append(contentsOf: array.compactMap(\.stringValue))
                }
            }
            var data = raw["data"]?.objectValue ?? raw["service_data"]?.objectValue ?? [:]
            if targetIDs.isEmpty, let single = data["entity_id"]?.stringValue {
                targetIDs.append(single)
                data.removeValue(forKey: "entity_id")
            } else if targetIDs.isEmpty, let defaultEntityID {
                targetIDs.append(defaultEntityID)
            }
            self = .performAction(service: service, targetEntityIDs: targetIDs, data: data)
        case "url":
            if let rawURL = raw["url_path"]?.stringValue, let url = URL(string: rawURL) {
                self = .openURL(url)
            } else {
                self = .none
            }
        case "none":
            self = .none
        default:
            self = .unknown(actionName)
        }
    }
}
