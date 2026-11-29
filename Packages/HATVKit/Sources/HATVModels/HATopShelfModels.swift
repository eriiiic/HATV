import Foundation

public enum HATVTopShelfConstants {
    public static let appGroupIdentifier = "group.app.delattre.me.HATV"
    public static let snapshotDefaultsKey = "hatv.top-shelf.snapshot.v2"
    public static let urlScheme = "hatv"
}

public struct HATVTopShelfCameraItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let entityID: String
    public let title: String
    public let areaName: String?

    public var id: String { entityID }

    public init(entityID: String, title: String, areaName: String? = nil) {
        self.entityID = entityID
        self.title = title
        self.areaName = areaName
    }
}

public struct HATVTopShelfSnapshot: Codable, Equatable, Sendable {
    public let locationName: String
    public let dashboardTitle: String?
    public let lightsOnCount: Int
    public let activeClimateCount: Int
    public let activeMediaCount: Int
    public let totalCamerasCount: Int
    public let favoriteCameras: [HATVTopShelfCameraItem]
    public let updatedAt: Date

    public init(
        locationName: String,
        dashboardTitle: String? = nil,
        lightsOnCount: Int,
        activeClimateCount: Int,
        activeMediaCount: Int,
        totalCamerasCount: Int,
        favoriteCameras: [HATVTopShelfCameraItem],
        updatedAt: Date = .now
    ) {
        self.locationName = locationName
        self.dashboardTitle = dashboardTitle
        self.lightsOnCount = lightsOnCount
        self.activeClimateCount = activeClimateCount
        self.activeMediaCount = activeMediaCount
        self.totalCamerasCount = totalCamerasCount
        self.favoriteCameras = favoriteCameras
        self.updatedAt = updatedAt
    }
}

public enum HATVDeepLink: Equatable, Hashable, Sendable {
    case dashboards
    case energy
    case areas
    case cameras
    case assist
    case camera(entityID: String)
    case area(areaID: String)

    public init?(url: URL) {
        guard url.scheme?.caseInsensitiveCompare(HATVTopShelfConstants.urlScheme) == .orderedSame else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryValue: (String) -> String? = { name in
            components?.queryItems?.first(where: { $0.name == name })?.value
        }

        switch host {
        case "", "home", "dashboards", "dashboard":
            self = .dashboards
        case "energy":
            self = .energy
        case "areas":
            self = .areas
        case "area":
            guard let areaID = queryValue("area_id"), !areaID.isEmpty else { return nil }
            self = .area(areaID: areaID)
        case "cameras", "video":
            self = .cameras
        case "camera":
            guard let entityID = queryValue("entity_id"), !entityID.isEmpty else { return nil }
            self = .camera(entityID: entityID)
        case "assist":
            self = .assist
        default:
            return nil
        }
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = HATVTopShelfConstants.urlScheme
        switch self {
        case .dashboards:
            components.host = "dashboards"
        case .energy:
            components.host = "energy"
        case .areas:
            components.host = "areas"
        case .cameras:
            components.host = "cameras"
        case .assist:
            components.host = "assist"
        case .camera(let entityID):
            components.host = "camera"
            components.queryItems = [URLQueryItem(name: "entity_id", value: entityID)]
        case .area(let areaID):
            components.host = "area"
            components.queryItems = [URLQueryItem(name: "area_id", value: areaID)]
        }
        return components.url ?? URL(string: "\(HATVTopShelfConstants.urlScheme)://dashboards")!
    }
}

public enum HATVTopShelfStore {
    public static func read(suiteName: String = HATVTopShelfConstants.appGroupIdentifier) -> HATVTopShelfSnapshot? {
        guard let defaults = UserDefaults(suiteName: suiteName),
              let data = defaults.data(forKey: HATVTopShelfConstants.snapshotDefaultsKey) else {
            return nil
        }
        return try? JSONDecoder().decode(HATVTopShelfSnapshot.self, from: data)
    }

    public static func write(
        _ snapshot: HATVTopShelfSnapshot,
        suiteName: String = HATVTopShelfConstants.appGroupIdentifier
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName),
              let data = try? JSONEncoder().encode(snapshot) else {
            return
        }
        defaults.set(data, forKey: HATVTopShelfConstants.snapshotDefaultsKey)
    }

    public static func clear(suiteName: String = HATVTopShelfConstants.appGroupIdentifier) {
        UserDefaults(suiteName: suiteName)?.removeObject(forKey: HATVTopShelfConstants.snapshotDefaultsKey)
    }
}
