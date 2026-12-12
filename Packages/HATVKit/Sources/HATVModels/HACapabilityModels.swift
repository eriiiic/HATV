import Foundation

public struct HAHistoryPoint: Identifiable, Equatable, Hashable, Sendable {
    public let timestamp: Date
    public let value: Double

    public var id: Date { timestamp }

    public init(timestamp: Date, value: Double) {
        self.timestamp = timestamp
        self.value = value
    }
}

public struct HAStateHistorySegment: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let state: String
    public let start: Date
    public let end: Date

    public init(state: String, start: Date, end: Date) {
        self.state = state
        self.start = start
        self.end = end
        self.id = "\(state)-\(start.timeIntervalSince1970)-\(end.timeIntervalSince1970)"
    }
}

public struct HAWeatherForecastEntry: Identifiable, Equatable, Hashable, Sendable {
    public let datetime: Date
    public let condition: String?
    public let temperature: Double?
    public let lowTemperature: Double?
    public let precipitation: Double?
    public let precipitationProbability: Int?
    public let windSpeed: Double?
    public let windBearing: Double?
    public let isDaytime: Bool?

    public var id: String {
        "\(datetime.timeIntervalSince1970)-\(isDaytime.map { $0 ? "d" : "n" } ?? "a")"
    }

    public init(
        datetime: Date,
        condition: String? = nil,
        temperature: Double? = nil,
        lowTemperature: Double? = nil,
        precipitation: Double? = nil,
        precipitationProbability: Int? = nil,
        windSpeed: Double? = nil,
        windBearing: Double? = nil,
        isDaytime: Bool? = nil
    ) {
        self.datetime = datetime
        self.condition = condition
        self.temperature = temperature
        self.lowTemperature = lowTemperature
        self.precipitation = precipitation
        self.precipitationProbability = precipitationProbability
        self.windSpeed = windSpeed
        self.windBearing = windBearing
        self.isDaytime = isDaytime
    }
}

/// Installed Home Assistant frontend theme parsed from WebSocket `frontend/get_themes`.
public struct HAServerTheme: Identifiable, Equatable, Hashable, Sendable {
    public let name: String
    public let primaryColor: String?
    public let accentColor: String?
    public let primaryBackgroundColor: String?
    public let cardBackgroundColor: String?
    public let cardBorderRadius: Double?
    public let lovelaceBackground: String?

    public var id: String { name }

    public init(
        name: String,
        primaryColor: String? = nil,
        accentColor: String? = nil,
        primaryBackgroundColor: String? = nil,
        cardBackgroundColor: String? = nil,
        cardBorderRadius: Double? = nil,
        lovelaceBackground: String? = nil
    ) {
        self.name = name
        self.primaryColor = primaryColor
        self.accentColor = accentColor
        self.primaryBackgroundColor = primaryBackgroundColor
        self.cardBackgroundColor = cardBackgroundColor
        self.cardBorderRadius = cardBorderRadius
        self.lovelaceBackground = lovelaceBackground
    }
}

public struct HAThemesCatalog: Equatable, Sendable {
    public let defaultTheme: String
    public let defaultDarkTheme: String?
    public let userSelectedTheme: String?
    public let themes: [HAServerTheme]

    public init(
        defaultTheme: String = "default",
        defaultDarkTheme: String? = nil,
        userSelectedTheme: String? = nil,
        themes: [HAServerTheme] = []
    ) {
        self.defaultTheme = defaultTheme
        self.defaultDarkTheme = defaultDarkTheme
        self.userSelectedTheme = userSelectedTheme
        self.themes = themes
    }

    public func theme(named name: String?) -> HAServerTheme? {
        guard let name, !name.isEmpty, name.lowercased() != "default" else { return nil }
        return themes.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    public var activeDefaultTheme: HAServerTheme? {
        theme(named: userSelectedTheme) ?? theme(named: defaultDarkTheme) ?? theme(named: defaultTheme)
    }
}

public struct HALogbookEntry: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let when: Date
    public let name: String
    public let message: String?
    public let state: String?
    public let entityID: String?

