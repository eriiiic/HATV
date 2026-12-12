import Foundation
import HATVModels

/// Configurable sections rendered inside the auto-generated Apple TV Security Dashboard.
enum SecuritySectionKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case accessControl
    case lifeSafety
    case perimeter
    case cameras
    case sirensAndEvents

    var id: String { rawValue }

    var title: String {
        switch self {
        case .accessControl: return "Access Control"
        case .lifeSafety: return "Life-Safety Sensors"
        case .perimeter: return "Perimeter & Entry"
        case .cameras: return "Security Cameras"
        case .sirensAndEvents: return "Sirens, Scenes & Events"
        }
    }

    var subtitle: String {
        switch self {
        case .accessControl: return "Alarm panels, smart locks, garage doors & gates"
        case .lifeSafety: return "Smoke, CO, gas and water leak sensors, plus device problems"
        case .perimeter: return "Doors, windows, motion & occupancy sensors"
        case .cameras: return "Live security camera wall with 1-tap Mosaic & Patrol"
        case .sirensAndEvents: return "Sirens, security scenes/automations & 24h events"
        }
    }

    var symbolName: String {
        switch self {
        case .accessControl: return "lock.shield.fill"
        case .lifeSafety: return "smoke.fill"
        case .perimeter: return "door.left.hand.closed"
        case .cameras: return "video.fill"
        case .sirensAndEvents: return "light.beacon.max.fill"
        }
    }
}

/// Policy governing sensitive security actions (unlocking doors, disarming alarms, opening garages/gates) from Apple TV.
enum SecurityActionProtection: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case blocked
    case requireAppPIN
    case confirmOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blocked: return "Blocked (Safe)"
        case .requireAppPIN: return "Require App PIN"
        case .confirmOnly: return "Confirm Only"
        }
    }
}

/// Per-server configuration for the auto-generated Security Dashboard and emergency alerts.
struct HATVSecurityDashboardConfig: Codable, Equatable, Sendable {
    var isEnabled: Bool = true
    var sectionOrder: [SecuritySectionKind] = SecuritySectionKind.allCases
    var disabledSections: Set<SecuritySectionKind> = []
    var excludedEntityIDs: Set<String> = []
    var includedEntityIDs: Set<String> = []
    var excludedAreaIDs: Set<String> = []
    var featuredCameraIDs: [String] = []
    var collapseClearSensors: Bool = false
    var actionProtection: SecurityActionProtection = .blocked
    var autoAlertBannerEnabled: Bool = true
    var autoPiPOnLifeSafety: Bool = true
    var autoPiPOnAlarmTriggered: Bool = true
    var autoPiPOnDoorOpen: Bool = false

    /// Ensures any newly introduced sections are present in `sectionOrder`.
    var normalizedSectionOrder: [SecuritySectionKind] {
        var result = sectionOrder.filter { SecuritySectionKind.allCases.contains($0) }
        for kind in SecuritySectionKind.allCases where !result.contains(kind) {
            result.append(kind)
        }
        return result
    }

    var activeSections: [SecuritySectionKind] {
        normalizedSectionOrder.filter { !disabledSections.contains($0) }
    }
}

/// High-priority global banner displayed over any tab (including Ambient Mode) when a critical security/life-safety event triggers.
struct SecurityAlertBanner: Identifiable, Equatable, Sendable {
    let id = UUID()
    let entityID: String
    let title: String
    let subtitle: String
    let symbolName: String
    let isCritical: Bool
    let areaCameraID: String?
    let triggeredAt: Date
}

/// Deterministic, auto-discovered snapshot of all security-relevant Home Assistant entities.
struct SecurityDashboardSnapshot {
    let alarmPanels: [HAEntitySnapshot]
    let locks: [HAEntitySnapshot]
    let entryCovers: [HAEntitySnapshot]
    let lifeSafetySensors: [HAEntitySnapshot]
    /// Device health sensors (problem / tamper / safety): backups, plugs, hubs. Not life-safety.
    let systemHealthSensors: [HAEntitySnapshot]
    let perimeterOpenings: [HAEntitySnapshot]
    let motionSensors: [HAEntitySnapshot]
    let securityCameras: [HAEntitySnapshot]
    let sirens: [HAEntitySnapshot]
    let securityAutomations: [HAEntitySnapshot]

    var activeLifeSafetyAlerts: [HAEntitySnapshot] {
        lifeSafetySensors.filter(\.isActive)
    }

    var activeSystemProblems: [HAEntitySnapshot] {
        systemHealthSensors.filter(\.isActive)
    }

