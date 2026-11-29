import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `alarm-panel`, `logbook`, `todo-list`, `custom:horizon-card`, and `custom:meteoalarm-card`.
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
                        Text(card.title ?? entity?.friendlyName ?? "Alarm")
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
                    }
                }

                if let entityID {
                    HStack(spacing: 8) {
                        alarmModeButton("Disarm", service: "alarm_disarm", active: isDisarmed, tint: .haSuccess, entityID: entityID)
                        alarmModeButton("Home", service: "alarm_arm_home", active: stateLower == "armed_home", tint: .haWarning, entityID: entityID)
                        alarmModeButton("Away", service: "alarm_arm_away", active: stateLower == "armed_away", tint: .haError, entityID: entityID)
                    }
                }
            }
        }
    }

    private func alarmModeButton(_ label: String, service: String, active: Bool, tint: Color, entityID: String) -> some View {
        Button {
            Task {
                await store.callService(domain: "alarm_control_panel", service: service, entityIDs: [entityID])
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
        let entityIDs = ([card.entityID].compactMap { $0 } + card.entities.map(\.entityID))
        let cacheKey = entityIDs.sorted().joined(separator: ",") + "#\(card.hoursToShow)"
        let entries = store.logbookCache[cacheKey] ?? []

        HACardSurface {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.haPrimary)
                    Text(card.title ?? "Recent Activity")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                }

                if entries.isEmpty {
                    Text("No logbook events in the last \(card.hoursToShow)h.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(entries.prefix(6)) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(entry.when, format: .dateTime.hour().minute())
                                    .font(HATypography.overline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 52, alignment: .leading)

                                Text(entry.name)
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(entry.message ?? entry.state ?? "")
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        .task(id: cacheKey) {
            await store.loadLogbookIfNeeded(for: entityIDs, hours: card.hoursToShow)
        }
    }

    // MARK: - Todo List (`hui-todo-list-card`)

    @ViewBuilder
    private var todoListCard: some View {
        let entityID = card.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let items = entityID.flatMap { store.todoCache[$0] } ?? []

        HACardSurface {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checklist")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.haAccent)
                    Text(card.title ?? entity?.friendlyName ?? "To-Do List")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                    Text("\(items.filter { !$0.isCompleted }.count)")
                        .font(HATypography.captionBold)
                        .foregroundStyle(.secondary)
                }

                if items.isEmpty {
                    Text("All caught up — no items.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else if let entityID {
                    VStack(spacing: 6) {
                        ForEach(items.prefix(8)) { item in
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
                                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent, cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .task(id: entityID) {
            if let entityID {
                await store.loadTodoItemsIfNeeded(for: entityID)
            }
        }
    }

    // MARK: - Sun / Horizon (`custom:horizon-card`)

    @ViewBuilder
    private var horizonCard: some View {
        let sun = store.entity(for: card.entityID ?? "sun.sun")
        let isAbove = sun?.state.lowercased() == "above_horizon"
        let elevation = sun?.attributes["elevation"]?.doubleValue
        let azimuth = sun?.attributes["azimuth"]?.doubleValue
        let rising = formatTimeString(sun?.attributes["next_rising"]?.stringValue)
        let setting = formatTimeString(sun?.attributes["next_setting"]?.stringValue)

        Button {
            if let id = sun?.entityID {
                store.moreInfoPresentation = .init(entityID: id)
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: isAbove ? "sun.max.fill" : "moon.stars.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(isAbove ? Color.haActiveAmber : Color.haMediaPurple)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title ?? "Sun & Horizon")
                            .font(HATypography.cardTitle)
                        Text(isAbove ? "Above Horizon" : "Below Horizon")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let elevation {
                        Text("\(elevation.formatted(.number.precision(.fractionLength(0...1))))°")
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                }

                HStack(spacing: 16) {
                    horizonStat(icon: "sunrise.fill", label: "Sunrise", value: rising ?? "—", tint: .haActiveAmber)
                    horizonStat(icon: "safari.fill", label: "Azimuth", value: azimuth.map { "\(Int($0.rounded()))°" } ?? "—", tint: .haAccent)
                    horizonStat(icon: "sunset.fill", label: "Sunset", value: setting ?? "—", tint: .haClimateHeat)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isAbove ? .haActiveAmber : .haMediaPurple))
    }

    private func horizonStat(icon: String, label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(HATypography.overline)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(HATypography.captionBold)
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formatTimeString(_ iso: String?) -> String? {
        guard let iso else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) {
            return date.formatted(.dateTime.hour().minute())
        }
        return nil
    }

    // MARK: - MeteoAlarm (`custom:meteoalarm-card`)

    @ViewBuilder
    private var meteoAlarmCard: some View {
        let entityID = card.entityID ?? card.entities.first?.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let isAlertActive = entity?.isActive == true
            || (entity?.state.lowercased() != "off"
                && entity?.state.lowercased() != "safe"
                && entity?.state.lowercased() != "none"
                && entity != nil
                && !(entity?.isUnavailable ?? true))
        let headline = entity?.attributes["headline"]?.stringValue
            ?? entity?.attributes["event"]?.stringValue
            ?? (isAlertActive ? (entity?.formattedState ?? "Weather Alert") : "No Weather Warnings")
        let tint: Color = isAlertActive ? .haWarning : .haSuccess

        Button {
            if let entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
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
                    Text(card.title ?? entity?.friendlyName ?? "Weather Alerts")
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(headline)
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(isAlertActive ? tint : .secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint))
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        StatusAndListCardView(
            card: LovelaceCardConfig(json: ["type": .string("custom:horizon-card")], idPrefix: "hz"),
            store: AppStore()
        )
        .frame(width: 440)
    }
}
