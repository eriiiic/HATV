import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:auto-entities`, evaluating `filter.include` / `filter.exclude` rules
/// (`domain`, `state`, `entity_id` glob, `area`, `attributes.device_class`) and `sort.method` live against `store.entities`.
struct AutoEntitiesCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private func matchesRule(_ entity: HAEntitySnapshot, rule: HAJSONObject) -> Bool {
        if let domain = rule["domain"]?.stringValue?.lowercased(), !domain.isEmpty {
            if entity.domain.rawValue.lowercased() != domain { return false }
        }
        if let statePattern = rule["state"]?.stringValue, !statePattern.isEmpty {
            if !matchesGlob(entity.state, pattern: statePattern) { return false }
        }
        if let idPattern = rule["entity_id"]?.stringValue, !idPattern.isEmpty {
            if !matchesGlob(entity.entityID, pattern: idPattern) { return false }
        }
        if let areaFilter = rule["area"]?.stringValue?.lowercased(), !areaFilter.isEmpty {
            let areaID = store.entityRegistry[entity.entityID]?.areaID?.lowercased()
            let areaName = store.areaName(for: entity.entityID)?.lowercased()
            if areaID != areaFilter && areaName != areaFilter { return false }
        }
        if let attrs = rule["attributes"]?.objectValue {
            for (k, v) in attrs {
                if let expected = v.stringValue {
                    let actual = entity.attributes[k]?.stringValue ?? ""
                    if !matchesGlob(actual, pattern: expected) { return false }
                }
            }
        }
        return true
    }

    private func matchesGlob(_ value: String, pattern: String) -> Bool {
        let lowerVal = value.lowercased()
        let lowerPat = pattern.lowercased()
        if lowerPat.hasPrefix("/") && lowerPat.hasSuffix("/") && lowerPat.count > 2 {
            let regex = String(lowerPat.dropFirst().dropLast())
            return lowerVal.range(of: regex, options: .regularExpression) != nil
        }
        if lowerPat.contains("*") {
            let escaped = NSRegularExpression.escapedPattern(for: lowerPat).replacingOccurrences(of: "\\*", with: ".*")
            return lowerVal.range(of: "^\(escaped)$", options: .regularExpression) != nil
        }
        return lowerVal == lowerPat
    }

    private var matchedEntities: [HAEntitySnapshot] {
        let filterObj = card.raw["filter"]?.objectValue ?? [:]
        let includes = filterObj["include"]?.arrayValue?.compactMap(\.objectValue) ?? []
        let excludes = filterObj["exclude"]?.arrayValue?.compactMap(\.objectValue) ?? []

        var result: [HAEntitySnapshot] = []
        if includes.isEmpty {
            result = card.entityItems.compactMap { store.entity(for: $0.entityID) }
        } else {
            for entity in store.entities.values {
                guard store.isPrimaryVisibleEntity(entity.entityID) else { continue }
                let included = includes.contains { matchesRule(entity, rule: $0) }
                guard included else { continue }
                let excluded = excludes.contains { matchesRule(entity, rule: $0) }
                if !excluded {
                    result.append(entity)
                }
            }
        }

        let sortObj = card.raw["sort"]?.objectValue
        let sortMethod = sortObj?["method"]?.stringValue?.lowercased() ?? "friendly_name"
        let reverse = sortObj?["reverse"]?.boolValue ?? false

        result.sort { a, b in
            let ordered: Bool
            switch sortMethod {
            case "state":
                if let na = a.numericState, let nb = b.numericState {
                    ordered = na < nb
                } else {
                    ordered = a.state.localizedCaseInsensitiveCompare(b.state) == .orderedAscending
                }
            case "last_changed":
                ordered = (a.lastChanged ?? .distantPast) > (b.lastChanged ?? .distantPast)
            case "last_updated":
                ordered = (a.lastUpdated ?? .distantPast) > (b.lastUpdated ?? .distantPast)
            default:
                ordered = a.friendlyName.localizedCaseInsensitiveCompare(b.friendlyName) == .orderedAscending
            }
            return reverse ? !ordered : ordered
        }

        let limit = sortObj?["count"]?.intValue ?? 12
        return Array(result.prefix(max(1, limit)))
    }

    var body: some View {
        let entities = matchedEntities
        let showEmpty = card.raw["show_empty"]?.boolValue ?? true
        let innerCardTitle = card.raw["card"]?.objectValue?["title"]?.stringValue
        let title = card.title.flatMap { store.displayTemplateText($0) }
            ?? innerCardTitle.flatMap { store.displayTemplateText($0) }
            ?? card.title
            ?? innerCardTitle
            ?? "Dynamic Entities"

        if !entities.isEmpty || showEmpty {
            HACardSurface {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label(title, systemImage: "line.3.horizontal.decrease.circle.fill")
                            .font(HATypography.cardTitle)
                        Spacer()
                        HATVStatusPill(title: "\(entities.count)", symbolName: "sparkles", tint: .haPrimary)
                    }

                    if entities.isEmpty {
                        Text("No matching entities right now.")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                            .padding(.vertical, 6)
                    } else {
                        let cols = [GridItem(.adaptive(minimum: 260, maximum: 420), spacing: 10)]
                        LazyVGrid(columns: cols, spacing: 10) {
                            ForEach(entities) { entity in
                                HATVEntityTile(
                                    entity: entity,
                                    onTap: {
                                        Task { await store.performPrimaryAction(for: entity) }
                                    },
                                    onLongPress: {
                                        store.moreInfoPresentation = .init(entityID: entity.entityID)
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .focusSection()
        }
    }
}