    public init(
        id: String? = nil,
        when: Date,
        name: String,
        message: String? = nil,
        state: String? = nil,
        entityID: String? = nil
    ) {
        self.when = when
        self.name = name
        self.message = message
        self.state = state
        self.entityID = entityID
        self.id = id ?? "\(entityID ?? name)-\(when.timeIntervalSince1970)"
    }
}

public struct HATodoItem: Identifiable, Equatable, Hashable, Sendable {
    public let uid: String
    public let summary: String
    public let isCompleted: Bool

    public var id: String { uid }

    public init(uid: String, summary: String, isCompleted: Bool) {
        self.uid = uid
        self.summary = summary
        self.isCompleted = isCompleted
    }
}

public struct HACalendarEvent: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let summary: String
    public let start: Date
    public let end: Date
    public let location: String?
    public let isAllDay: Bool

    public init(
        id: String? = nil,
        summary: String,
        start: Date,
        end: Date,
        location: String? = nil,
        isAllDay: Bool = false
    ) {
        self.summary = summary
        self.start = start
        self.end = end
        self.location = location
        self.isAllDay = isAllDay
        self.id = id ?? "\(summary)-\(start.timeIntervalSince1970)"
    }
}

public struct HAEnergyDeviceSource: Identifiable, Equatable, Hashable, Sendable {
    public let statConsumption: String
    public let name: String?

    public var id: String { statConsumption }

    public init(statConsumption: String, name: String? = nil) {
        self.statConsumption = statConsumption
        self.name = name
    }
}

public struct HAEnergyPrefs: Equatable, Hashable, Sendable {
    public let gridConsumptionIDs: [String]
    public let gridReturnIDs: [String]
    public let solarIDs: [String]
    public let batteryFromIDs: [String]
    public let batteryToIDs: [String]
    public let gasIDs: [String]
    public let waterIDs: [String]
    public let gridCostIDs: [String]
    public let gridCompensationIDs: [String]
    public let gasCostIDs: [String]
    public let waterCostIDs: [String]
    public let energyPriceEntityIDs: [String: String]
    public let staticEnergyPrices: [String: Double]
    public let co2SignalEntityID: String?
    public let deviceConsumption: [HAEnergyDeviceSource]

    public init(
        gridConsumptionIDs: [String] = [],
        gridReturnIDs: [String] = [],
        solarIDs: [String] = [],
        batteryFromIDs: [String] = [],
        batteryToIDs: [String] = [],
        gasIDs: [String] = [],
        waterIDs: [String] = [],
        gridCostIDs: [String] = [],
        gridCompensationIDs: [String] = [],
        gasCostIDs: [String] = [],
        waterCostIDs: [String] = [],
        energyPriceEntityIDs: [String: String] = [:],
        staticEnergyPrices: [String: Double] = [:],
        co2SignalEntityID: String? = nil,
        deviceConsumption: [HAEnergyDeviceSource] = []
    ) {
        self.gridConsumptionIDs = gridConsumptionIDs
        self.gridReturnIDs = gridReturnIDs
        self.solarIDs = solarIDs
        self.batteryFromIDs = batteryFromIDs
        self.batteryToIDs = batteryToIDs
        self.gasIDs = gasIDs
        self.waterIDs = waterIDs
        self.gridCostIDs = gridCostIDs
        self.gridCompensationIDs = gridCompensationIDs
        self.gasCostIDs = gasCostIDs
        self.waterCostIDs = waterCostIDs
        self.energyPriceEntityIDs = energyPriceEntityIDs
        self.staticEnergyPrices = staticEnergyPrices
        self.co2SignalEntityID = co2SignalEntityID
        self.deviceConsumption = deviceConsumption
    }

    public var allStatisticIDs: [String] {
        let combined = gridConsumptionIDs
            + gridReturnIDs
            + solarIDs
            + batteryFromIDs
            + batteryToIDs
            + gasIDs
            + waterIDs
            + gridCostIDs
            + gridCompensationIDs
            + gasCostIDs
            + waterCostIDs
            + (co2SignalEntityID.map { [$0] } ?? [])
            + deviceConsumption.map(\.statConsumption)
        return Array(Set(combined)).sorted()
    }
}

