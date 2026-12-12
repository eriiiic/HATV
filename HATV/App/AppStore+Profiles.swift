import Foundation
import HATVModels

/// Room / Viewing Profile allowing quick switching between Apple TV contexts (Living Room, Kitchen, Bedroom, Guest).
enum HATVViewingProfile: String, CaseIterable, Identifiable, Sendable {
    case livingRoom
    case kitchen
    case bedroom
    case guest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .livingRoom: "Living Room"
        case .kitchen: "Kitchen"
        case .bedroom: "Bedroom"
        case .guest: "Guest Mode"
        }
    }

    var symbolName: String {
        switch self {
        case .livingRoom: "sofa.fill"
        case .kitchen: "fork.knife"
        case .bedroom: "bed.double.fill"
        case .guest: "person.2.fill"
        }
    }
}

/// Configurable action triggered when pressing Play/Pause on the Siri Remote from the Dashboard.
enum HATVPlayPauseShortcut: String, CaseIterable, Identifiable, Sendable {
    case quickSearch
    case ambientDisplay
    case notifications
    case assist
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quickSearch: "Quick Search"
        case .ambientDisplay: "Ambient Display"
        case .notifications: "Notifications"
        case .assist: "Assist"
        case .off: "Off"
        }
    }
}

extension AppStore {
    // MARK: - Home Assistant Persistent Notifications Inbox

    struct HANotificationItem: Identifiable, Equatable {
        let id: String
        let notificationID: String
        let title: String
        let message: String
        let createdAt: Date?
    }

    var activeNotifications: [HANotificationItem] {
        _ = entitiesRevision
        return entities.values
            .filter { $0.entityID.hasPrefix("persistent_notification.") && !$0.isUnavailable }
            .map { snap in
                let rawID = String(snap.entityID.dropFirst("persistent_notification.".count))
                let title = snap.attributes["title"]?.stringValue ?? snap.friendlyName
                let message = snap.attributes["message"]?.stringValue ?? snap.formattedState
                return HANotificationItem(
                    id: snap.entityID,
                    notificationID: rawID,
                    title: title,
                    message: message,
                    createdAt: snap.lastUpdated ?? snap.lastChanged
                )
            }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    func dismissNotification(notificationID: String) async {
        await callService(
            domain: "persistent_notification",
            service: "dismiss",
            entityIDs: [],
            data: ["notification_id": .string(notificationID)]
        )
    }

    func dismissAllNotifications() async {
        await callService(
            domain: "persistent_notification",
            service: "dismiss_all",
            entityIDs: []
        )
    }

    // MARK: - Room / Viewing Profiles

    var activeViewingProfile: HATVViewingProfile {
        _ = entitiesRevision
        let raw = defaults.string(forKey: "hatv.viewingProfile.active") ?? HATVViewingProfile.livingRoom.rawValue
        return HATVViewingProfile(rawValue: raw) ?? .livingRoom
    }

    func selectViewingProfile(_ profile: HATVViewingProfile) {
        defaults.set(profile.rawValue, forKey: "hatv.viewingProfile.active")
        switch profile {
        case .guest:
            setSecurityViewOnlyMode(true)
            setSecurityAllowUnlocking(false)
        case .livingRoom, .kitchen, .bedroom:
            if securityViewOnlyMode {
                setSecurityViewOnlyMode(false)
            }
        }
        // If this profile previously saved a preferred dashboard, switch to it automatically
        let savedDashKey = "hatv.viewingProfile.dashboard.\(profile.rawValue)"
        if let savedDashID = defaults.string(forKey: savedDashKey),
           let match = dashboards.first(where: { $0.id == savedDashID }),
           match.id != selectedDashboard.id {
            Task { await selectDashboard(match, persistSelection: true) }
        }
        entitiesRevision &+= 1
    }

    func bindCurrentDashboardToActiveProfile() {
        defaults.set(selectedDashboard.id, forKey: "hatv.viewingProfile.dashboard.\(activeViewingProfile.rawValue)")
        entitiesRevision &+= 1
    }

    // MARK: - Siri Remote Play/Pause Global Shortcut

    var playPauseShortcut: HATVPlayPauseShortcut {
        _ = entitiesRevision
        let raw = defaults.string(forKey: "hatv.remote.playPauseShortcut") ?? HATVPlayPauseShortcut.quickSearch.rawValue
        return HATVPlayPauseShortcut(rawValue: raw) ?? .quickSearch
    }

    func setPlayPauseShortcut(_ shortcut: HATVPlayPauseShortcut) {
        defaults.set(shortcut.rawValue, forKey: "hatv.remote.playPauseShortcut")
        entitiesRevision &+= 1
    }

    func triggerPlayPauseShortcut() {
        switch playPauseShortcut {
        case .quickSearch:
            activeOverlay = .quickSearch
        case .ambientDisplay:
            activeOverlay = .ambientDisplay
        case .notifications:
            activeOverlay = .notifications
        case .assist:
            activeOverlay = nil
            selectedTab = .assist
        case .off:
            break
        }
    }

    // MARK: - Camera Recent Motion / Person / Doorbell Activity

    struct CameraEventItem: Identifiable {
        let id: String
        let title: String
        let stateText: String
        let isActive: Bool
        let timestamp: Date?
        let symbol: String
    }

    /// Finds motion, person, vehicle, package, or doorbell binary sensors linked to the same device or area as a camera.
    func recentEvents(forCameraEntityID cameraID: String) -> [CameraEventItem] {
        let camEntry = entityRegistry[cameraID]
        let camStem = cameraID
            .replacingOccurrences(of: "camera.", with: "")
            .lowercased()

        let related = entities.values.filter { snap in
            guard snap.domain == .binarySensor, !snap.isUnavailable else { return false }
            let dc = (snap.deviceClass ?? "").lowercased()
            let isActivityClass = ["motion", "occupancy", "door", "opening", "sound", "vibration", "presence"].contains(dc)
                || snap.entityID.lowercased().contains("person")
                || snap.entityID.lowercased().contains("doorbell")
                || snap.entityID.lowercased().contains("motion")
                || snap.entityID.lowercased().contains("vehicle")
                || snap.entityID.lowercased().contains("package")
            guard isActivityClass else { return false }

            if let camDev = camEntry?.deviceID, !camDev.isEmpty,
               entityRegistry[snap.entityID]?.deviceID == camDev {
                return true
            }
            if !camStem.isEmpty && snap.entityID.lowercased().contains(camStem) {
                return true
            }
            if let camArea = camEntry?.areaID, !camArea.isEmpty,
               entityRegistry[snap.entityID]?.areaID == camArea {
                return true
            }
            return false
        }

        return related
            .map { snap in
                let lower = snap.entityID.lowercased()
                let symbol: String = {
                    if lower.contains("person") { return "figure.walk" }
                    if lower.contains("doorbell") { return "bell.fill" }
                    if lower.contains("vehicle") || lower.contains("car") { return "car.fill" }
                    if lower.contains("package") { return "shippingbox.fill" }
                    return "sensor.tag.radiowaves.forward.fill"
                }()
                return CameraEventItem(
                    id: snap.entityID,
                    title: snap.friendlyName,
                    stateText: snap.formattedState,
                    isActive: snap.isActive,
                    timestamp: snap.lastChanged ?? snap.lastUpdated,
                    symbol: symbol
                )
            }
            .sorted { ($0.timestamp ?? .distantPast) > ($1.timestamp ?? .distantPast) }
    }
}
