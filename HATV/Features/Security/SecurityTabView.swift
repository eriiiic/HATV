import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Auto-generated, Settings-configurable Apple TV Security Command Center.
/// Auto-discovers alarm panels, locks, garage/gate covers, smoke/CO/gas/water/tamper life-safety sensors,
/// doors/windows/motion perimeter sensors, live security cameras, sirens, security scenes, and recent events.
struct SecurityTabView: View {
    @Environment(\.haTheme) private var theme
    @Bindable var store: AppStore

    var body: some View {
        let _ = store.entitiesRevision
        let snapshot = SecurityDashboardDiscovery.buildSnapshot(from: store)
        let config = store.securityDashboardConfig

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // 1. Hero Alarm & Security Command Bar (Full-Width Native Liquid Glass)
                    securityHeroBar(snapshot: snapshot)

                    // 2. Hoisted Critical Alerts (Only Shown When Smoke/CO/Gas/Leak/Tamper/Alarm/Siren Active)
                    if snapshot.hasCriticalAlert {
                        criticalAlertsBanner(snapshot: snapshot)
                    }

                    if snapshot.totalTrackedEntities == 0 {
                        HATVEmptyStateView(
                            symbolName: "shield.lefthalf.filled",
                            title: "No Security Devices Discovered",
                            message: "Add alarm panels, locks, smoke/leak sensors, door/window contacts, or cameras in Home Assistant — HATV automatically populates this Security dashboard.",
                            actionTitle: "Customize Security",
                            action: { store.activeOverlay = .securityManage }
                        )
                    } else {
                        // 3. Configurable Ordered Sections
                        ForEach(config.activeSections) { section in
                            sectionView(for: section, snapshot: snapshot, config: config)
                        }
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .background {
                HATVAppBackgroundView(store: store)
            }
        }
        .task(id: snapshot.allTrackedEntityIDs.joined(separator: ",")) {
            let ids = Array(snapshot.allTrackedEntityIDs.prefix(24))
            if !ids.isEmpty {
                await store.loadLogbookIfNeeded(for: ids, hours: 24)
            }
        }
    }

    // MARK: - Hero Alarm & Access Control Stage

    private func securityHeroBar(snapshot: SecurityDashboardSnapshot) -> some View {
        let primaryAlarm = snapshot.alarmPanels.first
        let alarmState = primaryAlarm?.state.lowercased() ?? ""
        let isArmed = alarmState.hasPrefix("armed")
        let openCount = snapshot.unlockedLocks.count + snapshot.openCovers.count + snapshot.openPerimeterSensors.count

        let statusTint: Color = {
            if snapshot.hasCriticalAlert { return .haError }
            if openCount > 0 { return .haWarning }
            if isArmed || (!snapshot.locks.isEmpty && snapshot.unlockedLocks.isEmpty) { return .haSuccess }
            return theme.primaryAccent
        }()

        let statusSymbol: String = {
            if snapshot.hasCriticalAlert { return "exclamationmark.shield.fill" }
            if openCount > 0 { return "shield.lefthalf.filled" }
            if isArmed { return "lock.shield.fill" }
            return "checkmark.shield.fill"
        }()

        let headline: String = {
            if let smoke = snapshot.activeLifeSafetyAlerts.first {
                return "\(smoke.friendlyName) Triggered"
            }
            if !snapshot.triggeredAlarms.isEmpty {
                return "Alarm Triggered"
            }
            if !snapshot.activeSirens.isEmpty {
                return "Siren Active"
            }
            if let primaryAlarm {
                return primaryAlarm.formattedState
            }
            if openCount > 0 {
                return "\(openCount) Entry \(openCount == 1 ? "Point" : "Points") Open"
            }
            return "Home Secured"
        }()

        let summaryParts: [String] = [
            snapshot.locks.isEmpty ? nil : "\(snapshot.locks.count - snapshot.unlockedLocks.count)/\(snapshot.locks.count) Locks Secured",
            snapshot.lifeSafetySensors.isEmpty ? nil : (snapshot.activeLifeSafetyAlerts.isEmpty ? "\(snapshot.lifeSafetySensors.count) Safety OK" : "\(snapshot.activeLifeSafetyAlerts.count) Safety Alert"),
            snapshot.securityCameras.isEmpty ? nil : "\(snapshot.securityCameras.count) Cameras Live",
            snapshot.openPerimeterSensors.isEmpty ? nil : "\(snapshot.openPerimeterSensors.count) Open",
        ].compactMap { $0 }

        return HStack(spacing: 24) {
            Image(systemName: statusSymbol)
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(statusTint)
                .symbolRenderingMode(.hierarchical)

            VStack(alignment: .leading, spacing: 6) {
                Text(headline)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)

                Text(summaryParts.isEmpty ? "Security Command Center" : summaryParts.joined(separator: " · "))
                    .font(HATypography.callout)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 1)
                    .lineLimit(1)
            }

