import Foundation

/// Standard Home Assistant Lovelace & popular HACS card types, with `.custom` and `.unknown` fallbacks.
public enum LovelaceCardKind: Equatable, Hashable, Sendable {
    case tile
    case button
    case entity
    case entities
    case entityFilter
    case glance
    case heading
    case thermostat
    case light
    case humidifier
    case mediaControl
    case weatherForecast
    case picture
    case pictureEntity
    case pictureGlance
    case sensor
    case statistic
    case historyGraph
    case statisticsGraph
    case energyUsageGraph
    case gauge
    case area
    case grid
    case horizontalStack
    case verticalStack
    case conditional
    case markdown
    case alarmPanel
    case logbook
    case todoList
    case clock
    // Popular HACS cards
    case mushroomLight
    case mushroomEntity
    case mushroomTemplate
    case mushroomChips
    case mushroomClimate
    case mushroomCover
    case mushroomFan
    case mushroomMediaPlayer
    case mushroomTitle
    case miniGraph
    case buttonCard
    case betterThermostat
    case hourlyWeather
    case weatherChart
    case roomSummary
    case horizonCard
    case meteoAlarm
    case weatherRadar
    case custom(String)
    case unknown(String)

    public init(rawType: String) {
        let normalized = rawType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "tile": self = .tile
        case "button", "entity-button": self = .button
        case "entity": self = .entity
        case "entities": self = .entities
        case "entity-filter": self = .entityFilter
        case "glance": self = .glance
        case "heading": self = .heading
        case "thermostat": self = .thermostat
        case "light": self = .light
        case "humidifier": self = .humidifier
        case "media-control": self = .mediaControl
        case "weather-forecast": self = .weatherForecast
        case "picture": self = .picture
        case "picture-entity": self = .pictureEntity
        case "picture-glance", "picture-elements": self = .pictureGlance
        case "sensor": self = .sensor
        case "statistic": self = .statistic
        case "history-graph": self = .historyGraph
        case "statistics-graph": self = .statisticsGraph
        case "energy-usage-graph", "energy-distribution": self = .energyUsageGraph
        case "gauge": self = .gauge
        case "area": self = .area
        case "grid": self = .grid
        case "horizontal-stack": self = .horizontalStack
        case "vertical-stack": self = .verticalStack
        case "conditional": self = .conditional
        case "markdown": self = .markdown
        case "alarm-panel": self = .alarmPanel
        case "logbook": self = .logbook
        case "todo-list", "shopping-list": self = .todoList
        case "clock": self = .clock
        case "custom:mushroom-light-card": self = .mushroomLight
        case "custom:mushroom-entity-card", "custom:mushroom-Lock-card", "custom:mushroom-lock-card", "custom:mushroom-alarm-control-panel-card", "custom:mushroom-person-card", "custom:mushroom-select-card", "custom:mushroom-number-card":
            self = .mushroomEntity
        case "custom:mushroom-template-card": self = .mushroomTemplate
        case "custom:mushroom-chips-card": self = .mushroomChips
        case "custom:mushroom-climate-card": self = .mushroomClimate
        case "custom:mushroom-cover-card": self = .mushroomCover
        case "custom:mushroom-fan-card", "custom:mushroom-humidifier-card": self = .mushroomFan
        case "custom:mushroom-media-player-card": self = .mushroomMediaPlayer
        case "custom:mushroom-title-card": self = .mushroomTitle
        case "custom:mini-graph-card": self = .miniGraph
        case "custom:button-card": self = .buttonCard
        case "custom:better-thermostat-ui-card": self = .betterThermostat
        case "custom:hourly-weather": self = .hourlyWeather
        case "custom:weather-chart-card": self = .weatherChart
        case "custom:room-summary-card": self = .roomSummary
        case "custom:horizon-card": self = .horizonCard
        case "custom:meteoalarm-card": self = .meteoAlarm
        case "custom:weather-radar-card": self = .weatherRadar
        default:
            if normalized.hasPrefix("custom:") {
                self = .custom(String(normalized.dropFirst("custom:".count)))
            } else {
                self = .unknown(normalized)
            }
        }
    }

    /// Default column span inside a Home Assistant 12-column `sections` grid (`hui-grid-section.ts`),
    /// matching each card's `getGridOptions()` default in `home-assistant/frontend`.
    public var defaultSectionGridColumns: Int {
        switch self {
        case .tile, .button, .entity, .statistic, .clock, .gauge, .light,
             .mushroomLight, .mushroomEntity, .mushroomTemplate, .mushroomClimate,
             .mushroomCover, .mushroomFan, .buttonCard, .roomSummary:
            return 6
        case .heading, .mushroomTitle, .mushroomChips, .entities, .entityFilter,
             .glance, .thermostat, .betterThermostat, .humidifier, .mediaControl,
             .mushroomMediaPlayer, .weatherForecast, .hourlyWeather, .weatherChart,
             .picture, .pictureEntity, .pictureGlance, .sensor, .historyGraph,
             .statisticsGraph, .energyUsageGraph, .miniGraph, .area,
             .horizonCard, .meteoAlarm, .weatherRadar,
             .grid, .horizontalStack, .verticalStack, .conditional, .markdown,
             .alarmPanel, .logbook, .todoList, .custom, .unknown:
            return 12
        }
    }

    /// Estimated vertical card size units (`1 unit ≈ 50px`) for Home Assistant's `hui-masonry-view.ts`
    /// greedy column-balancing algorithm.
    public var estimatedMasonrySize: Int {
        switch self {
        case .heading, .mushroomTitle, .mushroomChips:
            return 1
        case .tile, .button, .mushroomEntity, .mushroomTemplate, .buttonCard:
            return 1
        case .entity, .statistic, .clock, .mushroomLight, .mushroomClimate, .mushroomCover, .mushroomFan, .meteoAlarm:
            return 2
        case .gauge, .light, .area, .roomSummary, .mediaControl, .mushroomMediaPlayer, .alarmPanel, .horizonCard:
            return 3
        case .sensor, .miniGraph, .weatherForecast, .hourlyWeather, .weatherChart, .glance, .markdown:
            return 4
        case .thermostat, .betterThermostat, .humidifier, .picture, .pictureEntity, .pictureGlance,
             .weatherRadar, .entities, .entityFilter, .historyGraph, .statisticsGraph, .energyUsageGraph, .logbook, .todoList:
            return 5
        case .grid, .horizontalStack, .verticalStack, .conditional, .custom, .unknown:
            return 3
        }
    }
}
