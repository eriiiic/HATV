import Foundation

public struct HAInstanceConfig: Codable, Equatable, Sendable {
    public let locationName: String
    public let version: String
    public let timeZone: String
    public let latitude: Double?
    public let longitude: Double?
    public let elevation: Double?
    public let language: String?
    public let unitSystem: HAUnitSystem?
    /// ISO 4217 code from Settings › General (e.g. "EUR"), used for energy costs.
    public let currency: String?

    enum CodingKeys: String, CodingKey {
        case locationName = "location_name"
        case version
        case timeZone = "time_zone"
        case latitude
        case longitude
        case elevation
        case language
        case unitSystem = "unit_system"
        case currency
    }

    public init(
        locationName: String,
        version: String,
        timeZone: String,
        latitude: Double? = nil,
        longitude: Double? = nil,
        elevation: Double? = nil,
        language: String? = nil,
        unitSystem: HAUnitSystem? = nil,
        currency: String? = nil
    ) {
        self.locationName = locationName
        self.version = version
        self.timeZone = timeZone
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
        self.language = language
        self.unitSystem = unitSystem
        self.currency = currency
    }
}

public struct HAUnitSystem: Codable, Equatable, Sendable {
    public let temperature: String?
    public let length: String?
    public let pressure: String?
    public let windSpeed: String?

    enum CodingKeys: String, CodingKey {
        case temperature
        case length
        case pressure
        case windSpeed = "wind_speed"
    }

    public init(
        temperature: String? = nil,
        length: String? = nil,
        pressure: String? = nil,
        windSpeed: String? = nil
    ) {
        self.temperature = temperature
        self.length = length
        self.pressure = pressure
        self.windSpeed = windSpeed
    }
}

public struct HAFloor: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let floorID: String
    public let name: String
    public let level: Int?
    public let icon: String?

    public var id: String { floorID }

    enum CodingKeys: String, CodingKey {
        case floorID = "floor_id"
        case name
        case level
        case icon
    }

    public init(floorID: String, name: String, level: Int? = nil, icon: String? = nil) {
        self.floorID = floorID
        self.name = name
        self.level = level
        self.icon = icon
    }
}

public struct HALabel: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let labelID: String
    public let name: String
    public let color: String?
    public let icon: String?
    public let description: String?

    public var id: String { labelID }

    enum CodingKeys: String, CodingKey {
        case labelID = "label_id"
        case name
        case color
        case icon
        case description
    }

    public init(
        labelID: String,
        name: String,
        color: String? = nil,
        icon: String? = nil,
        description: String? = nil
    ) {
        self.labelID = labelID
        self.name = name
        self.color = color
        self.icon = icon
        self.description = description
    }
}

public struct HAArea: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let areaID: String
    public let name: String
    public let floorID: String?
    public let icon: String?
    public let picture: String?
    public let temperatureEntityID: String?
    public let humidityEntityID: String?
    public let labels: [String]

    public var id: String { areaID }

    enum CodingKeys: String, CodingKey {
        case areaID = "area_id"
        case name
        case floorID = "floor_id"
        case icon
        case picture
        case temperatureEntityID = "temperature_entity_id"
        case humidityEntityID = "humidity_entity_id"
        case labels
    }

    public init(
        areaID: String,
        name: String,
        floorID: String? = nil,
        icon: String? = nil,
        picture: String? = nil,
        temperatureEntityID: String? = nil,
        humidityEntityID: String? = nil,
        labels: [String] = []
    ) {
        self.areaID = areaID
        self.name = name
        self.floorID = floorID
        self.icon = icon
        self.picture = picture
        self.temperatureEntityID = temperatureEntityID
        self.humidityEntityID = humidityEntityID
        self.labels = labels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        areaID = try c.decode(String.self, forKey: .areaID)
        name = try c.decode(String.self, forKey: .name)
        floorID = try c.decodeIfPresent(String.self, forKey: .floorID)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        picture = try c.decodeIfPresent(String.self, forKey: .picture)
        temperatureEntityID = try c.decodeIfPresent(String.self, forKey: .temperatureEntityID)
        humidityEntityID = try c.decodeIfPresent(String.self, forKey: .humidityEntityID)
        labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
    }
}

public struct HADevice: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String?
    public let nameByUser: String?
    public let areaID: String?
    public let labels: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case nameByUser = "name_by_user"
        case areaID = "area_id"
        case labels
    }

    public init(id: String, name: String? = nil, nameByUser: String? = nil, areaID: String? = nil, labels: [String] = []) {
        self.id = id
        self.name = name
        self.nameByUser = nameByUser
        self.areaID = areaID
        self.labels = labels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        nameByUser = try c.decodeIfPresent(String.self, forKey: .nameByUser)
        areaID = try c.decodeIfPresent(String.self, forKey: .areaID)
        labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
    }
}

