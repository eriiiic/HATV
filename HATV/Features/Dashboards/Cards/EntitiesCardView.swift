import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-entities-card` and `hui-entity-filter-card` (`HAEntitiesCard` in `home-assistant/iOS`)
/// supporting `divider`, `section`, `button`/`call-service` rows, `entity-filter` `conditions:`, `auto-entities`,
/// toggle switches, and inline `-`/`+` single & dual-setpoint climate steppers.
struct EntitiesCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let rows = filteredRows

        if rows.isEmpty, card.kind == .entityFilter {
            EmptyView()
        } else {
            HACardSurface {
                VStack(alignment: .leading, spacing: 10) {
                    if let title = store.displayTemplateText(card.title), !title.isEmpty {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .padding(.bottom, 4)
                    }

                    VStack(spacing: 4) {
                        ForEach(rows) { row in
                            rowView(row)
                        }
                    }
                }
            }
            .focusSection()
        }
    }

    private var filteredRows: [LovelaceEntityRowConfig] {
        if card.entities.isEmpty, let filterObj = card.raw["filter"]?.objectValue {
            return evaluateAutoEntitiesFilter(filterObj)
        }
        guard card.kind == .entityFilter else {
            return card.entities
        }
        let allowedStates = Set(card.stateFilter.map { $0.lowercased() })
        let filterConds = card.entityFilterConditions
        guard !allowedStates.isEmpty || !filterConds.isEmpty else {
            return card.entities
        }

        return card.entities.filter { row in
            guard let snap = store.entity(for: row.entityID) else { return false }
            if !allowedStates.isEmpty, !allowedStates.contains(snap.state.lowercased()) {
                return false
            }
            if !filterConds.isEmpty,
               !filterConds.allSatisfy({ $0.isSatisfied(candidateEntity: snap, using: store.entity(for:)) }) {
                return false
            }
            return true
        }
    }

    private func evaluateAutoEntitiesFilter(_ filterObj: HAJSONObject) -> [LovelaceEntityRowConfig] {
        let includes = filterObj["include"]?.arrayValue?.compactMap(\.objectValue) ?? []
        let excludes = filterObj["exclude"]?.arrayValue?.compactMap(\.objectValue) ?? []
        guard !includes.isEmpty else { return [] }

        var matched: [HAEntitySnapshot] = []
        for rule in includes {
            let hasExplicitPattern = rule["entity_id"]?.stringValue != nil
            for entity in store.entities.values where matchesAutoEntityRule(entity, rule: rule) {
                if !hasExplicitPattern, !store.isPrimaryVisibleEntity(entity.entityID) {
                    continue
                }
                if !matched.contains(where: { $0.entityID == entity.entityID }) {
                    matched.append(entity)
                }
            }
        }
        matched.removeAll { entity in
            excludes.contains { matchesAutoEntityRule(entity, rule: $0) }
        }
        matched.sort { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        return matched.prefix(24).enumerated().map { idx, snap in
            LovelaceEntityRowConfig(id: "auto-\(idx)-\(snap.entityID)", entityID: snap.entityID)
        }
    }

    private func matchesAutoEntityRule(_ entity: HAEntitySnapshot, rule: HAJSONObject) -> Bool {
        if let domain = rule["domain"]?.stringValue, entity.domain.rawValue != domain.lowercased() {
            return false
        }
        if let state = rule["state"]?.stringValue, entity.state.caseInsensitiveCompare(state) != .orderedSame {
            return false
        }
        if let dc = rule["attributes"]?.objectValue?["device_class"]?.stringValue,
           entity.deviceClass?.caseInsensitiveCompare(dc) != .orderedSame {
            return false
        }
        if let areaRule = rule["area"]?.stringValue,
           let targetArea = store.resolveArea(matching: areaRule),
           store.areaID(for: entity.entityID) != targetArea.areaID {
            return false
        }
        if let pattern = rule["entity_id"]?.stringValue {
            let regexPattern = "^" + NSRegularExpression.escapedPattern(for: pattern).replacingOccurrences(of: "\\*", with: ".*") + "$"
            if entity.entityID.range(of: regexPattern, options: [.regularExpression, .caseInsensitive]) == nil {
                return false
            }
        }
        return true
    }

    @ViewBuilder
    private func rowView(_ row: LovelaceEntityRowConfig) -> some View {
        switch row.rowType {
        case "divider":
            Divider()
                .overlay(Color.white.opacity(0.09))
                .padding(.vertical, 4)

        case "section":
            if let label = store.displayTemplateText(row.name), !label.isEmpty {
                Text(label)
                    .font(HATypography.captionBold)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                    .padding(.horizontal, 8)
                    .accessibilityAddTraits(.isHeader)
            }

        case "button":
            HStack(spacing: 12) {
                Image(systemName: row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) } ?? "play.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.haPrimary)
                    .frame(width: 28)

                Text(store.displayTemplateText(row.name) ?? row.entityID)
                    .font(HATypography.tilePrimary)
                    .lineLimit(1)

                Spacer()

                Button(row.actionName ?? "Run") {
                    Task {
                        await store.executeLovelaceAction(row.tapAction, fallbackEntityID: row.entityID.isEmpty ? nil : row.entityID)
                    }
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

        default:
            standardEntityRow(row)
        }
    }

    @ViewBuilder
    private func standardEntityRow(_ row: LovelaceEntityRowConfig) -> some View {
        let entity = store.entity(for: row.entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .secondary
        let symbol = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let resolvedRowName = store.displayTemplateText(row.name) ?? entity?.friendlyName ?? row.entityID
        let valueText: String = {
            if let attr = row.attribute, let val = entity?.attributes[attr] {
                return val.stringValue ?? val.doubleValue.map { "\($0)" } ?? "—"
            }
            return entity?.formattedState ?? "Unavailable"
        }()

        if let entity, entity.domain == .climate, (entity.targetTemperature != nil || (entity.targetTemperatureLow != nil && entity.targetTemperatureHigh != nil)) {
            HStack(spacing: 8) {
                Button {
                    Task {
                        if let tap = row.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                        } else {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(entity.isActive ? accent : Color.secondary)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(resolvedRowName)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(entity.secondaryStatus ?? "")
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                }
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 10, fillOpacity: 0.01))

                if let target = entity.targetTemperature {
                    Button("-") {
                        let next = max(entity.minTemperature, target - entity.temperatureStep)
                        Task {
                            await store.callService(
                                domain: "climate",
                                service: "set_temperature",
                                entityIDs: [entity.entityID],
                                data: ["temperature": .number(next)]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(cornerRadius: 8))
                    .accessibilityLabel("Decrease \(resolvedRowName) temperature")

                    Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                        .font(HATypography.captionBold.monospacedDigit())
                        .frame(minWidth: 52)

                    Button("+") {
                        let next = min(entity.maxTemperature, target + entity.temperatureStep)
                        Task {
                            await store.callService(
                                domain: "climate",
                                service: "set_temperature",
                                entityIDs: [entity.entityID],
                                data: ["temperature": .number(next)]
                            )
                        }
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: accent, cornerRadius: 8))
                    .accessibilityLabel("Increase \(resolvedRowName) temperature")
                } else if let low = entity.targetTemperatureLow, let high = entity.targetTemperatureHigh {
                    Button {
                        store.moreInfoPresentation = .init(entityID: entity.entityID)
                    } label: {
                        Text("\(low.formatted(.number.precision(.fractionLength(0...1))))–\(high.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)")
                            .monospacedDigit()
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: accent, cornerRadius: 8))
                }
            }
        } else {
            Button {
                Task {
                    await store.executeLovelaceAction(row.tapAction, fallbackEntityID: row.entityID)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(entity?.isActive == true ? accent : Color.secondary)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(resolvedRowName)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if row.secondaryInfo == "last-changed", let updated = entity?.lastUpdated {
                            Text("\(updated, style: .relative) ago")
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                        } else if row.secondaryInfo == "entity-id" {
                            Text(row.entityID)
                                .font(HATypography.overline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    if entity?.domain.isToggleable == true {
                        ZStack(alignment: entity?.isActive == true ? .trailing : .leading) {
                            Capsule()
                                .fill(entity?.isActive == true ? accent : Color.white.opacity(0.16))
                                .frame(width: 40, height: 22)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 18, height: 18)
                                .padding(.horizontal, 2)
                        }
                        .accessibilityHidden(true)
                    } else {
                        Text(valueText)
                            .font(HATypography.bodyMedium)
                            .foregroundStyle(entity?.isActive == true ? accent : Color.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 10, fillOpacity: 0.01))
            .accessibilityValue(entity?.domain.isToggleable == true ? (entity?.isActive == true ? "On" : "Off") : valueText)
            .contextMenu {
                Button {
                    Task { await store.executeHoldAction(row.holdAction, fallbackEntityID: row.entityID) }
                } label: {
                    Label("More Info & Graph", systemImage: "chart.xyaxis.line")
                }
                if !row.entityID.isEmpty {
                    FavoriteToggleMenuButton(entityID: row.entityID, store: store)
                }
            }
            .onPlayPauseCommand {
                Task { await store.executeHoldAction(row.holdAction, fallbackEntityID: row.entityID) }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntitiesCardView(
            card: LovelaceCardConfig(json: ["type": .string("entities"), "title": .string("Salon")], idPrefix: "e"),
            store: AppStore()
        )
        .frame(width: 420)
    }
}