            Spacer()

            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    if let primaryAlarm {
                        if isArmed || alarmState == "triggered" || alarmState == "pending" {
                            Button {
                                if primaryAlarm.attributes["code_format"]?.stringValue != nil {
                                    store.moreInfoPresentation = .init(entityID: primaryAlarm.entityID)
                                } else {
                                    store.requestConfirmation(
                                        title: "Disarm \(primaryAlarm.friendlyName)?",
                                        message: "Confirm disarming your alarm from Apple TV.",
                                        confirmTitle: "Disarm",
                                        isDestructive: true
                                    ) {
                                        await store.callService(domain: "alarm_control_panel", service: "alarm_disarm", entityIDs: [primaryAlarm.entityID])
                                    }
                                }
                            } label: {
                                Label("Disarm", systemImage: "shield.slash.fill")
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haWarning, minHeight: 66))
                        } else {
                            Button {
                                if primaryAlarm.attributes["code_format"]?.stringValue != nil && (primaryAlarm.attributes["code_arm_required"]?.boolValue ?? true) {
                                    store.moreInfoPresentation = .init(entityID: primaryAlarm.entityID)
                                } else {
                                    Task {
                                        await store.callService(domain: "alarm_control_panel", service: "alarm_arm_home", entityIDs: [primaryAlarm.entityID])
                                    }
                                }
                            } label: {
                                Label("Arm Home", systemImage: "lock.shield.fill")
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haSuccess, minHeight: 66))
                        }
                    }

                    if !snapshot.unlockedLocks.isEmpty {
                        Button {
                            let ids = snapshot.unlockedLocks.map(\.entityID)
                            Task {
                                await store.callService(domain: "lock", service: "lock", entityIDs: ids)
                            }
                        } label: {
                            Label("Lock All (\(snapshot.unlockedLocks.count))", systemImage: "lock.fill")
                        }
                        .buttonStyle(HATVGlassControlButtonStyle(isSelected: true, tint: .haPrimary, minHeight: 66))
                    }

                    if !snapshot.securityCameras.isEmpty {
                        Button {
                            store.presentMosaic(cameraList: snapshot.securityCameras.map(\.entityID))
                        } label: {
                            Image(systemName: "square.grid.2x2.fill")
                        }
                        .buttonStyle(HATVGlassIconButtonStyle(size: 66))
                        .accessibilityLabel("Open Security Camera Mosaic")
                    }

                    Button {
                        store.activeOverlay = .securityManage
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .buttonStyle(HATVGlassIconButtonStyle(size: 66))
                    .accessibilityLabel("Customize Security Dashboard")
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        // Content-layer header hosting glass buttons: material panel, not glass-on-glass.
        .haPanelSurface(cornerRadius: 28, tint: statusTint.opacity(0.32))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(statusTint.opacity(0.45), lineWidth: 1.5)
        }
        .focusSection()
    }

    // MARK: - Hoisted Critical Safety Alerts

    private func criticalAlertsBanner(snapshot: SecurityDashboardSnapshot) -> some View {
        let alerts = snapshot.activeLifeSafetyAlerts + snapshot.triggeredAlarms + snapshot.activeSirens
        return VStack(spacing: 12) {
            ForEach(alerts) { alert in
                let areaName = store.areaName(for: alert.entityID)
                let areaCamera = store.areaCamera(for: alert.entityID)
                HStack(spacing: 18) {
                    Image(systemName: HAIconResolver.symbolName(for: alert))
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Color.white)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(alert.friendlyName)
                            .font(HATypography.sectionTitle)
                            .foregroundStyle(Color.white)
                        Text([areaName, alert.formattedState, alert.lastChanged.map { "Active \($0.formatted(.relative(presentation: .named)))" }].compactMap { $0 }.joined(separator: " · "))
                            .font(HATypography.callout)
                            .foregroundStyle(Color.white.opacity(0.85))
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            if alert.domain == .siren {
                                Button {
                                    Task {
                                        await store.callService(domain: "siren", service: "turn_off", entityIDs: [alert.entityID])
                                    }
                                } label: {
                                    Label("Silence Siren", systemImage: "speaker.slash.fill")
                                }
                                .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haWarning, minHeight: 60))
                            }

                            if let cam = areaCamera {
                                Button {
                                    store.presentCamera(entityID: cam.entityID, within: store.visibleCameras.map(\.entityID))
                                } label: {
                                    Label("View Camera", systemImage: "video.fill")
                                }
                                .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 60))
                            }

                            Button {
                                store.moreInfoPresentation = .init(entityID: alert.entityID)
                            } label: {
                                Label("Inspect", systemImage: "info.circle")
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(minHeight: 60))
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .haPanelSurface(cornerRadius: 22, tint: Color.haError.opacity(0.65))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.haError, lineWidth: 2)
                }
            }
        }
        .focusSection()
    }

    // MARK: - Section Router

    @ViewBuilder
    private func sectionView(
        for section: SecuritySectionKind,
        snapshot: SecurityDashboardSnapshot,
        config: HATVSecurityDashboardConfig
    ) -> some View {
        switch section {
        case .accessControl:
            if !snapshot.alarmPanels.isEmpty || !snapshot.locks.isEmpty || !snapshot.entryCovers.isEmpty {
                accessControlSection(snapshot: snapshot)
            }
        case .lifeSafety:
            if !snapshot.lifeSafetySensors.isEmpty {
                lifeSafetySection(snapshot: snapshot, collapseWhenClear: config.collapseClearSensors)
            }
            if !snapshot.systemHealthSensors.isEmpty {
                systemHealthSection(snapshot: snapshot)
            }
        case .perimeter:
            if !snapshot.perimeterOpenings.isEmpty || !snapshot.motionSensors.isEmpty {
                perimeterSection(snapshot: snapshot, collapseWhenClear: config.collapseClearSensors)
            }
        case .cameras:
            if !snapshot.securityCameras.isEmpty {
                camerasSection(snapshot: snapshot)
            }
        case .sirensAndEvents:
            sirensAndEventsSection(snapshot: snapshot)
        }
    }

    // MARK: - Section 1: Access Control

    private func accessControlSection(snapshot: SecurityDashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Access Control",
                symbol: "lock.shield.fill",
                subtitle: "\(snapshot.alarmPanels.count) alarm · \(snapshot.locks.count) locks · \(snapshot.entryCovers.count) entry covers"
            )

            ForEach(snapshot.alarmPanels) { panel in
                AlarmControlView(entity: panel, store: store)
            }

            let accessEntities = snapshot.locks + snapshot.entryCovers
            if !accessEntities.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 340, maximum: 480), spacing: 16)],
                    spacing: 16
                ) {
                    ForEach(accessEntities) { entity in
                        securityAccessTile(entity: entity)
                    }
                }
                .focusSection()
            }
        }
    }

    private func securityAccessTile(entity: HAEntitySnapshot) -> some View {
        let isLock = entity.domain == .lock
        let isUnlockedOrOpen: Bool = {
            let s = entity.state.lowercased()
            if isLock { return s == "unlocked" || s == "open" || s == "jammed" }
            return s == "open" || s == "opening"
        }()
        let isJammed = entity.state.lowercased() == "jammed"
        let accent: Color = isJammed ? .haError : (isUnlockedOrOpen ? .haWarning : .haSuccess)

        return Button {
            handleAccessTileTap(entity: entity, isUnlockedOrOpen: isUnlockedOrOpen)
        } label: {
            HStack(spacing: 16) {
                Circle()
                    .fill(accent.opacity(0.24))
                    .frame(width: 54, height: 54)
                    .overlay {
                        Image(systemName: HAIconResolver.symbolName(for: entity))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(entity.friendlyName)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text([store.areaName(for: entity.entityID), entity.formattedState].compactMap { $0 }.joined(separator: " · "))
                        .font(HATypography.caption)
                        .foregroundStyle(isUnlockedOrOpen ? accent : Color.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(isLock ? (isUnlockedOrOpen ? "Lock" : "Unlock") : (isUnlockedOrOpen ? "Close" : "Open"))
                    .font(HATypography.toolbarBadge)
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(accent.opacity(0.32), in: Capsule())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(minHeight: 88)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 20, fillOpacity: isUnlockedOrOpen ? 0.14 : 0.06))
        .contextMenu {
            Button {
                store.moreInfoPresentation = .init(entityID: entity.entityID)
            } label: {
                Label("Details & History", systemImage: "info.circle")
            }
        }
    }

    private func handleAccessTileTap(entity: HAEntitySnapshot, isUnlockedOrOpen: Bool) {
        if entity.domain == .lock {
            if isUnlockedOrOpen {
                Task { await store.callService(domain: "lock", service: "lock", entityIDs: [entity.entityID]) }
            } else {
                store.requestConfirmation(
                    title: "Unlock \(entity.friendlyName)?",
                    message: "Confirm unlocking \(entity.friendlyName) from Apple TV.",
                    confirmTitle: "Unlock",
                    isDestructive: true
                ) {
                    await store.callService(domain: "lock", service: "unlock", entityIDs: [entity.entityID])
                }
            }
        } else if entity.domain == .cover {
            if isUnlockedOrOpen {
                Task { await store.callService(domain: "cover", service: "close_cover", entityIDs: [entity.entityID]) }
            } else {
                store.requestConfirmation(
                    title: "Open \(entity.friendlyName)?",
                    message: "Confirm opening \(entity.friendlyName) from Apple TV.",
                    confirmTitle: "Open",
                    isDestructive: true
                ) {
                    await store.callService(domain: "cover", service: "open_cover", entityIDs: [entity.entityID])
                }
            }
        }
    }

    // MARK: - Section 2: Life-Safety Sensors

    private func lifeSafetySection(snapshot: SecurityDashboardSnapshot, collapseWhenClear: Bool) -> some View {
        let allClear = snapshot.activeLifeSafetyAlerts.isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Life-Safety Sensors",
                symbol: "smoke.fill",
                subtitle: allClear
                    ? "All \(snapshot.lifeSafetySensors.count) smoke, CO, gas and leak sensors clear"
                    : "\(snapshot.activeLifeSafetyAlerts.count) active alert\(snapshot.activeLifeSafetyAlerts.count == 1 ? "" : "s")"
            )

            if allClear && collapseWhenClear {
                HATVPanel(cornerRadius: 20, tint: Color.haSuccess.opacity(0.24), paddingHorizontal: 22, paddingVertical: 16) {
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.haSuccess)
                        Text("All \(snapshot.lifeSafetySensors.count) Life-Safety Sensors Clear")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                        Spacer()
                        Text("Smoke · CO · Gas · Leak")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }
                .haFocusableReadingSurface(cornerRadius: 20)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 290, maximum: 420), spacing: 14)],
                    spacing: 14
                ) {
                    ForEach(snapshot.lifeSafetySensors) { sensor in
                        securitySensorTile(sensor: sensor, alertTint: .haError, clearTint: .haSuccess)
                    }
                }
                .focusSection()
            }
        }
    }

    // MARK: - Section 2b: System (device problem / tamper)

    /// Backups, plugs and hubs report `problem` or `tamper`. They matter, but they aren't hazards,
    /// so only the ones with a problem are listed; the rest collapse to one line.
    private func systemHealthSection(snapshot: SecurityDashboardSnapshot) -> some View {
        let problems = snapshot.activeSystemProblems
        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "System",
                symbol: "wrench.and.screwdriver.fill",
                subtitle: problems.isEmpty
                    ? "No device problems · \(snapshot.systemHealthSensors.count) checked"
                    : "\(problems.count) device problem\(problems.count == 1 ? "" : "s")"
            )

            if !problems.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 290, maximum: 420), spacing: 14)],
                    spacing: 14
                ) {
                    ForEach(problems) { sensor in
                        securitySensorTile(sensor: sensor, alertTint: .haWarning, clearTint: .secondary)
                    }
                }
                .focusSection()
            }
        }
    }

    // MARK: - Section 3: Perimeter & Entry

    private func perimeterSection(snapshot: SecurityDashboardSnapshot, collapseWhenClear: Bool) -> some View {
        let openDoors = snapshot.openPerimeterSensors
        let activeMotion = snapshot.activeMotionSensors
        let allClear = openDoors.isEmpty && activeMotion.isEmpty

        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Perimeter & Entry",
                symbol: "door.left.hand.closed",
                subtitle: allClear
                    ? "All \(snapshot.perimeterOpenings.count) openings closed · \(snapshot.motionSensors.count) motion sensors idle"
                    : "\(openDoors.count) open · \(activeMotion.count) motion active"
            )

            if allClear && collapseWhenClear {
                HATVPanel(cornerRadius: 20, tint: Color.haSuccess.opacity(0.18), paddingHorizontal: 22, paddingVertical: 16) {
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color.haSuccess)
                        Text("All \(snapshot.perimeterOpenings.count) Doors & Windows Closed · No Motion Detected")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                        Spacer()
                    }
                }
                .haFocusableReadingSurface(cornerRadius: 20)
            } else {
                let combined = snapshot.perimeterOpenings + snapshot.motionSensors
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 280, maximum: 400), spacing: 14)],
                    spacing: 14
                ) {
                    ForEach(combined) { sensor in
                        securitySensorTile(sensor: sensor, alertTint: .haWarning, clearTint: .secondary)
                    }
                }
                .focusSection()
            }
        }
    }

    private func securitySensorTile(sensor: HAEntitySnapshot, alertTint: Color, clearTint: Color) -> some View {
        let isAlert = sensor.isActive
        let accent = isAlert ? alertTint : clearTint

        return Button {
            store.moreInfoPresentation = .init(entityID: sensor.entityID)
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(isAlert ? accent.opacity(0.26) : Color.primary.opacity(0.08))
                    .frame(width: 46, height: 46)
                    .overlay {
                        Image(systemName: HAIconResolver.symbolName(for: sensor))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(isAlert ? accent : Color.secondary)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.readableName(sensor.friendlyName))
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text([store.areaName(for: sensor.entityID), sensor.formattedState].compactMap { $0 }.joined(separator: " · "))
                        .font(HATypography.caption)
                        .foregroundStyle(isAlert ? accent : Color.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        // Clear tiles use the normal card fill so text stays readable on Light cards and bright wallpapers.
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isAlert ? accent : .haPrimary, cornerRadius: 18))
    }

    /// Turns entity-style names ("Door_Ch_Bleue_contact") into words ("Door Ch Bleue contact").
    static func readableName(_ name: String) -> String {
        name.replacingOccurrences(of: "_", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    // MARK: - Section 4: Live Security Cameras

    private func camerasSection(snapshot: SecurityDashboardSnapshot) -> some View {
        let cams = snapshot.securityCameras
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader(
                    title: "Security Cameras",
                    symbol: "video.fill",
                    subtitle: "\(cams.count) live feed\(cams.count == 1 ? "" : "s")"
                )
                Spacer()
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            store.presentMosaic(cameraList: cams.map(\.entityID))
                        } label: {
                            Label("Security Mosaic", systemImage: "square.grid.2x2.fill")
                        }
                        .buttonStyle(HATVGlassControlButtonStyle(isSelected: true, tint: .haPrimary, minHeight: 54))

                        if cams.count > 1, let first = cams.first {
                            Button {
                                store.presentCamera(entityID: first.entityID, within: cams.map(\.entityID), autoCycle: true)
                            } label: {
                                Label("Patrol", systemImage: "repeat")
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(minHeight: 54))
                        }
                    }
                }
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 460, maximum: 580), spacing: 20)],
                spacing: 20
            ) {
                ForEach(cams) { cam in
                    CameraWallTileView(
                        camera: cam,
                        areaName: store.areaName(for: cam.entityID),
                        isFavorite: store.favoriteCameraIDs.contains(cam.entityID),
                        store: store,
                        onSelect: {
                            store.presentCamera(entityID: cam.entityID, within: cams.map(\.entityID))
                        },
                        onToggleFavorite: {
                            store.toggleFavoriteCamera(cam.entityID)
                        },
                        onHide: {
                            store.setCameraHidden(cam.entityID, hidden: true)
                        }
                    )
                }
            }
            .focusSection()
        }
    }

    // MARK: - Section 5: Sirens, Security Scenes & 24h Events

    private func sirensAndEventsSection(snapshot: SecurityDashboardSnapshot) -> some View {
        let recentEvents = resolvedSecurityEvents(snapshot: snapshot)
        return VStack(alignment: .leading, spacing: 16) {
            if !snapshot.sirens.isEmpty || !snapshot.securityAutomations.isEmpty {
                sectionHeader(
                    title: "Sirens & Security Scenes",
                    symbol: "light.beacon.max.fill",
                    subtitle: "Quick security actions and emergency sirens"
                )

                GlassEffectContainer(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(snapshot.sirens) { siren in
                                Button {
                                    if siren.isActive {
                                        Task { await store.callService(domain: "siren", service: "turn_off", entityIDs: [siren.entityID]) }
                                    } else {
                                        store.requestConfirmation(
                                            title: "Sound \(siren.friendlyName)?",
                                            message: "This activates your indoor/outdoor security siren immediately.",
                                            confirmTitle: "Sound Siren",
                                            isDestructive: true
                                        ) {
                                            await store.callService(domain: "siren", service: "turn_on", entityIDs: [siren.entityID])
                                        }
                                    }
                                } label: {
                                    Label(
                                        siren.isActive ? "Silence \(siren.friendlyName)" : siren.friendlyName,
                                        systemImage: siren.isActive ? "speaker.slash.fill" : "light.beacon.max.fill"
                                    )
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: siren.isActive, tint: .haError, minHeight: 60))
                            }

                            ForEach(snapshot.securityAutomations) { action in
                                Button {
                                    Task {
                                        switch action.domain {
                                        case .scene:
                                            await store.callService(domain: "scene", service: "turn_on", entityIDs: [action.entityID])
                                        case .script:
                                            await store.callService(domain: "script", service: "turn_on", entityIDs: [action.entityID])
                                        case .automation:
                                            await store.callService(domain: "automation", service: "trigger", entityIDs: [action.entityID])
                                        default:
                                            break
                                        }
                                    }
                                } label: {
                                    Label(action.friendlyName, systemImage: HAIconResolver.symbolName(for: action))
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(tint: .haPrimary, minHeight: 60))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .focusSection()
            }

            if !recentEvents.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(
                        title: "Recent Security Events",
                        symbol: "clock.arrow.circlepath",
                        subtitle: "Last 24 hours across locks, alarms & sensors"
                    )

                    HACardSurface(cornerRadius: 20, padding: 20) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(recentEvents.prefix(8).enumerated()), id: \.offset) { idx, entry in
                                HStack(spacing: 14) {
                                    Circle()
                                        .fill(Color.haPrimary.opacity(0.85))
                                        .frame(width: 8, height: 8)
                                    Text(entry.name)
                                        .font(HATypography.callout)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    Text(entry.detail)
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(entry.when, style: .relative)
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                if idx < min(recentEvents.count, 8) - 1 {
                                    Divider().overlay(Color.white.opacity(0.08))
                                }
                            }
                        }
                    }
                    .haFocusableReadingSurface(cornerRadius: 20)
                }
            }
        }
    }

    private struct SecurityEventRow {
        let name: String
        let detail: String
        let when: Date
    }

    private func resolvedSecurityEvents(snapshot: SecurityDashboardSnapshot) -> [SecurityEventRow] {
        let ids = Array(snapshot.allTrackedEntityIDs.prefix(24))
        let cacheKey = ids.sorted().joined(separator: ",")
        if let cached = store.logbookCache[cacheKey], !cached.isEmpty {
            return cached.prefix(8).map {
                SecurityEventRow(
                    name: $0.name,
                    detail: $0.message ?? ($0.state.map { "changed to \($0)" } ?? "updated"),
                    when: $0.when
                )
            }
        }
        // Fallback live timeline sorted by most recent state change
        return (snapshot.alarmPanels + snapshot.locks + snapshot.entryCovers + snapshot.lifeSafetySensors + snapshot.perimeterOpenings + snapshot.motionSensors)
            .compactMap { snap -> SecurityEventRow? in
                guard let changed = snap.lastChanged else { return nil }
                return SecurityEventRow(name: snap.friendlyName, detail: snap.formattedState, when: changed)
            }
            .sorted { $0.when > $1.when }
    }

    // MARK: - Section Header

    private func sectionHeader(title: String, symbol: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.haPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(HATypography.sectionTitle)
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 1)
                Text(subtitle)
                    .font(HATypography.caption)
                    .foregroundStyle(Color.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 1)
            }
        }
        // One dark backdrop for the whole header on bright wallpapers.
        .modifier(HATVWallpaperBackdrop(isActive: theme.brightWallpaper))
    }
}
