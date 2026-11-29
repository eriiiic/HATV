import Foundation
import HATVModels

/// Compact top-of-view or heading badge (`hui-entity-badge` in Home Assistant).
public struct LovelaceBadgeConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let entityID: String?
    public let name: String?
    public let icon: String?
    public let color: String?
    public let showName: Bool
    public let showState: Bool
    public let tapAction: LovelaceAction?
    public let visibilityConditions: [LovelaceVisibilityCondition]

    public static func parse(from value: HAJSONValue, index: Int) -> LovelaceBadgeConfig? {
        if let entityID = value.stringValue, !entityID.isEmpty {
            return LovelaceBadgeConfig(
                id: "badge-\(index)-\(entityID)",
                type: "entity",
                entityID: entityID,
                name: nil,
                icon: nil,
                color: nil,
                showName: false,
                showState: true,
                tapAction: nil,
                visibilityConditions: []
            )
        }

        guard let obj = value.objectValue else { return nil }
        let entityID = obj["entity"]?.stringValue
        let type = obj["type"]?.stringValue ?? "entity"
        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let conditions = (obj["visibility"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))

        return LovelaceBadgeConfig(
            id: "badge-\(index)-\(entityID ?? type)",
            type: type,
            entityID: entityID,
            name: obj["name"]?.stringValue,
            icon: obj["icon"]?.stringValue,
            color: obj["color"]?.stringValue,
            showName: obj["show_name"]?.boolValue ?? false,
            showState: obj["show_state"]?.boolValue ?? true,
            tapAction: tap,
            visibilityConditions: conditions
        )
    }

    public func isVisible(using lookup: (String) -> HAEntitySnapshot?) -> Bool {
        guard !visibilityConditions.isEmpty else { return true }
        return visibilityConditions.allSatisfy { $0.isSatisfied(using: lookup) }
    }
}

/// Compact chip inside `custom:mushroom-chips-card`.
public struct LovelaceChipConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let entityID: String?
    public let contentTemplate: String?
    public let icon: String?
    public let iconColor: String?
    public let showConditions: Bool
    public let showTemperature: Bool
    public let tapAction: LovelaceAction?
    public let conditions: [LovelaceVisibilityCondition]
    public let childChip: IndirectChip?

    public final class IndirectChip: Equatable, Hashable, Sendable {
        public let value: LovelaceChipConfig
        public init(_ value: LovelaceChipConfig) { self.value = value }
        public static func == (lhs: IndirectChip, rhs: IndirectChip) -> Bool { lhs.value == rhs.value }
        public func hash(into hasher: inout Hasher) { hasher.combine(value) }
    }

    public static func parse(from value: HAJSONValue, index: Int) -> LovelaceChipConfig? {
        guard let obj = value.objectValue else { return nil }
        let type = obj["type"]?.stringValue?.lowercased() ?? "entity"
        let entityID = obj["entity"]?.stringValue
        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let conditions = (obj["conditions"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))
        let nested = obj["chip"].flatMap { parse(from: $0, index: index * 100 + 1) }.map(IndirectChip.init)

        return LovelaceChipConfig(
            id: "chip-\(index)-\(type)-\(entityID ?? "custom")",
            type: type,
            entityID: entityID,
            contentTemplate: obj["content"]?.stringValue ?? obj["name"]?.stringValue,
            icon: obj["icon"]?.stringValue,
            iconColor: obj["icon_color"]?.stringValue,
            showConditions: obj["show_conditions"]?.boolValue ?? true,
            showTemperature: obj["show_temperature"]?.boolValue ?? true,
            tapAction: tap,
            conditions: conditions,
            childChip: nested
        )
    }
}
