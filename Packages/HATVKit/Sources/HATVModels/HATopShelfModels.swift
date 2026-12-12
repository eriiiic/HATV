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

/// A favourite scene or script the user can run straight from the Apple TV Top Shelf.
public struct HATVTopShelfSceneItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let entityID: String
    public let title: String

    public var id: String { entityID }

    public init(entityID: String, title: String) {
        self.entityID = entityID
        self.title = title
    }
}

public enum HATVTopShelfDisplayStyle: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case sectioned
    case carousel

    public var displayName: String {
        switch self {
        case .sectioned: "Sectioned Grid"
        case .carousel: "Full-Bleed Carousel"
        }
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
    public let favoriteScenes: [HATVTopShelfSceneItem]
    public let displayStyle: HATVTopShelfDisplayStyle
    public let thumbnailRevision: Int
    public let updatedAt: Date

    public init(
        locationName: String,
        dashboardTitle: String? = nil,
        lightsOnCount: Int,
        activeClimateCount: Int,
        activeMediaCount: Int,
        totalCamerasCount: Int,
        favoriteCameras: [HATVTopShelfCameraItem],
        favoriteScenes: [HATVTopShelfSceneItem] = [],
        displayStyle: HATVTopShelfDisplayStyle = .sectioned,
        thumbnailRevision: Int = 0,
        updatedAt: Date = .now
    ) {
        self.locationName = locationName
        self.dashboardTitle = dashboardTitle
        self.lightsOnCount = lightsOnCount
        self.activeClimateCount = activeClimateCount
        self.activeMediaCount = activeMediaCount
        self.totalCamerasCount = totalCamerasCount
        self.favoriteCameras = favoriteCameras
        self.favoriteScenes = favoriteScenes
        self.displayStyle = displayStyle
        self.thumbnailRevision = thumbnailRevision
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case locationName, dashboardTitle, lightsOnCount, activeClimateCount, activeMediaCount
        case totalCamerasCount, favoriteCameras, favoriteScenes, displayStyle, thumbnailRevision, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        locationName = try c.decode(String.self, forKey: .locationName)
        dashboardTitle = try c.decodeIfPresent(String.self, forKey: .dashboardTitle)
        lightsOnCount = try c.decode(Int.self, forKey: .lightsOnCount)
        activeClimateCount = try c.decode(Int.self, forKey: .activeClimateCount)
        activeMediaCount = try c.decode(Int.self, forKey: .activeMediaCount)
        totalCamerasCount = try c.decode(Int.self, forKey: .totalCamerasCount)
        favoriteCameras = try c.decode([HATVTopShelfCameraItem].self, forKey: .favoriteCameras)
        favoriteScenes = try c.decodeIfPresent([HATVTopShelfSceneItem].self, forKey: .favoriteScenes) ?? []
        displayStyle = try c.decodeIfPresent(HATVTopShelfDisplayStyle.self, forKey: .displayStyle) ?? .sectioned
        thumbnailRevision = try c.decodeIfPresent(Int.self, forKey: .thumbnailRevision) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }

    public static func == (lhs: HATVTopShelfSnapshot, rhs: HATVTopShelfSnapshot) -> Bool {
        lhs.locationName == rhs.locationName
            && lhs.dashboardTitle == rhs.dashboardTitle
            && lhs.lightsOnCount == rhs.lightsOnCount
            && lhs.activeClimateCount == rhs.activeClimateCount
            && lhs.activeMediaCount == rhs.activeMediaCount
            && lhs.totalCamerasCount == rhs.totalCamerasCount
            && lhs.favoriteCameras == rhs.favoriteCameras
            && lhs.favoriteScenes == rhs.favoriteScenes
            && lhs.displayStyle == rhs.displayStyle
            && lhs.thumbnailRevision == rhs.thumbnailRevision
    }
}

public enum HATVDeepLink: Equatable, Hashable, Sendable {
    case dashboards
    case energy
    case areas
    case cameras
    case assist
    case ambient
    case camera(entityID: String)
    case area(areaID: String)
    /// Runs a favourite scene or script. The app only honours it for entities in the user's favourites.
    case runScene(entityID: String)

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
        case "ambient":
            self = .ambient
        case "scene":
            guard let entityID = queryValue("entity_id"),
                  entityID.hasPrefix("scene.") || entityID.hasPrefix("script.") else { return nil }
            self = .runScene(entityID: entityID)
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
        case .ambient:
            components.host = "ambient"
        case .camera(let entityID):
            components.host = "camera"
            components.queryItems = [URLQueryItem(name: "entity_id", value: entityID)]
        case .area(let areaID):
            components.host = "area"
            components.queryItems = [URLQueryItem(name: "area_id", value: areaID)]
        case .runScene(let entityID):
            components.host = "scene"
            components.queryItems = [URLQueryItem(name: "entity_id", value: entityID)]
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
        if let dir = cameraSnapshotDirectory(appGroupIdentifier: suiteName) {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    public static func cameraSnapshotDirectory(
        appGroupIdentifier: String = HATVTopShelfConstants.appGroupIdentifier
    ) -> URL? {
        #if canImport(Darwin)
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) else {
            return nil
        }
        return container
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Caches", isDirectory: true)
            .appendingPathComponent("TopShelfCameraThumbnails", isDirectory: true)
        #else
        return FileManager.default.temporaryDirectory
            .appendingPathComponent(appGroupIdentifier, isDirectory: true)
            .appendingPathComponent("TopShelfCameraThumbnails", isDirectory: true)
        #endif
    }

    public static func cameraSnapshotFileURL(
        for entityID: String,
        appGroupIdentifier: String = HATVTopShelfConstants.appGroupIdentifier
    ) -> URL? {
        guard let dir = cameraSnapshotDirectory(appGroupIdentifier: appGroupIdentifier) else {
            return nil
        }
        let safe = entityID.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        return dir.appendingPathComponent("\(safe).jpg")
    }

    public static func writeCameraThumbnail(
        _ imageData: Data,
        for entityID: String,
        appGroupIdentifier: String = HATVTopShelfConstants.appGroupIdentifier
    ) {
        guard let fileURL = cameraSnapshotFileURL(for: entityID, appGroupIdentifier: appGroupIdentifier) else {
            return
        }
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? imageData.write(to: fileURL, options: .atomic)
    }
}