    var triggeredAlarms: [HAEntitySnapshot] {
        alarmPanels.filter { $0.state.lowercased() == "triggered" }
    }

    var activeSirens: [HAEntitySnapshot] {
        sirens.filter(\.isActive)
    }

    var hasCriticalAlert: Bool {
        !activeLifeSafetyAlerts.isEmpty || !triggeredAlarms.isEmpty || !activeSirens.isEmpty
    }

    var unlockedLocks: [HAEntitySnapshot] {
        locks.filter {
            let s = $0.state.lowercased()
            return s == "unlocked" || s == "open" || s == "jammed"
        }
    }

    var openCovers: [HAEntitySnapshot] {
        entryCovers.filter {
            let s = $0.state.lowercased()
            return s == "open" || s == "opening"
        }
    }

    var openPerimeterSensors: [HAEntitySnapshot] {
        perimeterOpenings.filter(\.isActive)
    }

    var activeMotionSensors: [HAEntitySnapshot] {
        motionSensors.filter(\.isActive)
    }

    var totalTrackedEntities: Int {
        alarmPanels.count + locks.count + entryCovers.count + lifeSafetySensors.count
            + perimeterOpenings.count + motionSensors.count + securityCameras.count
            + sirens.count + securityAutomations.count
    }

    var allTrackedEntityIDs: [String] {
        (alarmPanels + locks + entryCovers + lifeSafetySensors + perimeterOpenings + motionSensors + sirens)
            .map(\.entityID)
    }
}

/// Pure, deterministic entity classifier powering the auto-generated Security Dashboard.
enum SecurityDashboardDiscovery {
    /// Only hazards to people. `problem`, `tamper` and `safety` cover backups, plugs and hubs,
    /// so they go to the System group instead of inflating "Safety OK" and firing emergency banners.
    private static let lifeSafetyDeviceClasses: Set<String> = [
        "smoke", "carbon_monoxide", "gas", "moisture",
    ]
    private static let systemHealthDeviceClasses: Set<String> = [
        "problem", "tamper", "safety",
    ]
    private static let entryCoverDeviceClasses: Set<String> = [
        "garage", "gate", "door",
    ]
    private static let perimeterOpeningDeviceClasses: Set<String> = [
        "door", "garage_door", "window", "lock", "opening",
    ]
    private static let motionDeviceClasses: Set<String> = [
        "motion", "occupancy", "vibration", "presence", "sound",
    ]

    static func isLifeSafetySensor(_ snap: HAEntitySnapshot) -> Bool {
        guard snap.domain == .binarySensor else { return false }
        if let dc = snap.deviceClass?.lowercased(), !dc.isEmpty {
            return lifeSafetyDeviceClasses.contains(dc)
        }
        // Name matching only when Home Assistant gives no device class.
        let lower = snap.entityID.lowercased()
        return lower.contains("smoke")
            || lower.contains("carbon_monoxide")
            || lower.contains("co_detector")
            || lower.contains("water_leak")
            || lower.contains("gas_leak")
    }

    static func isSystemHealthSensor(_ snap: HAEntitySnapshot) -> Bool {
        guard snap.domain == .binarySensor, let dc = snap.deviceClass?.lowercased() else { return false }
        return systemHealthDeviceClasses.contains(dc)
    }

    static func isEntryCover(_ snap: HAEntitySnapshot) -> Bool {
        guard snap.domain == .cover else { return false }
        if let dc = snap.deviceClass?.lowercased(), entryCoverDeviceClasses.contains(dc) {
            return true
        }
        let lower = snap.entityID.lowercased()
        return lower.contains("garage") || lower.contains("gate")
    }

    static func isPerimeterOpening(_ snap: HAEntitySnapshot) -> Bool {
        guard snap.domain == .binarySensor else { return false }
        if let dc = snap.deviceClass?.lowercased(), perimeterOpeningDeviceClasses.contains(dc) {
            return true
        }
        return false
    }

    static func isMotionOrActivity(_ snap: HAEntitySnapshot) -> Bool {
        guard snap.domain == .binarySensor else { return false }
        if let dc = snap.deviceClass?.lowercased(), motionDeviceClasses.contains(dc) {
            return true
        }
        let lower = snap.entityID.lowercased()
        return lower.contains("doorbell") || lower.contains("visitor") || lower.contains("person")
    }

