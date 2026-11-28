import Foundation

/// Standard Home Assistant Lovelace card types, with `.custom` and `.unknown` fallbacks.
public enum LovelaceCardKind: Equatable, Hashable, Sendable {
    case tile
    case button
    case heading
    case entities
    case glance
    case thermostat
    case light
    case mediaControl
    case weatherForecast
    case pictureEntity
    case pictureGlance
    case sensor
    case gauge
    case area
    case grid
    case horizontalStack
    case verticalStack
    case conditional
    case markdown
    case alarmPanel
    case logbook
    case custom(String)
    case unknown(String)

    public init(rawType: String) {
        let normalized = rawType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "tile": self = .tile
        case "button": self = .button
        case "heading": self = .heading
        case "entities": self = .entities
        case "glance": self = .glance
        case "thermostat": self = .thermostat
        case "light": self = .light
        case "media-control": self = .mediaControl
        case "weather-forecast": self = .weatherForecast
        case "picture-entity": self = .pictureEntity
        case "picture-glance": self = .pictureGlance
        case "sensor": self = .sensor
        case "gauge": self = .gauge
        case "area": self = .area
        case "grid": self = .grid
        case "horizontal-stack": self = .horizontalStack
        case "vertical-stack": self = .verticalStack
        case "conditional": self = .conditional
        case "markdown": self = .markdown
        case "alarm-panel": self = .alarmPanel
        case "logbook": self = .logbook
        default:
            if normalized.hasPrefix("custom:") {
                self = .custom(String(normalized.dropFirst("custom:".count)))
            } else {
                self = .unknown(normalized)
            }
        }
    }

    public var isContainer: Bool {
        switch self {
        case .grid, .horizontalStack, .verticalStack, .conditional:
            return true
        default:
            return false
        }
    }

    /// Suggested horizontal span on a 4-column tvOS grid.
    public var preferredTVColumnSpan: Int {
        switch self {
        case .heading:
            return 4
        case .weatherForecast, .mediaControl, .entities, .glance, .thermostat, .sensor,
             .pictureEntity, .pictureGlance, .markdown, .logbook, .alarmPanel:
            return 2
        case .grid, .horizontalStack, .verticalStack:
            return 4
        case .tile, .button, .light, .gauge, .area, .conditional, .custom, .unknown:
            return 1
        }
    }
}
