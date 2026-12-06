import Foundation
import HATVModels

/// Complete Home Assistant Lovelace badge configuration (`hui-entity-badge`, `hui-state-label-badge`,
/// `hui-entity-filter-badge`, `hui-alert-badge`, `hui-shortcut-badge`, `energy/*-total`, and `custom:mushroom-template-badge`).
public struct LovelaceBadgeConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let entityID: String?
    public let filterEntities: [LovelaceEntityRowConfig]
    public let stateFilter: [String]
    public let filterConditions: [LovelaceVisibilityCondition]
    public let name: String?
    public let contentTemplate: String?
    public let labelTemplate: String?
    public let icon: String?
    public let color: String?
    public let clearColor: String?
    public let imagePath: String?
    public let showName: Bool
    public let showState: Bool
    public let showIcon: Bool
    public let showEntityPicture: Bool
    public let stateContent: [String]
    public let tapAction: LovelaceAction?
    public let holdAction: LovelaceAction?
    public let visibilityConditions: [LovelaceVisibilityCondition]

    public init(
        id: String,
        type: String = "entity",
        entityID: String? = nil,
        filterEntities: [LovelaceEntityRowConfig] = [],
        stateFilter: [String] = [],
        filterConditions: [LovelaceVisibilityCondition] = [],
        name: String? = nil,
        contentTemplate: String? = nil,
        labelTemplate: String? = nil,
        icon: String? = nil,
        color: String? = nil,
        clearColor: String? = nil,
        imagePath: String? = nil,
        showName: Bool = false,
        showState: Bool = true,
        showIcon: Bool = true,
        showEntityPicture: Bool = false,
        stateContent: [String] = [],
        tapAction: LovelaceAction? = nil,
        holdAction: LovelaceAction? = nil,
        visibilityConditions: [LovelaceVisibilityCondition] = []
    ) {
        self.id = id
        self.type = type
        self.entityID = entityID
        self.filterEntities = filterEntities
        self.stateFilter = stateFilter
        self.filterConditions = filterConditions
        self.name = name
        self.contentTemplate = contentTemplate
        self.labelTemplate = labelTemplate
        self.icon = icon
        self.color = color
        self.clearColor = clearColor
        self.imagePath = imagePath
        self.showName = showName
        self.showState = showState
        self.showIcon = showIcon
        self.showEntityPicture = showEntityPicture
        self.stateContent = stateContent
        self.tapAction = tapAction
        self.holdAction = holdAction
        self.visibilityConditions = visibilityConditions
    }

    public static func parse(from value: HAJSONValue, index: Int) -> LovelaceBadgeConfig? {
        if let entityID = value.stringValue, !entityID.isEmpty {
            return LovelaceBadgeConfig(
                id: "badge-\(index)-\(entityID)",
                type: "entity",
                entityID: entityID,
                showName: false,
                showState: true,
                showIcon: true
            )
        }

        guard let obj = value.objectValue else { return nil }
        let rawType = obj["type"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "entity"
        let lowerType = rawType.lowercased()
        let entityID = obj["entity"]?.stringValue
        let displayType = obj["display_type"]?.stringValue?.lowercased()

        // Match `migrateLegacyEntityBadgeConfig` in `hui-entity-badge.ts` + `hui-state-label-badge.ts`
        let defaultShowName = (displayType == "complete") || (lowerType == "state-label")
        let defaultShowState = (displayType != "minimal")
        let showName = obj["show_name"]?.boolValue ?? defaultShowName
        let showState = obj["show_state"]?.boolValue ?? defaultShowState
        let showIcon = obj["show_icon"]?.boolValue ?? true
        let imagePath = obj["image"]?.stringValue ?? obj["picture"]?.stringValue
        let showEntityPicture = obj["show_entity_picture"]?.boolValue ?? (imagePath != nil)

        let stateContent: [String] = {
            if let single = obj["state_content"]?.stringValue, !single.isEmpty {
                return [single]
            }
            if let arr = obj["state_content"]?.arrayValue {
                return arr.compactMap(\.stringValue).filter { !$0.isEmpty }
            }
            return []
        }()

        let parsedName: String? = {
            if let str = obj["name"]?.stringValue { return str }
            if let nameObj = obj["name"]?.objectValue, nameObj["type"]?.stringValue == "text" {
                return nameObj["text"]?.stringValue
            }
            return obj["title"]?.stringValue
        }()

        let filterEntities = (obj["entities"]?.arrayValue ?? []).enumerated().compactMap { idx, item in
            LovelaceEntityRowConfig.parse(from: item, index: idx)
        }
        let stateFilter = (obj["state_filter"]?.arrayValue ?? []).compactMap { item in
            item.stringValue ?? item.objectValue?["value"]?.stringValue
        }
        let filterConditions = (obj["conditions"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))

        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let hold = obj["hold_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let conditions = (obj["visibility"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))

        return LovelaceBadgeConfig(
            id: "badge-\(index)-\(entityID ?? lowerType)",
            type: lowerType,
            entityID: entityID,
            filterEntities: filterEntities,
            stateFilter: stateFilter,
            filterConditions: filterConditions,
            name: parsedName,
            contentTemplate: obj["content"]?.stringValue ?? obj["text"]?.stringValue,
            labelTemplate: obj["label"]?.stringValue,
            icon: obj["icon"]?.stringValue,
            color: obj["color"]?.stringValue ?? obj["alert_color"]?.stringValue,
            clearColor: obj["clear_color"]?.stringValue,
            imagePath: imagePath,
            showName: showName,
            showState: showState,
            showIcon: showIcon,
            showEntityPicture: showEntityPicture,
            stateContent: stateContent,
            tapAction: tap,
            holdAction: hold,
            visibilityConditions: conditions
        )
    }

    public func isVisible(using lookup: (String) -> HAEntitySnapshot?) -> Bool {
        if type == "alert" {
            guard let entityID, let snap = lookup(entityID) else { return false }
            let lower = snap.state.lowercased()
            if lower == "idle" || lower == "off" || snap.isUnavailable {
                return false
            }
        }
        guard !visibilityConditions.isEmpty else { return true }
        let candidate = entityID.flatMap(lookup)
        return visibilityConditions.allSatisfy { $0.isSatisfied(candidateEntity: candidate, using: lookup) }
    }
}

/// Compact chip inside `custom:mushroom-chips-card`.
public struct LovelaceChipConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let entityID: String?
    public let contentTemplate: String?
    public let contentInfo: String?
    public let pictureTemplate: String?
    public let useEntityPicture: Bool
    public let icon: String?
    public let iconColor: String?
    public let showConditions: Bool
    public let showTemperature: Bool
    public let tapAction: LovelaceAction?
    public let holdAction: LovelaceAction?
    public let conditions: [LovelaceVisibilityCondition]
    public let childChip: IndirectChip?

    public final class IndirectChip: Equatable, Hashable, Sendable {
        public let value: LovelaceChipConfig
        public init(_ value: LovelaceChipConfig) { self.value = value }
        public static func == (lhs: IndirectChip, rhs: IndirectChip) -> Bool { lhs.value == rhs.value }
        public func hash(into hasher: inout Hasher) { hasher.combine(value) }
    }

    public static func parse(from value: HAJSONValue, index: Int, idPrefix: String = "chip") -> LovelaceChipConfig? {
        guard let obj = value.objectValue else { return nil }
        let type = obj["type"]?.stringValue?.lowercased() ?? "entity"
        let entityID = obj["entity"]?.stringValue
        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let hold = obj["hold_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let conditions = (obj["conditions"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))
        let uniqueBase = "\(idPrefix)-\(index)"
        let nested = obj["chip"].flatMap { parse(from: $0, index: 0, idPrefix: "\(uniqueBase)-child") }.map(IndirectChip.init)

        return LovelaceChipConfig(
            id: "\(uniqueBase)-\(type)-\(entityID ?? "custom")",
            type: type,
            entityID: entityID,
            contentTemplate: obj["content"]?.stringValue ?? obj["name"]?.stringValue,
            contentInfo: obj["content_info"]?.stringValue?.lowercased(),
            pictureTemplate: obj["picture"]?.stringValue,
            useEntityPicture: obj["use_entity_picture"]?.boolValue ?? false,
            icon: obj["icon"]?.stringValue,
            iconColor: obj["icon_color"]?.stringValue ?? obj["color"]?.stringValue,
            showConditions: obj["show_conditions"]?.boolValue ?? true,
            showTemperature: obj["show_temperature"]?.boolValue ?? true,
            tapAction: tap,
            holdAction: hold,
            conditions: conditions,
            childChip: nested
        )
    }
}
