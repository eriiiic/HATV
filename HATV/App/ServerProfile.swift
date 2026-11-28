import Foundation
import SwiftData

/// Persisted Home Assistant server profile supporting local & remote URLs, multi-server switching,
/// default dashboard selection, and favorite camera IDs.
@Model
final class ServerProfile {
    @Attribute(.unique) var id: String
    var name: String
    var localURLString: String
    var remoteURLString: String?
    var isActive: Bool
    var selectedDashboardPath: String?
    var selectedDashboardTitle: String?
    var favoriteCameraIDs: [String]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        name: String = "Home Assistant",
        localURLString: String,
        remoteURLString: String? = nil,
        isActive: Bool = true,
        selectedDashboardPath: String? = nil,
        selectedDashboardTitle: String? = nil,
        favoriteCameraIDs: [String] = [],
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.localURLString = localURLString
        self.remoteURLString = remoteURLString
        self.isActive = isActive
        self.selectedDashboardPath = selectedDashboardPath
        self.selectedDashboardTitle = selectedDashboardTitle
        self.favoriteCameraIDs = favoriteCameraIDs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var preferredURLString: String {
        let local = localURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !local.isEmpty { return local }
        return remoteURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
