import Foundation

/// Comprehensive Home Assistant Lovelace & HACS Mushroom/community card types, with `.custom` and `.unknown` fallbacks.
public enum LovelaceCardKind: Equatable, Hashable, Sendable {
    // Core Native Home Assistant Cards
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
    case clockWeather
    case windrose
    case picture
    case pictureEntity
    case pictureGlance
    case sensor
    case statistic
    case historyGraph
    case statisticsGraph
    case gauge
    case area
    case grid
    case horizontalStack
    case verticalStack
    case conditional
    case markdown
    case webpage
    case alarmPanel
    case logbook
    case todoList
    case calendar
    case map
    case plantStatus
    case clock
    case emptyState

    // Native Home Assistant Energy Cards (`hui-energy-*`)
    case energyDistribution
    case energyUsageGraph
    case energySolarGraph
    case energyGasGraph
    case energyWaterGraph
    case energyDevicesGraph
    case energySourcesTable
    case energyGauge
    case energyDateSelection

    // Complete HACS Mushroom Suite (`piitaya/lovelace-mushroom` — all 16 cards)
    case mushroomEntity
    case mushroomLight
    case mushroomFan
    case mushroomCover
    case mushroomClimate
    case mushroomMediaPlayer
    case mushroomLock
    case mushroomAlarmPanel
    case mushroomPerson
    case mushroomHumidifier
    case mushroomNumber
    case mushroomSelect
    case mushroomVacuum
    case mushroomUpdate
    case mushroomTemplate
    case mushroomChips
    case mushroomTitle

    // Popular HACS Community & Add-on Cards
    case advancedCamera
    case miniGraph
    case apexCharts
    case barCard
    case buttonCard
    case bubbleCard
    case stackInCard
    case layoutWrapper
    case betterThermostat
    case hourlyWeather
    case weatherChart
    case roomSummary
    case horizonCard
    case meteoAlarm
    case weatherRadar
    case washDataHero
    case hueLikeLight
    case lightningCard
    case powerFlowPlus
    case miniMediaPlayer
    case vacuumCard
    case timerBar
    case autoEntities
    case batteryState
    case trashCard
    case sunMoonCard

    case custom(String)
    case unknown(String)

