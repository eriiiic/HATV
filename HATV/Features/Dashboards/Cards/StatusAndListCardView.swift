import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import HATVNetworking
import SwiftUI

/// Renders Home Assistant `alarm-panel`, `logbook`, `todo-list` / `shopping-list`,
/// `custom:horizon-card` / `custom:sun-card`, and `custom:meteoalarm-card` (including Météo-France Vigilance).
struct StatusAndListCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        switch card.kind {
        case .alarmPanel:
            alarmPanelCard
        case .logbook:
            logbookCard
        case .todoList:
            todoListCard
        case .horizonCard:
            horizonCard
        default:
            meteoAlarmCard
        }
    }

    // MARK: - Alarm Panel (`hui-alarm-panel-card`)

    @ViewBuilder
    private var alarmPanelCard: some View {
        let entityID = card.entityID
            ?? store.entities.values.first(where: { $0.domain == .alarmControlPanel })?.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let stateLower = entity?.state.lowercased() ?? "disarmed"
        let isDisarmed = stateLower == "disarmed"
        let isTriggered = stateLower == "triggered"
        let accent: Color = isTriggered ? .haError : (isDisarmed ? .haSuccess : .haWarning)
        let configuredStates = Set(
            (card.raw["states"]?.arrayValue?.compactMap(\.stringValue) ?? ["arm_home", "arm_away"])
                .map { $0.lowercased() }
        )
        let requiresCodeForArm = entity?.attributes["code_arm_required"]?.boolValue == true
        let requiresCodeForDisarm = entity?.attributes["code_format"]?.stringValue != nil
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Alarm"

        HACardSurface(tint: isTriggered ? .haError : nil) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(accent.opacity(0.20))
                        .frame(width: 40, height: 40)
                        .overlay {
                            Image(systemName: isDisarmed ? "shield.slash.fill" : "checkmark.shield.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(accent)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(resolvedTitle)
                            .font(HATypography.cardTitle)
                            .lineLimit(1)
                        Text(entity?.formattedState ?? "Disarmed")
                            .font(HATypography.tileSecondary)
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    if let entityID {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entityID)
                        } label: {
                            Image(systemName: "keypad.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: accent))
                        .accessibilityLabel("Open \(resolvedTitle) keypad")
                    }
                }

                if let entityID {
                    HStack(spacing: 8) {
                        alarmModeButton(
                            "Disarm",
                            service: "alarm_disarm",
                            active: isDisarmed,
                            tint: .haSuccess,
                            entityID: entityID,
                            friendlyName: resolvedTitle,
                            needsPINPad: requiresCodeForDisarm && !isDisarmed
                        )
                        if configuredStates.contains("arm_home") {
                            alarmModeButton(
                                "Home",
                                service: "alarm_arm_home",
                                active: stateLower == "armed_home",
                                tint: .haWarning,
                                entityID: entityID,
                                friendlyName: resolvedTitle,
                                needsPINPad: requiresCodeForArm
                            )
                        }
                        if configuredStates.contains("arm_away") {
                            alarmModeButton(
                                "Away",
                                service: "alarm_arm_away",
                                active: stateLower == "armed_away",
                                tint: .haError,
                                entityID: entityID,
                                friendlyName: resolvedTitle,
                                needsPINPad: requiresCodeForArm
                            )
                        }
                        if configuredStates.contains("arm_night") {
                            alarmModeButton(
                                "Night",
                                service: "alarm_arm_night",
                                active: stateLower == "armed_night",
                                tint: .haMediaPurple,
                                entityID: entityID,
                                friendlyName: resolvedTitle,
                                needsPINPad: requiresCodeForArm
                            )
                        }
                    }
                }
            }
        }
        .focusSection()
    }

    private func alarmModeButton(
        _ label: String,
        service: String,
        active: Bool,
        tint: Color,
        entityID: String,
        friendlyName: String,
        needsPINPad: Bool
    ) -> some View {
        Button {
            if needsPINPad {
                store.moreInfoPresentation = .init(entityID: entityID)
            } else if service == "alarm_disarm" && !active {
                store.requestConfirmation(
                    title: "Disarm \(friendlyName)",
                    message: "Are you sure you want to disarm \(friendlyName)?",
                    confirmTitle: "Disarm"
                ) {
                    await store.callService(domain: "alarm_control_panel", service: service, entityIDs: [entityID])
                }
            } else {
                Task {
                    await store.callService(domain: "alarm_control_panel", service: service, entityIDs: [entityID])
                }
            }
        } label: {
            Text(label)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(HAPillButtonStyle(isSelected: active, tint: tint))
    }

    // MARK: - Logbook (`hui-logbook-card`)

    @ViewBuilder
    private var logbookCard: some View {
        let entityIDs = ([card.entityID].compactMap { $0 } + card.entities.map(\.entityID)).filter { !$0.isEmpty }
        let cacheKey = entityIDs.sorted().joined(separator: ",") + "#\(card.hoursToShow)"
        let entries = store.logbookCache[cacheKey] ?? []

        HACardSurface {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.haPrimary)
                    Text(store.displayTemplateText(card.title) ?? "Recent Activity")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                }

                if entries.isEmpty {
                    Text("No logbook events in the last \(card.hoursToShow)h.")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                        .padding(.vertical, 8)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(entries.prefix(6)) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(entry.when, format: .dateTime.hour().minute())
                                    .font(HATypography.overline.monospacedDigit())
                                    .foregroundStyle(Color.secondary)
                                    .frame(width: 56, alignment: .leading)

                                Text(entry.name)
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)

                                Text(entry.message ?? entry.state ?? "")
                                    .font(HATypography.caption)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)

                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        .haFocusableReadingSurface()
        .task(id: cacheKey) {
            await store.loadLogbookIfNeeded(for: entityIDs, hours: card.hoursToShow)
        }
    }

    // MARK: - Todo / Shopping List (`hui-todo-list-card`, `shopping-list`)

    @ViewBuilder
    private var todoListCard: some View {
        let entityID = card.entityID
            ?? store.entities.values.first(where: { $0.domain == .todo })?.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let allItems = entityID.flatMap { store.todoCache[$0] } ?? []
        let hideCompleted = card.raw["hide_completed"]?.boolValue == true
        // Prioritize active (uncompleted) items first so pending tasks are never pushed off-screen by old completed items
        let prioritizedItems: [HATodoItem] = {
            let pending = allItems.filter { !$0.isCompleted }
            if hideCompleted { return pending }
            let completed = allItems.filter(\.isCompleted)
            return pending + completed
        }()

        HACardSurface {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checklist")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.haAccent)
                    Text(store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "To-Do List")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                    Text("\(allItems.filter { !$0.isCompleted }.count)")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.secondary)
                }

                if prioritizedItems.isEmpty {
                    Text("All caught up — no items.")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                        .padding(.vertical, 6)
                } else if let entityID {
                    VStack(spacing: 6) {
                        ForEach(prioritizedItems.prefix(10)) { item in
                            Button {
                                Task {
                                    await store.toggleTodoItem(entityID: entityID, item: item)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(item.isCompleted ? Color.haSuccess : Color.secondary)
                                    Text(item.summary)
                                        .font(HATypography.tileSecondary)
                                        .strikethrough(item.isCompleted)
                                        .foregroundStyle(item.isCompleted ? Color.secondary : Color.primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent, cornerRadius: 8))
                            .accessibilityValue(item.isCompleted ? "Completed" : "Incomplete")
                        }
                    }
                }
            }
        }
        .modifier(ConditionalReadingSurfaceModifier(isEnabled: prioritizedItems.isEmpty || entityID == nil))
        .focusSection()
        .task(id: entityID) {
            if let entityID {
                await store.loadTodoItemsIfNeeded(for: entityID)
            }
        }
    }

    // MARK: - Sun / Horizon (`custom:horizon-card`, `custom:sun-card`)

    @ViewBuilder
    private var horizonCard: some View {
        let sun = store.entity(for: card.entityID ?? "sun.sun")
        let isAbove = sun?.state.lowercased() == "above_horizon"
        let elevation = sun?.attributes["elevation"]?.doubleValue
        let azimuth = sun?.attributes["azimuth"]?.doubleValue
        let isRising = sun?.attributes["rising"]?.boolValue
        let dawn = formatTimeString(sun?.attributes["next_dawn"]?.stringValue)
        let rising = formatTimeString(sun?.attributes["next_rising"]?.stringValue)
        let noon = formatTimeString(sun?.attributes["next_noon"]?.stringValue)
        let setting = formatTimeString(sun?.attributes["next_setting"]?.stringValue)
        let sunProgress = normalizedSunArcProgress(elevation: elevation, azimuth: azimuth, isRising: isRising, isAbove: isAbove)

        Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: sun?.entityID)
                } else if let id = sun?.entityID {
                    store.moreInfoPresentation = .init(entityID: id)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: isAbove ? "sun.max.fill" : "moon.stars.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(isAbove ? Color.haActiveAmber : Color.haMediaPurple)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.displayTemplateText(card.title) ?? "Sun & Horizon")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                        Text(isAbove ? (isRising == false ? "Afternoon · Above Horizon" : "Morning · Above Horizon") : "Below Horizon")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    if let elevation {
                        Text("\(elevation.formatted(.number.precision(.fractionLength(0...1))))°")
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(Color.primary)
                    }
                }

                // Full Morning (0.0 -> 0.5) + Afternoon (0.5 -> 1.0) Solar Horizon Arc
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let horizonY = h * 0.76
                    let sunX = w * (0.08 + 0.84 * sunProgress)
                    let sunY = isAbove
                        ? (horizonY - sin(sunProgress * .pi) * (h * 0.62))
                        : (horizonY + (h * 0.16))

                    ZStack {
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: horizonY))
                            p.addLine(to: CGPoint(x: w, y: horizonY))
                        }
                        .stroke(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        Path { p in
                            p.move(to: CGPoint(x: w * 0.08, y: horizonY))
                            p.addQuadCurve(
                                to: CGPoint(x: w * 0.92, y: horizonY),
                                control: CGPoint(x: w * 0.5, y: horizonY - h * 0.95)
                            )
                        }
                        .stroke(
                            LinearGradient(
                                colors: [Color.haActiveAmber.opacity(0.35), Color.haActiveAmber, Color.haClimateHeat.opacity(0.55)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                        )

                        Circle()
                            .fill(isAbove ? Color.haActiveAmber : Color.haMediaPurple)
                            .frame(width: 12, height: 12)
                            .shadow(color: (isAbove ? Color.haActiveAmber : Color.haMediaPurple).opacity(0.8), radius: 6)
                            .position(x: sunX, y: min(max(sunY, 8), h - 8))
                    }
                }
                .frame(height: 56)

                HStack(spacing: 14) {
                    horizonStat(icon: "sunrise.fill", label: "Sunrise", value: rising ?? dawn ?? "—", tint: .haActiveAmber)
                    horizonStat(icon: "sun.max.fill", label: "Noon", value: noon ?? "—", tint: .haWarning)
                    horizonStat(icon: "safari.fill", label: "Azimuth", value: azimuth.map { "\(Int($0.rounded()))°" } ?? "—", tint: .haAccent)
                    horizonStat(icon: "sunset.fill", label: "Sunset", value: setting ?? "—", tint: .haClimateHeat)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isAbove ? .haActiveAmber : .haMediaPurple))
    }

    /// Maps morning (`rising == true`) across `0.04...0.50` and afternoon (`rising == false`) across `0.50...0.96`.
    private func normalizedSunArcProgress(
        elevation: Double?,
        azimuth: Double?,
        isRising: Bool?,
        isAbove: Bool
    ) -> CGFloat {
        guard isAbove else {
            return isRising == true ? 0.02 : 0.98
        }
        let elevNorm = min(max((elevation ?? 30.0) / 68.0, 0.04), 1.0)
        let morning: Bool = {
            if let isRising { return isRising }
            if let azimuth { return azimuth < 180.0 }
            return true
        }()
        if morning {
            return CGFloat(0.04 + elevNorm * 0.46)
        } else {
            return CGFloat(0.96 - elevNorm * 0.46)
        }
    }

    private func horizonStat(icon: String, label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(HATypography.overline)
                    .foregroundStyle(Color.secondary)
                Text(value)
                    .font(HATypography.captionBold.monospacedDigit())
                    .foregroundStyle(Color.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formatTimeString(_ iso: String?) -> String? {
        guard let iso, let date = HAKitSessionClient.parseISODate(iso) else { return nil }
        return date.formatted(.dateTime.hour().minute())
    }

    // MARK: - MeteoAlarm / Météo-France Vigilance (`custom:meteoalarm-card`)

    private static let meteoFrancePhenomenaKeys: [(key: String, icon: String)] = [
        ("Vent violent", "wind"),
        ("Pluie-inondation", "cloud.heavyrain.fill"),
        ("Orages", "cloud.bolt.rain.fill"),
        ("Crues", "water.waves"),
        ("Neige-verglas", "snowflake"),
        ("Canicule", "thermometer.sun.fill"),
        ("Grand-froid", "thermometer.snowflake"),
        ("Avalanches", "mountain.2.fill"),
        ("Vagues-submersion", "water.waves.and.arrow.up"),
    ]

    @ViewBuilder
    private var meteoAlarmCard: some View {
        let entityID = card.entityID ?? card.entities.first?.entityID
            ?? store.entities.values.first(where: { $0.entityID.localizedCaseInsensitiveContains("weather_alert") || $0.entityID.localizedCaseInsensitiveContains("meteoalarm") })?.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let stateLower = entity?.state.lowercased() ?? "off"
        let safeStates: Set<String> = ["off", "safe", "none", "vert", "green", "clear", "normal", "0", "unavailable", "unknown"]
        let isAlertActive = entity != nil && !safeStates.contains(stateLower)
        let hideWhenSafe = card.raw["hide_when_no_warning"]?.boolValue == true

        if hideWhenSafe && !isAlertActive {
            EmptyView()
        } else {
            let phenomena = extractMeteoFrancePhenomena(from: entity)
            let headline = entity?.attributes["headline"]?.stringValue
                ?? entity?.attributes["event"]?.stringValue
                ?? (isAlertActive ? "Vigilance \(entity?.formattedState ?? "Active")" : "Vigilance Verte — No Weather Warnings")
            let tint = vigilanceColor(for: stateLower, isAlertActive: isAlertActive)

            Button {
                Task {
                    if let tap = card.tapAction {
                        await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                    } else if let entityID {
                        store.moreInfoPresentation = .init(entityID: entityID)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(tint.opacity(0.20))
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(systemName: isAlertActive ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(tint)
                            }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Weather Alerts")
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            Text(headline)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(isAlertActive ? tint : Color.secondary)
                                .lineLimit(2)
                        }

                        Spacer(minLength: 4)
                    }

                    if !phenomena.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(phenomena.prefix(5), id: \.name) { item in
                                HStack(spacing: 5) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 11, weight: .bold))
                                    Text("\(item.name): \(item.level)")
                                        .font(HATypography.overline)
                                        .lineLimit(1)
                                }
                                .foregroundStyle(item.color)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(item.color.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint))
        }
    }

    private func vigilanceColor(for stateLower: String, isAlertActive: Bool) -> Color {
        if stateLower.contains("rouge") || stateLower.contains("red") || stateLower == "4" {
            return .haError
        }
        if stateLower.contains("orange") || stateLower == "3" {
            return .haClimateHeat
        }
        if stateLower.contains("jaune") || stateLower.contains("yellow") || stateLower == "2" {
            return .haWarning
        }
        return isAlertActive ? .haWarning : .haSuccess
    }

    private func extractMeteoFrancePhenomena(from entity: HAEntitySnapshot?) -> [(name: String, level: String, icon: String, color: Color)] {
        guard let entity else { return [] }
        var active: [(String, String, String, Color)] = []
        var green: [(String, String, String, Color)] = []
        for (key, icon) in Self.meteoFrancePhenomenaKeys {
            guard let level = entity.attributes[key]?.stringValue, !level.isEmpty else { continue }
            let lower = level.lowercased()
            if lower == "vert" || lower == "green" {
                green.append((key, level, icon, .haSuccess))
            } else {
                let c = vigilanceColor(for: lower, isAlertActive: true)
                active.append((key, level, icon, c))
            }
        }
        return active.isEmpty ? Array(green.prefix(3)) : active
    }
}

private struct ConditionalReadingSurfaceModifier: ViewModifier {
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.haFocusableReadingSurface()
        } else {
            content
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        StatusAndListCardView(
            card: LovelaceCardConfig(json: ["type": .string("custom:horizon-card")], idPrefix: "hz"),
            store: AppStore()
        )
        .frame(width: 480)
    }
}