/// Dashboard rendering styles: faithful Home Assistant Lovelace layout vs Apple TV curated smart-home tiles.
public enum DashboardRenderStyle: Equatable, Hashable, Codable, Sendable {
    case haFaithful
    case tvCurated
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue {
        case "haFaithful": self = .haFaithful
        case "tvCurated": self = .tvCurated
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .haFaithful: return "haFaithful"
        case .tvCurated: return "tvCurated"
        case .unknown(let raw): return raw
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: (try? container.decode(String.self)) ?? "haFaithful")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .haFaithful: return "HA Faithful Layout"
        case .tvCurated: return "TV Native Layout"
        case .unknown: return "HA Faithful Layout"
        }
    }
}

/// Background presets including Home Assistant's authentic `#111111` + Lovelace view wallpaper,
/// OLED pitch black, and curated living-room ambient backdrops.
public enum HATVBackgroundPreset: Equatable, Hashable, Codable, CaseIterable, Sendable {
    case haDefault
    case midnightCyan
    case oledBlack
    case mountainHearth
    case northernAurora
    case alpineTwilight
    case sunsetHorizon
    case forestMist
    case frostedGraphite
    case unknown(String)

    public static let allCases: [HATVBackgroundPreset] = [
        .haDefault,
        .midnightCyan,
        .oledBlack,
        .mountainHearth,
        .northernAurora,
        .alpineTwilight,
        .sunsetHorizon,
        .forestMist,
        .frostedGraphite,
    ]

    public init(rawValue: String) {
        switch rawValue {
        case "haDefault": self = .haDefault
        case "midnightCyan": self = .midnightCyan
        case "oledBlack": self = .oledBlack
        case "mountainHearth": self = .mountainHearth
        case "northernAurora": self = .northernAurora
        case "alpineTwilight": self = .alpineTwilight
        case "sunsetHorizon": self = .sunsetHorizon
        case "forestMist": self = .forestMist
        case "frostedGraphite": self = .frostedGraphite
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .haDefault: return "haDefault"
        case .midnightCyan: return "midnightCyan"
        case .oledBlack: return "oledBlack"
        case .mountainHearth: return "mountainHearth"
        case .northernAurora: return "northernAurora"
        case .alpineTwilight: return "alpineTwilight"
        case .sunsetHorizon: return "sunsetHorizon"
        case .forestMist: return "forestMist"
        case .frostedGraphite: return "frostedGraphite"
        case .unknown(let raw): return raw
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: (try? container.decode(String.self)) ?? "haDefault")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .haDefault, .unknown: return "Home Assistant Default (View Wallpaper / #111111)"
        case .midnightCyan: return "HA Liquid Cyan"
        case .oledBlack: return "OLED Pure Black"
        case .mountainHearth: return "Warm Chalet Amber"
        case .northernAurora: return "Northern Aurora"
        case .alpineTwilight: return "Alpine Dusk"
        case .sunsetHorizon: return "Sunset Horizon"
        case .forestMist: return "Forest Mist"
        case .frostedGraphite: return "Architectural Graphite"
        }
    }

    public var shortTitle: String {
        switch self {
        case .haDefault, .unknown: return "HA Default"
        case .midnightCyan: return "Liquid Cyan"
        case .oledBlack: return "OLED Black"
        case .mountainHearth: return "Warm Chalet"
        case .northernAurora: return "Aurora"
        case .alpineTwilight: return "Alpine Dusk"
        case .sunsetHorizon: return "Sunset"
        case .forestMist: return "Forest Mist"
        case .frostedGraphite: return "Graphite"
        }
    }

    public var symbolName: String {
        switch self {
        case .haDefault, .unknown: return "house.fill"
        case .midnightCyan: return "drop.halffull"
        case .oledBlack: return "moon.circle.fill"
        case .mountainHearth: return "flame.fill"
        case .northernAurora: return "sparkles"
        case .alpineTwilight: return "mountain.2.fill"
        case .sunsetHorizon: return "sun.horizon.fill"
        case .forestMist: return "tree.fill"
        case .frostedGraphite: return "square.3.layers.3d"
        }
    }
}

/// Card & accent color theme presets inspired by Home Assistant, Mushroom, and tvOS 26 Liquid Glass.
public enum HATVColorThemePreset: Equatable, Hashable, Codable, CaseIterable, Sendable {
    case haClassic
    case mushroomSoft
    case liquidGlass
    case emeraldSolar
    case warmCopper
    case midnightViolet
    case unknown(String)