    public init(rawType: String) {
        let normalized = rawType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "tile": self = .tile
        case "button", "entity-button": self = .button
        case "entity": self = .entity
        case "entities": self = .entities
        case "custom:auto-entities": self = .autoEntities
        case "entity-filter": self = .entityFilter
        case "glance": self = .glance
        case "heading": self = .heading
        case "thermostat": self = .thermostat
        case "light": self = .light
        case "humidifier": self = .humidifier
        case "media-control": self = .mediaControl
        case "custom:mini-media-player", "custom:maxi-media-player", "custom:sonos-card":
            self = .miniMediaPlayer
        case "weather-forecast": self = .weatherForecast
        case "picture": self = .picture
        case "picture-entity": self = .pictureEntity
        case "picture-glance", "picture-elements": self = .pictureGlance
        case "sensor": self = .sensor
        case "statistic": self = .statistic
        case "history-graph": self = .historyGraph
        case "statistics-graph": self = .statisticsGraph
        case "gauge": self = .gauge
        case "area": self = .area
        case "grid": self = .grid
        case "horizontal-stack": self = .horizontalStack
        case "vertical-stack": self = .verticalStack
        case "conditional", "state-switch", "custom:state-switch": self = .conditional
        case "markdown": self = .markdown
        case "webpage", "iframe": self = .webpage
        case "alarm-panel": self = .alarmPanel
        case "logbook": self = .logbook
        case "todo-list", "shopping-list": self = .todoList
        case "calendar", "custom:atomic-calendar-revive": self = .calendar
        case "custom:trash-card", "custom:garbage-collection-card": self = .trashCard
        case "map": self = .map
        case "plant-status": self = .plantStatus
        case "clock": self = .clock
        case "empty-state", "starting": self = .emptyState

        // Energy & Live Power Flow cards
        case "energy-distribution":
            self = .energyDistribution
        case "custom:power-flow-card-plus", "custom:energy-flow-card-plus", "custom:power-flow-card":
            self = .powerFlowPlus
        case "energy-usage-graph":
            self = .energyUsageGraph
        case "energy-solar-graph":
            self = .energySolarGraph
        case "energy-gas-graph":
            self = .energyGasGraph
        case "energy-water-graph":
            self = .energyWaterGraph
        case "energy-devices-graph", "energy-devices-detail-graph":
            self = .energyDevicesGraph
        case "energy-sources-table", "energy-compare":
            self = .energySourcesTable
        case "energy-solar-consumed-gauge", "energy-grid-neutrality-gauge", "energy-self-sufficiency-gauge", "energy-carbon-consumed-gauge":
            self = .energyGauge
        case "energy-date-selection":
            self = .energyDateSelection

        // Mushroom suite (all 16 cards)
        case "custom:mushroom-entity-card": self = .mushroomEntity
        case "custom:mushroom-light-card": self = .mushroomLight
        case "custom:mushroom-fan-card": self = .mushroomFan
        case "custom:mushroom-cover-card": self = .mushroomCover
        case "custom:mushroom-climate-card": self = .mushroomClimate
        case "custom:mushroom-media-player-card": self = .mushroomMediaPlayer
        case "custom:mushroom-lock-card": self = .mushroomLock
        case "custom:mushroom-alarm-control-panel-card": self = .mushroomAlarmPanel
        case "custom:mushroom-person-card": self = .mushroomPerson
        case "custom:mushroom-humidifier-card": self = .mushroomHumidifier
        case "custom:mushroom-number-card": self = .mushroomNumber
        case "custom:mushroom-select-card": self = .mushroomSelect
        case "custom:mushroom-vacuum-card": self = .mushroomVacuum
        case "custom:mushroom-update-card": self = .mushroomUpdate
        case "custom:mushroom-template-card": self = .mushroomTemplate
        case "custom:mushroom-chips-card": self = .mushroomChips
        case "custom:mushroom-title-card": self = .mushroomTitle

        // Advanced Camera Card (formerly Frigate Card) & WebRTC camera cards
        case "custom:advanced-camera-card", "custom:frigate-card", "custom:webrtc-camera", "custom:camera-card":
            self = .advancedCamera

        // HACS Weather & Wind cards
        case "custom:clock-weather-card", "custom:meteofrance-weather-card", "custom:pirate-weather-card",
             "custom:platinum-weather-card", "custom:simple-weather-card", "custom:animated-weather-card",
             "custom:weather-card", "custom:bom-weather-card":
            self = .clockWeather
        case "custom:windrose-card", "custom:compass-card":
            self = .windrose
        case "custom:hourly-weather":
            self = .hourlyWeather
        case "custom:weather-chart-card":
            self = .weatherChart
        case "custom:horizon-card":
            self = .horizonCard
        case "custom:sun-card", "custom:moon-card", "custom:lunar-phase-card":
            self = .sunMoonCard
        case "custom:meteoalarm-card":
            self = .meteoAlarm
        case "custom:weather-radar-card", "custom:windy-card":
            self = .weatherRadar
        case "custom:blitzortung-lightning-card":
            self = .lightningCard

        // HACS Graph, Layout & Utility cards
        case "custom:mini-graph-card": self = .miniGraph
        case "custom:apexcharts-card", "custom:plotly-graph": self = .apexCharts
        case "custom:bar-card": self = .barCard
        case "custom:button-card": self = .buttonCard
        case "custom:bubble-card": self = .bubbleCard
        case "custom:stack-in-card", "custom:vertical-stack-in-card":
            self = .stackInCard
        case "custom:layout-card", "custom:mod-card":
            self = .layoutWrapper
        case "custom:better-thermostat-ui-card", "custom:simple-thermostat":
            self = .betterThermostat
        case "custom:room-summary-card":
            self = .roomSummary
        case "custom:ha-washdata-hero-card":
            self = .washDataHero
        case "custom:hue-like-light-card":
            self = .hueLikeLight
        case "custom:vacuum-card", "custom:xiaomi-vacuum-map-card":
            self = .vacuumCard
        case "custom:timer-bar-card":
            self = .timerBar
        case "custom:battery-state-card":
            self = .batteryState

        default:
            if normalized.hasPrefix("custom:") {
                self = .custom(String(normalized.dropFirst("custom:".count)))
            } else {
                self = .unknown(normalized)
            }
        }
    }

    /// Default column span inside a Home Assistant 12-column `sections` grid (`hui-grid-section.ts`).
    public var defaultSectionGridColumns: Int {
        switch self {
        case .tile, .button, .entity, .statistic, .clock, .gauge, .energyGauge,
             .mushroomEntity, .mushroomLight, .mushroomFan, .mushroomCover,
             .mushroomLock, .mushroomPerson, .mushroomHumidifier,
             .mushroomNumber, .mushroomSelect, .mushroomVacuum, .mushroomUpdate,
             .mushroomTemplate, .buttonCard, .bubbleCard, .barCard, .roomSummary, .windrose,
             .lightningCard, .timerBar, .sunMoonCard:
            return 6
        default:
            return 12
        }
    }

    /// Estimated vertical card size units (`1 unit ≈ 50px`) for Home Assistant's `hui-masonry-view.ts`.
    public var estimatedMasonrySize: Int {
        switch self {
        case .heading, .mushroomTitle, .mushroomChips, .energyDateSelection:
            return 1
        case .tile, .button, .mushroomEntity, .mushroomPerson, .mushroomUpdate, .mushroomTemplate, .buttonCard, .bubbleCard, .barCard, .timerBar:
            return 1
        case .entity, .statistic, .clock, .mushroomLight, .mushroomClimate, .mushroomCover, .mushroomFan,
             .mushroomLock, .mushroomAlarmPanel, .mushroomHumidifier, .mushroomNumber, .mushroomSelect, .mushroomVacuum, .meteoAlarm,
             .lightningCard:
            return 2
        case .gauge, .energyGauge, .light, .humidifier, .area, .roomSummary, .mediaControl, .mushroomMediaPlayer, .miniMediaPlayer,
             .alarmPanel, .horizonCard, .sunMoonCard, .plantStatus, .windrose, .webpage,
             .washDataHero, .hueLikeLight, .vacuumCard, .trashCard:
            return 3
        case .sensor, .miniGraph, .apexCharts, .weatherForecast, .clockWeather, .hourlyWeather, .weatherChart, .glance, .markdown, .calendar,
             .batteryState, .autoEntities:
            return 4
        case .thermostat, .betterThermostat, .picture, .pictureEntity, .pictureGlance, .advancedCamera, .weatherRadar,
             .entities, .entityFilter, .historyGraph, .statisticsGraph, .energyDistribution, .powerFlowPlus,
             .energyUsageGraph, .energySolarGraph, .energyGasGraph, .energyWaterGraph,
             .energyDevicesGraph, .energySourcesTable, .logbook, .todoList, .map:
            return 5
        case .grid, .horizontalStack, .verticalStack, .stackInCard, .layoutWrapper, .conditional, .emptyState, .custom, .unknown:
            return 3
        }
    }
}
