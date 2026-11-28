import Foundation
import HATVModels

public struct LovelaceDashboardConfig: Equatable, Sendable {
    public let title: String?
    public let views: [LovelaceViewConfig]
    public let isStrategyGenerated: Bool

    public init(title: String? = nil, views: [LovelaceViewConfig], isStrategyGenerated: Bool = false) {
        self.title = title
        self.views = views
        self.isStrategyGenerated = isStrategyGenerated
    }

    public init(json: HAJSONObject) {
        self.title = json["title"]?.stringValue
        let rawViews = json["views"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.views = rawViews.enumerated().map { index, dict in
            LovelaceViewConfig(json: dict, index: index)
        }
        self.isStrategyGenerated = json["strategy"] != nil && self.views.isEmpty
    }
}

public struct LovelaceViewConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let path: String?
    public let icon: String?
    public let viewType: String
    public let maxColumns: Int
    public let sections: [LovelaceSectionConfig]
    public let cards: [LovelaceCardConfig]

    public init(
        id: String,
        title: String,
        path: String? = nil,
        icon: String? = nil,
        viewType: String = "masonry",
        maxColumns: Int = 4,
        sections: [LovelaceSectionConfig] = [],
        cards: [LovelaceCardConfig] = []
    ) {
        self.id = id
        self.title = title
        self.path = path
        self.icon = icon
        self.viewType = viewType
        self.maxColumns = maxColumns
        self.sections = sections
        self.cards = cards
    }

    public init(json: HAJSONObject, index: Int) {
        let path = json["path"]?.stringValue
        let title = json["title"]?.stringValue ?? "View \(index + 1)"
        let viewID = path ?? "view-\(index)-\(title)"
        self.id = viewID
        self.title = title.isEmpty ? "Overview" : title
        self.path = path
        self.icon = json["icon"]?.stringValue
        self.viewType = json["type"]?.stringValue ?? "masonry"
        self.maxColumns = max(1, min(json["max_columns"]?.intValue ?? 4, 4))

        let rawSections = json["sections"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.sections = rawSections.enumerated().map { secIndex, dict in
            LovelaceSectionConfig(json: dict, index: secIndex)
        }

        let rawCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.cards = rawCards.enumerated().map { cardIndex, dict in
            LovelaceCardConfig(json: dict, idPrefix: "\(viewID)-card-\(cardIndex)")
        }
    }

    public var hasContent: Bool {
        !cards.isEmpty || sections.contains(where: { !$0.cards.isEmpty })
    }
}

public struct LovelaceSectionConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String?
    public let columnSpan: Int
    public let cards: [LovelaceCardConfig]

    public init(id: String, title: String? = nil, columnSpan: Int = 1, cards: [LovelaceCardConfig]) {
        self.id = id
        self.title = title
        self.columnSpan = columnSpan
        self.cards = cards
    }

    public init(json: HAJSONObject, index: Int) {
        let title = json["title"]?.stringValue
        let sectionID = "section-\(index)-\(title ?? "untitled")"
        self.id = sectionID
        self.title = title
        self.columnSpan = max(1, min(json["column_span"]?.intValue ?? 1, 4))
        let rawCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.cards = rawCards.enumerated().map { cardIndex, dict in
            LovelaceCardConfig(json: dict, idPrefix: "\(sectionID)-card-\(cardIndex)")
        }
    }
}

public struct LovelaceEntityRowConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let entityID: String
    public let name: String?
    public let icon: String?
    public let tapAction: LovelaceAction?

    public init(
        id: String? = nil,
        entityID: String,
        name: String? = nil,
        icon: String? = nil,
        tapAction: LovelaceAction? = nil
    ) {
        self.id = id ?? entityID
        self.entityID = entityID
        self.name = name
        self.icon = icon
        self.tapAction = tapAction
    }

    public static func parse(from value: HAJSONValue, index: Int) -> LovelaceEntityRowConfig? {
        if let entityID = value.stringValue, !entityID.isEmpty {
            return LovelaceEntityRowConfig(id: "\(index)-\(entityID)", entityID: entityID)
        }
        guard let obj = value.objectValue,
              let entityID = obj["entity"]?.stringValue,
              !entityID.isEmpty else {
            return nil
        }
        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        return LovelaceEntityRowConfig(
            id: "\(index)-\(entityID)",
            entityID: entityID,
            name: obj["name"]?.stringValue,
            icon: obj["icon"]?.stringValue,
            tapAction: tap
        )
    }
}