public struct HAEntityRegistryEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let entityID: String
    public let areaID: String?
    public let deviceID: String?
    public let name: String?
    public let originalName: String?
    public let icon: String?
    public let disabledBy: String?
    public let hiddenBy: String?
    public let entityCategory: String?
    public let labels: [String]

    public var id: String { entityID }

    public var isVisible: Bool {
        disabledBy == nil && hiddenBy == nil
    }

    /// Excludes `diagnostic` and `config` entities in automatic Smart Home & Area overviews,
    /// matching `home-assistant/iOS` (CarPlay / Watch / Widgets) and `home-assistant/frontend` strategies.
    public var isPrimaryUserEntity: Bool {
        isVisible && entityCategory == nil
    }

    enum CodingKeys: String, CodingKey {
        case entityID = "entity_id"
        case areaID = "area_id"
        case deviceID = "device_id"
        case name
        case originalName = "original_name"
        case icon
        case disabledBy = "disabled_by"
        case hiddenBy = "hidden_by"
        case entityCategory = "entity_category"
        case labels
    }

    public init(
        entityID: String,
        areaID: String? = nil,
        deviceID: String? = nil,
        name: String? = nil,
        originalName: String? = nil,
        icon: String? = nil,
        disabledBy: String? = nil,
        hiddenBy: String? = nil,
        entityCategory: String? = nil,
        labels: [String] = []
    ) {
        self.entityID = entityID
        self.areaID = areaID
        self.deviceID = deviceID
        self.name = name
        self.originalName = originalName
        self.icon = icon
        self.disabledBy = disabledBy
        self.hiddenBy = hiddenBy
        self.entityCategory = entityCategory
        self.labels = labels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entityID = try c.decode(String.self, forKey: .entityID)
        areaID = try c.decodeIfPresent(String.self, forKey: .areaID)
        deviceID = try c.decodeIfPresent(String.self, forKey: .deviceID)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        originalName = try c.decodeIfPresent(String.self, forKey: .originalName)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        disabledBy = try c.decodeIfPresent(String.self, forKey: .disabledBy)
        hiddenBy = try c.decodeIfPresent(String.self, forKey: .hiddenBy)
        entityCategory = try c.decodeIfPresent(String.self, forKey: .entityCategory)
        labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
    }
}

public struct HADashboardSummary: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let urlPath: String
    public let title: String
    public let icon: String?
    public let requireAdmin: Bool
    public let showInSidebar: Bool
    public let mode: String

    public var normalizedURLPath: String? {
        urlPath.isEmpty ? nil : urlPath
    }

    enum CodingKeys: String, CodingKey {
        case id
        case urlPath = "url_path"
        case title
        case icon
        case requireAdmin = "require_admin"
        case showInSidebar = "show_in_sidebar"
        case mode
    }

    public init(
        id: String,
        urlPath: String,
        title: String,
        icon: String? = nil,
        requireAdmin: Bool = false,
        showInSidebar: Bool = true,
        mode: String = "storage"
    ) {
        self.id = id
        self.urlPath = urlPath
        self.title = title
        self.icon = icon
        self.requireAdmin = requireAdmin
        self.showInSidebar = showInSidebar
        self.mode = mode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let urlPath = try container.decodeIfPresent(String.self, forKey: .urlPath) ?? ""
        let title = try container.decodeIfPresent(String.self, forKey: .title) ?? "Overview"
        self.urlPath = urlPath
        self.title = title
        self.icon = try container.decodeIfPresent(String.self, forKey: .icon)
        self.requireAdmin = try container.decodeIfPresent(Bool.self, forKey: .requireAdmin) ?? false
        self.showInSidebar = try container.decodeIfPresent(Bool.self, forKey: .showInSidebar) ?? true
        self.mode = try container.decodeIfPresent(String.self, forKey: .mode) ?? "storage"
        if let strID = try? container.decodeIfPresent(String.self, forKey: .id), !strID.isEmpty {
            self.id = strID
        } else if let intID = try? container.decodeIfPresent(Int.self, forKey: .id) {
            self.id = String(intID)
        } else {
            self.id = urlPath.isEmpty ? "default-overview" : urlPath
        }
    }

    public static let defaultOverview = HADashboardSummary(
        id: "default-overview",
        urlPath: "",
        title: "Overview",
        icon: "mdi:view-dashboard",
        requireAdmin: false,
        showInSidebar: true,
        mode: "storage"
    )
}