    public static let allCases: [HATVColorThemePreset] = [
        .haClassic,
        .mushroomSoft,
        .liquidGlass,
        .emeraldSolar,
        .warmCopper,
        .midnightViolet,
    ]

    public init(rawValue: String) {
        switch rawValue {
        case "haClassic": self = .haClassic
        case "mushroomSoft": self = .mushroomSoft
        case "liquidGlass": self = .liquidGlass
        case "emeraldSolar": self = .emeraldSolar
        case "warmCopper": self = .warmCopper
        case "midnightViolet": self = .midnightViolet
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .haClassic: return "haClassic"
        case .mushroomSoft: return "mushroomSoft"
        case .liquidGlass: return "liquidGlass"
        case .emeraldSolar: return "emeraldSolar"
        case .warmCopper: return "warmCopper"
        case .midnightViolet: return "midnightViolet"
        case .unknown(let raw): return raw
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: (try? container.decode(String.self)) ?? "haClassic")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .haClassic, .unknown: return "Home Assistant Classic (#1C1C1C + Cyan)"
        case .mushroomSoft: return "Mushroom Soft Slate"
        case .liquidGlass: return "Translucent Liquid Glass"
        case .emeraldSolar: return "Emerald & Solar"
        case .warmCopper: return "Warm Copper & Amber"
        case .midnightViolet: return "Midnight Amethyst"
        }
    }

    public var shortTitle: String {
        switch self {
        case .haClassic, .unknown: return "HA Classic"
        case .mushroomSoft: return "Mushroom"
        case .liquidGlass: return "Liquid Glass"
        case .emeraldSolar: return "Emerald"
        case .warmCopper: return "Copper"
        case .midnightViolet: return "Amethyst"
        }
    }
}

/// User-selectable 10-foot reading text size scale for Apple TV (`Settings` & `Theme Picker`).
public enum HATVTextScalePreset: Equatable, Hashable, Codable, CaseIterable, Sendable {
    case compact
    case standard
    case large
    case extraLarge
    case unknown(String)

    public static let allCases: [HATVTextScalePreset] = [
        .compact,
        .standard,
        .large,
        .extraLarge,
    ]

    public init(rawValue: String) {
        switch rawValue {
        case "compact": self = .compact
        case "standard": self = .standard
        case "large": self = .large
        case "extraLarge": self = .extraLarge
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .compact: return "compact"
        case .standard: return "standard"
        case .large: return "large"
        case .extraLarge: return "extraLarge"
        case .unknown(let raw): return raw
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: (try? container.decode(String.self)) ?? "standard")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .compact: return "Compact (Dense HA)"
        case .standard, .unknown: return "Balanced TV (Default)"
        case .large: return "Large (10-Foot)"
        case .extraLarge: return "Extra Large (Max)"
        }
    }

    public var shortTitle: String {
        switch self {
        case .compact: return "Compact"
        case .standard, .unknown: return "Balanced"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    public var multiplier: Double {
        switch self {
        case .compact: return 0.88
        case .standard, .unknown: return 1.00
        case .large: return 1.15
        case .extraLarge: return 1.30
        }
    }

    public var symbolName: String {
        switch self {
        case .compact: return "textformat.size.smaller"
        case .standard, .unknown: return "textformat.size"
        case .large: return "textformat.size.larger"
        case .extraLarge: return "plus.magnifyingglass"
        }
    }
}

/// Multi-camera live mosaic grid layouts for Apple TV.
public enum CameraMosaicLayout: Equatable, Hashable, Codable, CaseIterable, Sendable {
    case quad2x2
    case spotlight1Plus3
    case matrix3x2
    case matrix3x3
    case unknown(String)

    public static let allCases: [CameraMosaicLayout] = [
        .quad2x2,
        .spotlight1Plus3,
        .matrix3x2,
        .matrix3x3,
    ]

    public init(rawValue: String) {
        switch rawValue {
        case "quad2x2": self = .quad2x2
        case "spotlight1Plus3": self = .spotlight1Plus3
        case "matrix3x2": self = .matrix3x2
        case "matrix3x3": self = .matrix3x3
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .quad2x2: return "quad2x2"
        case .spotlight1Plus3: return "spotlight1Plus3"
        case .matrix3x2: return "matrix3x2"
        case .matrix3x3: return "matrix3x3"
        case .unknown(let raw): return raw
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: (try? container.decode(String.self)) ?? "quad2x2")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .quad2x2: return "2×2 Quad Live"
        case .spotlight1Plus3: return "1+3 Spotlight"
        case .matrix3x2: return "3×2 Matrix (6)"
        case .matrix3x3: return "3×3 Matrix (9)"
        case .unknown: return "2×2 Quad Live"
        }
    }

    public var symbolName: String {
        switch self {
        case .quad2x2: return "square.grid.2x2.fill"
        case .spotlight1Plus3: return "sidebar.right"
        case .matrix3x2: return "rectangle.grid.3x2.fill"
        case .matrix3x3: return "square.grid.3x3.fill"
        case .unknown: return "square.grid.2x2.fill"
        }
    }

    public var capacityPerPage: Int {
        switch self {
        case .quad2x2, .spotlight1Plus3, .unknown: return 4
        case .matrix3x2: return 6
        case .matrix3x3: return 9
        }
    }

    /// Maximum simultaneous AVPlayer HLS decoders to keep active per page for smooth 60fps tvOS playback.
    public var maxSimultaneousHLSStreams: Int {
        switch self {
        case .quad2x2, .spotlight1Plus3, .unknown: return 4
        case .matrix3x2, .matrix3x3: return 2
        }
    }
}