public struct LovelaceVisibilityCondition: Equatable, Hashable, Sendable {
    public let entityID: String
    public let expectedState: String?
    public let excludedState: String?

    public func isSatisfied(using lookup: (String) -> HAEntitySnapshot?) -> Bool {
        guard let currentState = lookup(entityID)?.state else {
            return false
        }
        if let expectedState, currentState != expectedState {
            return false
        }
        if let excludedState, currentState == excludedState {
            return false
        }
        return true
    }

    public static func parse(from value: HAJSONValue) -> LovelaceVisibilityCondition? {
        guard let obj = value.objectValue,
              let entityID = obj["entity"]?.stringValue,
              !entityID.isEmpty else {
            return nil
        }
        return LovelaceVisibilityCondition(
            entityID: entityID,
            expectedState: obj["state"]?.stringValue,
            excludedState: obj["state_not"]?.stringValue
        )
    }
}

public struct LovelaceCardConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let rawType: String
    public let kind: LovelaceCardKind
    public let title: String?
    public let subtitle: String?
    public let icon: String?
    public let entityID: String?
    public let areaID: String?
    public let entities: [LovelaceEntityRowConfig]
    public let childCards: [LovelaceCardConfig]
    public let tapAction: LovelaceAction?
    public let holdAction: LovelaceAction?
    public let visibilityConditions: [LovelaceVisibilityCondition]
    public let content: String?
    public let columns: Int?
    public let minValue: Double?
    public let maxValue: Double?
    public let unit: String?
    public let hoursToShow: Int
    public let showForecast: Bool
    public let raw: HAJSONObject

    public init(json: HAJSONObject, idPrefix: String) {
        self.id = idPrefix
        let rawType = json["type"]?.stringValue ?? "unknown"
        self.rawType = rawType
        self.kind = LovelaceCardKind(rawType: rawType)
        self.title = json["title"]?.stringValue
            ?? json["name"]?.stringValue
            ?? json["heading"]?.stringValue
        self.subtitle = json["subtitle"]?.stringValue
        self.icon = json["icon"]?.stringValue
        self.entityID = json["entity"]?.stringValue
            ?? json["camera_image"]?.stringValue
        self.areaID = json["area"]?.stringValue

        let rawEntities = json["entities"]?.arrayValue ?? []
        self.entities = rawEntities.enumerated().compactMap { index, value in
            LovelaceEntityRowConfig.parse(from: value, index: index)
        }

        var children: [LovelaceCardConfig] = []
        if let nestedCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) {
            children = nestedCards.enumerated().map { index, dict in
                LovelaceCardConfig(json: dict, idPrefix: "\(idPrefix)-child-\(index)")
            }
        } else if let singleCard = json["card"]?.objectValue {
            children = [LovelaceCardConfig(json: singleCard, idPrefix: "\(idPrefix)-card")]
        }
        self.childCards = children

        let defaultEntity = self.entityID ?? self.entities.first?.entityID
        self.tapAction = json["tap_action"]?.objectValue.flatMap {
            LovelaceAction(raw: $0, defaultEntityID: defaultEntity)
        }
        self.holdAction = json["hold_action"]?.objectValue.flatMap {
            LovelaceAction(raw: $0, defaultEntityID: defaultEntity)
        }

        let rawConditions = (json["visibility"]?.arrayValue ?? []) + (json["conditions"]?.arrayValue ?? [])
        self.visibilityConditions = rawConditions.compactMap(LovelaceVisibilityCondition.parse(from:))

        self.content = json["content"]?.stringValue
        self.columns = json["columns"]?.intValue
        self.minValue = json["min"]?.doubleValue
        self.maxValue = json["max"]?.doubleValue
        self.unit = json["unit"]?.stringValue
        self.hoursToShow = max(1, min(json["hours_to_show"]?.intValue ?? 24, 168))
        self.showForecast = json["show_forecast"]?.boolValue ?? true
        self.raw = json
    }

    public func isVisible(using lookup: (String) -> HAEntitySnapshot?) -> Bool {
        guard !visibilityConditions.isEmpty else { return true }
        return visibilityConditions.allSatisfy { $0.isSatisfied(using: lookup) }
    }
}