    @MainActor
    static func buildSnapshot(from store: AppStore) -> SecurityDashboardSnapshot {
        let config = store.securityDashboardConfig
        let securityLabelIDs: Set<String> = Set(
            store.labels
                .filter {
                    $0.labelID.lowercased().contains("security")
                        || $0.name.lowercased().contains("security")
                        || $0.name.lowercased().contains("alarm")
                }
                .map(\.labelID)
        )

        func isEligible(_ snap: HAEntitySnapshot) -> Bool {
            if config.includedEntityIDs.contains(snap.entityID) {
                return !config.excludedEntityIDs.contains(snap.entityID)
            }
            if config.excludedEntityIDs.contains(snap.entityID) {
                return false
            }
            if let reg = store.entityRegistry[snap.entityID],
               reg.disabledBy != nil || reg.hiddenBy != nil {
                return false
            }
            if let areaID = store.areaID(for: snap.entityID),
               config.excludedAreaIDs.contains(areaID) {
                return false
            }
            return true
        }

        let eligible = store.entities.values.filter(isEligible)

        let alarmPanels = eligible
            .filter { $0.domain == .alarmControlPanel }
            .sorted { alarmRank($0) < alarmRank($1) }

        let locks = eligible
            .filter { $0.domain == .lock }
            .sorted { lockRank($0) < lockRank($1) }

        let entryCovers = eligible
            .filter(isEntryCover)
            .sorted { ($0.state.lowercased() == "open" ? 0 : 1) < ($1.state.lowercased() == "open" ? 0 : 1) }

        let lifeSafetySensors = eligible
            .filter(isLifeSafetySensor)
            .sorted {
                if $0.isActive != $1.isActive { return $0.isActive }
                return $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending
            }

        let systemHealthSensors = eligible
            .filter(isSystemHealthSensor)
            .sorted {
                if $0.isActive != $1.isActive { return $0.isActive }
                return $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending
            }

        let perimeterOpenings = eligible
            .filter { !isLifeSafetySensor($0) && isPerimeterOpening($0) }
            .sorted {
                if $0.isActive != $1.isActive { return $0.isActive }
                return $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending
            }

        let motionSensors = eligible
            .filter { !isLifeSafetySensor($0) && !isPerimeterOpening($0) && isMotionOrActivity($0) }
            .sorted {
                if $0.isActive != $1.isActive { return $0.isActive }
                return ($0.lastChanged ?? .distantPast) > ($1.lastChanged ?? .distantPast)
            }

        let securityCameras: [HAEntitySnapshot] = {
            let visibleByID = Dictionary(uniqueKeysWithValues: store.visibleCameras.map { ($0.entityID, $0) })
            if !config.featuredCameraIDs.isEmpty {
                let picked = config.featuredCameraIDs.compactMap { visibleByID[$0] }
                if !picked.isEmpty { return picked }
            }
            if !store.favoriteCameras.isEmpty {
                return Array(store.favoriteCameras.prefix(6))
            }
            return Array(store.visibleCameras.prefix(4))
        }()

        let sirens = eligible
            .filter { $0.domain == .siren }
            .sorted {
                if $0.isActive != $1.isActive { return $0.isActive }
                return $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending
            }

        let securityAutomations = eligible
            .filter { snap in
                guard snap.domain == .scene || snap.domain == .script || snap.domain == .automation else {
                    return false
                }
                if config.includedEntityIDs.contains(snap.entityID) { return true }
                if let reg = store.entityRegistry[snap.entityID],
                   !securityLabelIDs.isDisjoint(with: reg.labels) {
                    return true
                }
                let lower = snap.entityID.lowercased()
                return lower.contains("security")
                    || lower.contains("alarm")
                    || lower.contains("goodnight")
                    || lower.contains("lock_up")
                    || lower.contains("away_mode")
            }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }

        return SecurityDashboardSnapshot(
            alarmPanels: alarmPanels,
            locks: locks,
            entryCovers: entryCovers,
            lifeSafetySensors: lifeSafetySensors,
            systemHealthSensors: systemHealthSensors,
            perimeterOpenings: perimeterOpenings,
            motionSensors: motionSensors,
            securityCameras: securityCameras,
            sirens: sirens,
            securityAutomations: securityAutomations
        )
    }

    private static func alarmRank(_ snap: HAEntitySnapshot) -> Int {
        switch snap.state.lowercased() {
        case "triggered": return 0
        case "pending", "arming": return 1
        case let s where s.hasPrefix("armed"): return 2
        case "disarmed": return 3
        default: return 4
        }
    }

    private static func lockRank(_ snap: HAEntitySnapshot) -> Int {
        switch snap.state.lowercased() {
        case "jammed": return 0
        case "unlocked", "open": return 1
        case "unlocking", "locking": return 2
        case "locked": return 3
        default: return 4
        }
    }
}