public struct HAAssistPipeline: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let language: String
    public let isPreferred: Bool

    public init(id: String, name: String, language: String, isPreferred: Bool = false) {
        self.id = id
        self.name = name
        self.language = language
        self.isPreferred = isPreferred
    }
}

public struct HAAssistMessage: Identifiable, Equatable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user
        case assistant
        case error
    }

    public let id: UUID
    public let role: Role
    public let text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), role: Role, text: String, timestamp: Date = .now) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

public struct DiscoveredServer: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let baseURL: URL
    public let version: String?
    public let uuid: String?

    public init(id: String, name: String, baseURL: URL, version: String? = nil, uuid: String? = nil) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.version = version
        self.uuid = uuid
    }
}

public struct PairedCredentials: Equatable, Sendable {
    public let serverName: String
    public let baseURL: URL
    public let remoteURL: URL?
    public let accessToken: String

    public init(serverName: String, baseURL: URL, remoteURL: URL? = nil, accessToken: String) {
        self.serverName = serverName
        self.baseURL = baseURL
        self.remoteURL = remoteURL
        self.accessToken = accessToken
    }
}

public enum HABackgroundImageCategory: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case theme
    case dashboard
    case mediaFolder
    case imageUpload

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .theme: return "Themes"
        case .dashboard: return "Dashboards"
        case .mediaFolder: return "Media Folders"
        case .imageUpload: return "HA Uploads"
        }
    }

    public var symbolName: String {
        switch self {
        case .theme: return "swatchpalette.fill"
        case .dashboard: return "rectangle.3.group.fill"
        case .mediaFolder: return "folder.fill"
        case .imageUpload: return "photo.on.rectangle.angled"
        }
    }
}

public struct HABackgroundImageItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let source: String
    public let category: HABackgroundImageCategory
    public let folderLabel: String

    public init(
        title: String,
        source: String,
        category: HABackgroundImageCategory,
        folderLabel: String
    ) {
        self.id = source
        self.title = title
        self.source = source
        self.category = category
        self.folderLabel = folderLabel
    }
}

/// Card surface style chosen in Settings › Appearance. `auto` follows the wallpaper's brightness.
public enum HATVCardAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case dark
    case light
    case auto

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .auto: "Auto"
        }
    }

    /// Resolves to light cards or not. `wallpaperLuminance` is the visible (dimmed) wallpaper brightness, 0…1,
    /// or nil when there is no wallpaper image (the built-in backdrops are all dark).
    public func usesLightCards(wallpaperLuminance: Double?) -> Bool {
        switch self {
        case .dark: false
        case .light: true
        case .auto: (wallpaperLuminance ?? 0) >= Self.autoLightThreshold
        }
    }

    public static let autoLightThreshold = 0.55
}
