import Foundation
import HATVModels

/// Typed representation of a Home Assistant Lovelace tap / hold / double-tap action,
/// including `confirmation:`, `assist`, and `target.area_id` / `target.device_id` routing.
public indirect enum LovelaceAction: Equatable, Hashable, Sendable {
    case toggle(entityID: String?)
    case moreInfo(entityID: String?)
    case navigate(path: String)
    case performAction(
        service: String,
        targetEntityIDs: [String],
        targetAreaIDs: [String] = [],
        targetDeviceIDs: [String] = [],
        data: HAJSONObject
    )
    case assist(pipelineID: String?, startListening: Bool)
    case openURL(URL)
    case confirmed(action: LovelaceAction, text: String?)
    case none
    case unknown(String)

    public init?(raw: HAJSONObject, defaultEntityID: String? = nil) {
        guard let actionName = raw["action"]?.stringValue?.lowercased() else {
            return nil
        }

        let baseAction: LovelaceAction
        switch actionName {
        case "toggle":
            let entity = raw["entity"]?.stringValue ?? defaultEntityID
            baseAction = .toggle(entityID: entity)

        case "more-info":
            let entity = raw["entity"]?.stringValue ?? defaultEntityID
            baseAction = .moreInfo(entityID: entity)

        case "navigate":
            let path = raw["navigation_path"]?.stringValue ?? raw["path"]?.stringValue ?? ""
            baseAction = .navigate(path: path)

        case "perform-action", "call-service":
            let service = raw["perform_action"]?.stringValue ?? raw["service"]?.stringValue ?? ""
            var targetIDs: [String] = []
            var areaIDs: [String] = []
            var deviceIDs: [String] = []

            let extractIDs: (HAJSONValue?) -> [String] = { value in
                if let single = value?.stringValue, !single.isEmpty {
                    return [single]
                }
                if let array = value?.arrayValue {
                    return array.compactMap(\.stringValue).filter { !$0.isEmpty }
                }
                return []
            }

            if let targetObj = raw["target"]?.objectValue {
                targetIDs.append(contentsOf: extractIDs(targetObj["entity_id"]))
                areaIDs.append(contentsOf: extractIDs(targetObj["area_id"]))
                deviceIDs.append(contentsOf: extractIDs(targetObj["device_id"]))
            }

            var data = raw["data"]?.objectValue ?? raw["service_data"]?.objectValue ?? [:]
            if targetIDs.isEmpty {
                let dataEntities = extractIDs(data["entity_id"])
                if !dataEntities.isEmpty {
                    targetIDs.append(contentsOf: dataEntities)
                    data.removeValue(forKey: "entity_id")
                } else if areaIDs.isEmpty, deviceIDs.isEmpty, let defaultEntityID {
                    targetIDs.append(defaultEntityID)
                }
            }
            if areaIDs.isEmpty {
                let dataAreas = extractIDs(data["area_id"])
                if !dataAreas.isEmpty {
                    areaIDs.append(contentsOf: dataAreas)
                    data.removeValue(forKey: "area_id")
                }
            }
            if deviceIDs.isEmpty {
                let dataDevices = extractIDs(data["device_id"])
                if !dataDevices.isEmpty {
                    deviceIDs.append(contentsOf: dataDevices)
                    data.removeValue(forKey: "device_id")
                }
            }

            baseAction = .performAction(
                service: service,
                targetEntityIDs: targetIDs,
                targetAreaIDs: areaIDs,
                targetDeviceIDs: deviceIDs,
                data: data
            )

        case "assist":
            let pipelineID = raw["pipeline_id"]?.stringValue
            let startListening = raw["start_listening"]?.boolValue ?? false
            baseAction = .assist(pipelineID: pipelineID, startListening: startListening)

        case "url":
            if let rawURL = raw["url_path"]?.stringValue, let url = URL(string: rawURL) {
                baseAction = .openURL(url)
            } else {
                baseAction = .none
            }

        case "none":
            baseAction = .none

        default:
            baseAction = .unknown(actionName)
        }

        if let confBool = raw["confirmation"]?.boolValue {
            if confBool, baseAction != .none {
                self = .confirmed(action: baseAction, text: nil)
            } else {
                self = baseAction
            }
        } else if let confObj = raw["confirmation"]?.objectValue, baseAction != .none {
            self = .confirmed(action: baseAction, text: confObj["text"]?.stringValue)
        } else {
            self = baseAction
        }
    }
}
