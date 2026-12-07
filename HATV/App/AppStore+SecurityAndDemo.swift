import Foundation
import HATVLovelace
import HATVModels
import HATVNetworking

extension AppStore {
    // MARK: - Security & Guest-Room Mode

    func setSecurityAllowUnlocking(_ enabled: Bool) {
        securityAllowUnlocking = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.security.allowUnlocking.\(serverID)")
        }
    }

    func setSecurityViewOnlyMode(_ enabled: Bool) {
        securityViewOnlyMode = enabled
        if let serverID = activeServer?.id {
            defaults.set(enabled, forKey: "hatv.security.viewOnly.\(serverID)")
        }
    }

    private static let appPasscodeKeychainAccount = "hatv.security.appPasscode.global"

    func loadSavedAppPasscodePIN() -> String? {
        if let kcPin = try? credentialStore.loadToken(for: Self.appPasscodeKeychainAccount),
           kcPin.count == 4, kcPin.allSatisfy(\.isNumber) {
            return kcPin
        }
        // Seamless one-time migration from legacy UserDefaults storage into Keychain
        if let legacy = defaults.string(forKey: Self.appPasscodeKeychainAccount),
           legacy.count == 4, legacy.allSatisfy(\.isNumber) {
            try? credentialStore.save(token: legacy, for: Self.appPasscodeKeychainAccount)
            defaults.removeObject(forKey: Self.appPasscodeKeychainAccount)
            return legacy
        }
        return nil
    }

    func setAppPasscodePIN(_ pin: String?) {
        let trimmed = pin?.trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = (trimmed?.count == 4 && trimmed?.allSatisfy(\.isNumber) == true) ? trimmed : nil
        appPasscodePIN = valid
        defaults.removeObject(forKey: Self.appPasscodeKeychainAccount)
        if let valid {
            try? credentialStore.save(token: valid, for: Self.appPasscodeKeychainAccount)
        } else {
            try? credentialStore.deleteToken(for: Self.appPasscodeKeychainAccount)
            isAppLocked = false
        }
    }

    func lockAppIfPasscodeConfigured() {
        if let pin = appPasscodePIN, pin.count == 4 {
            activeOverlay = nil
            isAppLocked = true
        }
    }

    func unlockApp(with pin: String) -> Bool {
        guard let expected = appPasscodePIN else {
            isAppLocked = false
            return true
        }
        if pin == expected {
            isAppLocked = false
            return true
        }
        return false
    }

    /// Returns an error message if the service call is blocked by View-Only Mode or Security Unlock protection.
    func securityBlockReason(domain: String, service: String, entityIDs: [String]) -> String? {
        if securityViewOnlyMode {
            return "View-Only Mode is enabled. Turn it off in Settings → Security to control devices."
        }
        if !securityAllowUnlocking {
            let d = domain.lowercased()
            let s = service.lowercased()
            if d == "lock" && (s == "unlock" || s == "open") {
                return "Unlocking doors is disabled in Settings → Security."
            }
            if d == "alarm_control_panel" && s == "alarm_disarm" {
                return "Disarming alarms is disabled in Settings → Security."
            }
            if d == "cover" && (s == "open_cover" || s == "toggle" || s == "set_cover_position") {
                let touchesEntry = entityIDs.contains { eid in
                    let dc = entities[eid]?.deviceClass?.lowercased() ?? ""
                    return dc == "garage" || dc == "gate" || dc == "door"
                }
                if touchesEntry {
                    return "Opening garages and gates is disabled in Settings → Security."
                }
            }
            // Guard generic `homeassistant.toggle` / `turn_on` / `turn_off` calls targeting sensitive domains
            if d == "homeassistant" && (s == "toggle" || s == "turn_on" || s == "turn_off") {
                for eid in entityIDs {
                    guard let snap = entities[eid] else { continue }
                    if snap.domain == .lock {
                        return "Unlocking doors is disabled in Settings → Security."
                    }
                    if snap.domain == .alarmControlPanel {
                        return "Disarming alarms is disabled in Settings → Security."
                    }
                    if snap.domain == .cover {
                        let dc = snap.deviceClass?.lowercased() ?? ""
                        if dc == "garage" || dc == "gate" || dc == "door" {
                            return "Opening garages and gates is disabled in Settings → Security."
                        }
                    }
                }
            }
        }
        return nil
    }

    // MARK: - Interactive Sample Home (Demo Mode)

    func enterDemoMode() {
        isDemoMode = true
        connectionStatus = .connected(version: "2026.12.0")
        instanceConfig = SampleHomeProvider.makeInstanceConfig()
        floors = SampleHomeProvider.makeFloors()
        labels = SampleHomeProvider.makeLabels()
        areas = SampleHomeProvider.makeAreas()
        entityRegistry = SampleHomeProvider.makeEntityRegistry()
        entities = SampleHomeProvider.makeEntities()
        entitiesRevision &+= 1
        lastEntitiesUpdatedAt = .now
        dashboards = [.defaultOverview]
        selectedDashboard = .defaultOverview
        lovelaceConfig = SampleHomeProvider.makeDashboardConfig()
        selectedViewIndex = 0
        subviewIndexStack = []
        weatherForecastCache["weather.home#daily"] = SampleHomeProvider.makeWeatherForecast()
        phase = .ready
    }

    func exitDemoMode() {
        isDemoMode = false
        entities = [:]
        areas = []
        floors = []
        labels = []
        lovelaceConfig = nil
        connectionStatus = .disconnected
        phase = .onboarding
    }

    /// Simulates Home Assistant Assist locally when running in Sample Home Demo Mode.
    func handleDemoAssistPrompt(_ rawText: String) -> String {
        let lower = rawText.lowercased()
        if lower.contains("light") {
            let turnOff = lower.contains("off")
            let lights = entities.values.filter { $0.domain == .light }.map(\.entityID)
            handleDemoServiceCall(domain: "light", service: turnOff ? "turn_off" : "turn_on", entityIDs: lights, data: [:])
            return turnOff ? "Turned off all Sample Home lights." : "Turned on the Sample Home lights."
        }
        if lower.contains("temperature") || lower.contains("climate") || lower.contains("thermostat") {
            let temp = entities["climate.living_room"]?.attributes["current_temperature"]?.doubleValue ?? 21.4
            return "The Living Room thermostat is currently at \(temp.formatted(.number.precision(.fractionLength(1))))°C."
        }
        if lower.contains("timer") {
            let rem = entities["timer.pasta_dinner"]?.timerFormattedRemaining() ?? "idle"
            return "Pasta Dinner timer status: \(rem)."
        }
        return "Sample Home Assist heard “\(rawText)”. Connect your Home Assistant server in Settings → Servers & Pairing for live Assist pipelines."
    }

    /// Simulates Home Assistant service calls locally when running in Sample Home Demo Mode.
    func handleDemoServiceCall(domain: String, service: String, entityIDs: [String], data: HAJSONObject) {
        for eid in entityIDs {
            guard let snap = entities[eid] else { continue }
            var newState = snap.state
            var newAttrs = snap.attributes
            let effectiveDomain = (domain.lowercased() == "homeassistant") ? snap.domain.rawValue.lowercased() : domain.lowercased()

            switch effectiveDomain {
            case "light", "switch", "fan", "input_boolean":
                switch service.lowercased() {
                case "turn_on":
                    newState = "on"
                    if let pct = data["brightness_pct"]?.doubleValue {
                        newAttrs["brightness"] = .number((pct / 100.0) * 255.0)
                    }
                    if let fanPct = data["percentage"]?.doubleValue {
                        newAttrs["percentage"] = .number(fanPct)
                    }
                case "turn_off":
                    newState = "off"
                case "toggle":
                    newState = snap.isActive ? "off" : "on"
                default:
                    break
                }
            case "lock":
                if service.lowercased() == "toggle" {
                    newState = snap.state == "locked" ? "unlocked" : "locked"
                } else {
                    newState = service.lowercased() == "unlock" ? "unlocked" : "locked"
                }
            case "cover":
                switch service.lowercased() {
                case "open_cover":
                    newState = "open"
                    newAttrs["current_position"] = .number(100)
                case "close_cover":
                    newState = "closed"
                    newAttrs["current_position"] = .number(0)
                case "set_cover_position":
                    let pos = data["position"]?.doubleValue ?? 50
                    newAttrs["current_position"] = .number(pos)
                    newState = pos > 0 ? "open" : "closed"
                default:
                    newState = snap.state == "open" ? "closed" : "open"
                }
            case "climate":
                if let temp = data["temperature"]?.doubleValue {
                    newAttrs["temperature"] = .number(temp)
                }
                if let mode = data["hvac_mode"]?.stringValue {
                    newState = mode
                }
            case "media_player":
                switch service.lowercased() {
                case "media_play_pause", "toggle":
                    newState = snap.state == "playing" ? "paused" : "playing"
                case "volume_set":
                    if let vol = data["volume_level"]?.doubleValue {
                        newAttrs["volume_level"] = .number(vol)
                    }
                default:
                    break
                }
            case "timer":
                switch service.lowercased() {
                case "start":
                    newState = "active"
                    let secs = snap.timerRemainingSeconds() ?? 900
                    newAttrs["finishes_at"] = .string(ISO8601DateFormatter().string(from: Date().addingTimeInterval(TimeInterval(secs))))
                case "pause":
                    newState = "paused"
                    if let rem = snap.timerFormattedRemaining() {
                        newAttrs["remaining"] = .string(rem)
                    }
                case "cancel", "finish":
                    newState = "idle"
                    newAttrs["remaining"] = .string("0:00:00")
                default:
                    break
                }
            case "alarm_control_panel":
                if service.lowercased() == "alarm_disarm" {
                    newState = "disarmed"
                } else if service.lowercased() == "alarm_arm_home" {
                    newState = "armed_home"
                } else if service.lowercased() == "alarm_arm_away" {
                    newState = "armed_away"
                }
            default:
                break
            }

            entities[eid] = HAEntitySnapshot(
                entityID: snap.entityID,
                state: newState,
                attributes: newAttrs,
                lastChanged: .now,
                lastUpdated: .now
            )
        }
        entitiesRevision &+= 1
        lastEntitiesUpdatedAt = .now
    }

    // MARK: - Per-Dashboard Appearance Overrides

    var currentDashboardColumnOverride: Int? {
        _ = entitiesRevision
        let serverID = activeServer?.id ?? (isDemoMode ? "demo" : nil)
        guard let serverID else { return nil }
        let val = defaults.integer(forKey: "hatv.dashboard.cols.\(serverID).\(selectedDashboard.id)")
        return val > 0 ? val : nil
    }

    func setCurrentDashboardColumnOverride(_ columns: Int?) {
        let serverID = activeServer?.id ?? (isDemoMode ? "demo" : nil)
        guard let serverID else { return }
        let key = "hatv.dashboard.cols.\(serverID).\(selectedDashboard.id)"
        if let columns, columns > 0 {
            defaults.set(columns, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        entitiesRevision &+= 1
    }

    func resetAppearanceToMatchHomeAssistant() {
        setBackgroundPreset(.haDefault)
        setServerThemeSelection(AppStore.followHAServerThemeSentinel)
        setPinnedGlobalWallpaper(nil)
        setCardGlassOpacity(nil)
        setWallpaperDimming(0.14)
        setCurrentDashboardColumnOverride(nil)
    }

    // MARK: - Dashboard Compatibility / Import Report

    struct DashboardImportReport {
        let dashboardTitle: String
        let urlPath: String
        let viewCount: Int
        let totalCards: Int
        let customCardCounts: [(type: String, count: Int)]
        let unsupportedCustomTypes: [String]
    }

    func buildCurrentDashboardReport() -> DashboardImportReport {
        let views = lovelaceConfig?.views ?? []
        var totalCards = 0
        var customCounts: [String: Int] = [:]
        var unsupported: Set<String> = []

        func inspect(_ cards: [LovelaceCardConfig]) {
            for c in cards {
                totalCards += 1
                if c.rawType.lowercased().hasPrefix("custom:") {
                    customCounts[c.rawType, default: 0] += 1
                }
                if case .custom(let raw) = c.kind {
                    unsupported.insert(raw)
                }
                if !c.childCards.isEmpty {
                    inspect(c.childCards)
                }
            }
        }

        for view in views {
            inspect(view.cards)
            for sec in view.sections {
                inspect(sec.cards)
            }
        }

        return DashboardImportReport(
            dashboardTitle: displayTitle(for: selectedDashboard),
            urlPath: selectedDashboard.urlPath.isEmpty ? "default" : selectedDashboard.urlPath,
            viewCount: views.count,
            totalCards: totalCards,
            customCardCounts: customCounts.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 },
            unsupportedCustomTypes: unsupported.sorted()
        )
    }
}
