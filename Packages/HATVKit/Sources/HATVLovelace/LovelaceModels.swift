import Foundation
import HATVModels

public enum LovelaceViewLayoutKind: Equatable, Hashable, Sendable {
    case sections
    case masonry
    case panel
    case sidebar
}

public struct LovelaceTemplateContext: Equatable, Sendable {
    public static let empty = LovelaceTemplateContext()
    public let buttonCardTemplates: HAJSONObject
    public let declutteringTemplates: HAJSONObject

    public init(
        buttonCardTemplates: HAJSONObject = [:],
        declutteringTemplates: HAJSONObject = [:]
    ) {
        self.buttonCardTemplates = buttonCardTemplates
        self.declutteringTemplates = declutteringTemplates
    }
}

public struct LovelaceDashboardConfig: Equatable, Sendable {
    public let title: String?
    public let themeName: String?
    public let backgroundImagePath: String?
    public let backgroundOpacity: Double?
    public let views: [LovelaceViewConfig]
    public let isStrategyGenerated: Bool
    public let strategyType: String?

    public init(
        title: String? = nil,
        themeName: String? = nil,
        backgroundImagePath: String? = nil,
        backgroundOpacity: Double? = nil,
        views: [LovelaceViewConfig],
        isStrategyGenerated: Bool = false,
        strategyType: String? = nil
    ) {
        self.title = title
        self.themeName = themeName
        self.backgroundImagePath = backgroundImagePath
        self.backgroundOpacity = backgroundOpacity
        self.views = views
        self.isStrategyGenerated = isStrategyGenerated
        self.strategyType = strategyType
    }

    public init(json: HAJSONObject) {
        self.title = json["title"]?.stringValue
        let rootTheme = json["theme"]?.stringValue
        let rootBG = LovelaceViewConfig.extractBackgroundImagePath(from: json["background"])
        let rootBGOpacity = LovelaceViewConfig.extractBackgroundOpacity(from: json["background"])
        let templateContext = LovelaceTemplateContext(
            buttonCardTemplates: json["button_card_templates"]?.objectValue ?? [:],
            declutteringTemplates: json["decluttering_templates"]?.objectValue ?? [:]
        )
        let rawViews = json["views"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.views = rawViews.enumerated().map { index, dict in
            LovelaceViewConfig(
                json: dict,
                index: index,
                fallbackThemeName: rootTheme,
                fallbackBackgroundPath: rootBG,
                fallbackBackgroundOpacity: rootBGOpacity,
                templateContext: templateContext
            )
        }
        self.themeName = rootTheme
        self.backgroundImagePath = rootBG
        self.backgroundOpacity = rootBGOpacity
        self.strategyType = json["strategy"]?.objectValue?["type"]?.stringValue
        self.isStrategyGenerated = json["strategy"] != nil && self.views.isEmpty
    }

    /// Top-level tab bar views (excludes `subview: true` views just like Home Assistant's tab bar).
    public var primaryViews: [(index: Int, view: LovelaceViewConfig)] {
        views.enumerated()
            .filter { !$0.element.isSubview }
            .map { (index: $0.offset, view: $0.element) }
    }
}

public struct LovelaceViewConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let path: String?
    public let icon: String?
    public let themeName: String?
    public let backgroundImagePath: String?
    public let backgroundOpacity: Double?
    public let viewType: String
    public let layoutKind: LovelaceViewLayoutKind
    public let isSubview: Bool
    public let isStrategyGenerated: Bool
    public let strategyType: String?
    public let backPath: String?
    public let maxColumns: Int
    public let badges: [LovelaceBadgeConfig]
    public let headerCard: LovelaceCardConfig?
    public let sections: [LovelaceSectionConfig]
    public let cards: [LovelaceCardConfig]

    public init(
        id: String,
        title: String,
        path: String? = nil,
        icon: String? = nil,
        themeName: String? = nil,
        backgroundImagePath: String? = nil,
        backgroundOpacity: Double? = nil,
        viewType: String = "masonry",
        layoutKind: LovelaceViewLayoutKind = .masonry,
        isSubview: Bool = false,
        isStrategyGenerated: Bool = false,
        strategyType: String? = nil,
        backPath: String? = nil,
        maxColumns: Int = 3,
        badges: [LovelaceBadgeConfig] = [],
        headerCard: LovelaceCardConfig? = nil,
        sections: [LovelaceSectionConfig] = [],
        cards: [LovelaceCardConfig] = []
    ) {
        self.id = id
        self.title = title
        self.path = path
        self.icon = icon
        self.themeName = themeName
        self.backgroundImagePath = backgroundImagePath
        self.backgroundOpacity = backgroundOpacity
        self.viewType = viewType
        self.layoutKind = layoutKind
        self.isSubview = isSubview
        self.isStrategyGenerated = isStrategyGenerated
        self.strategyType = strategyType
        self.backPath = backPath
        self.maxColumns = maxColumns
        self.badges = badges
        self.headerCard = headerCard
        self.sections = sections
        self.cards = cards
    }

    public init(
        json: HAJSONObject,
        index: Int,
        fallbackThemeName: String? = nil,
        fallbackBackgroundPath: String? = nil,
        fallbackBackgroundOpacity: Double? = nil,
        templateContext: LovelaceTemplateContext = .empty
    ) {
        let path = json["path"]?.stringValue
        let title = json["title"]?.stringValue ?? "View \(index + 1)"
        let viewID = path ?? "view-\(index)-\(title)"
        self.id = viewID
        self.title = title.isEmpty ? "Overview" : title
        self.path = path
        self.icon = json["icon"]?.stringValue
        self.themeName = json["theme"]?.stringValue ?? fallbackThemeName
        self.backgroundImagePath = Self.extractBackgroundImagePath(from: json["background"]) ?? fallbackBackgroundPath
        self.backgroundOpacity = Self.extractBackgroundOpacity(from: json["background"]) ?? fallbackBackgroundOpacity
        self.isSubview = json["subview"]?.boolValue ?? false
        self.strategyType = json["strategy"]?.objectValue?["type"]?.stringValue
        self.isStrategyGenerated = json["strategy"] != nil
        self.backPath = json["back_path"]?.stringValue

        let rawSections = json["sections"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.sections = rawSections.enumerated().map { secIndex, dict in
            LovelaceSectionConfig(json: dict, index: secIndex, templateContext: templateContext)
        }

        let rawCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.cards = rawCards.enumerated().map { cardIndex, dict in
            LovelaceCardConfig(json: dict, idPrefix: "\(viewID)-card-\(cardIndex)", templateContext: templateContext)
        }

        let explicitType = json["type"]?.stringValue?.lowercased()
        let isPanel = (json["panel"]?.boolValue == true) || explicitType == "panel"
        if isPanel {
            self.viewType = "panel"
            self.layoutKind = .panel
        } else if explicitType == "sections" || !self.sections.isEmpty {
            self.viewType = "sections"
            self.layoutKind = .sections
        } else if explicitType == "sidebar" || explicitType == "custom:sidebar-layout" {
            self.viewType = "sidebar"
            self.layoutKind = .sidebar
        } else {
            self.viewType = explicitType ?? "masonry"
            self.layoutKind = .masonry
        }

        let configuredCols = json["max_columns"]?.intValue
            ?? json["layout"]?.objectValue?["max_cols"]?.intValue
            ?? 3
        self.maxColumns = max(1, min(configuredCols, 4))

        let rawBadges = json["badges"]?.arrayValue ?? []
        self.badges = rawBadges.enumerated().compactMap { idx, val in
            LovelaceBadgeConfig.parse(from: val, index: idx)
        }

        if let headerObj = json["header"]?.objectValue?["card"]?.objectValue {
            self.headerCard = LovelaceCardConfig(json: headerObj, idPrefix: "\(viewID)-header", templateContext: templateContext)
        } else {
            self.headerCard = nil
        }
    }

    public var hasContent: Bool {
        !cards.isEmpty
            || sections.contains(where: { !$0.cards.isEmpty || !$0.badges.isEmpty })
            || !badges.isEmpty
            || headerCard != nil
    }

    public static func extractBackgroundOpacity(from value: HAJSONValue?) -> Double? {
        guard let rawOpacity = value?.objectValue?["opacity"]?.doubleValue else { return nil }
        let normalized = rawOpacity > 1.0 ? (rawOpacity / 100.0) : rawOpacity
        return min(max(normalized, 0.05), 1.0)
    }

    /// Extracts a Home Assistant background image path or `media-source://` URI from:
    /// - CSS `url("...")` / `url('...')` / `url(...)` strings (including theme `lovelace-background`)
    /// - Home Assistant 2024.8+ `{ "image": "/api/image/serve/..." }` or `{ "image": { "media_content_id": "media-source://...", "metadata": { "thumbnail": "/api/image/serve/.../256x256" } } }`
    /// - Relative paths (`local/...`, `hacsfiles/...`, `api/...`).
    public static func extractBackgroundImagePath(from value: HAJSONValue?) -> String? {
        guard let value else { return nil }
        if let obj = value.objectValue {
            if let imgStr = obj["image"]?.stringValue, !imgStr.isEmpty {
                return cleanCSSURL(imgStr)
            }
            if let imgObj = obj["image"]?.objectValue {
                // Prefer upgrading `/api/image/serve/<id>/256x256` thumbnail to `/original` directly when available
                if let thumb = imgObj["metadata"]?.objectValue?["thumbnail"]?.stringValue, !thumb.isEmpty {
                    let upgraded = thumb
                        .replacingOccurrences(of: "/256x256", with: "/original")
                        .replacingOccurrences(of: "/512x512", with: "/original")
                    return cleanCSSURL(upgraded) ?? upgraded
                }
                if let mediaID = imgObj["media_content_id"]?.stringValue, !mediaID.isEmpty {
                    if mediaID.hasPrefix("media-source://image_upload/") {
                        let uploadID = String(mediaID.dropFirst("media-source://image_upload/".count))
                        if !uploadID.isEmpty {
                            return "/api/image/serve/\(uploadID)/original"
                        }
                    }
                    return mediaID
                }
            }
        }
        if let str = value.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty {
            return cleanCSSURL(str)
        }
        return nil
    }

    public static func cleanCSSURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Quoted `url("...")` or `url('...')` (safe even when filename contains parentheses!)
        for pattern in [#"url\(\s*"([^"]+)"\s*\)"#, #"url\(\s*'([^']+)'\s*\)"#, #"url\(\s*([^'")]+)\s*\)"#] {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let match = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)),
               match.numberOfRanges > 1 {
                let extracted = (trimmed as NSString).substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !extracted.isEmpty {
                    return normalizeRelativeHAPath(extracted)
                }
            }
        }

        return normalizeRelativeHAPath(trimmed)
    }

    private static func normalizeRelativeHAPath(_ candidate: String) -> String? {
        if candidate.hasPrefix("/")
            || candidate.hasPrefix("http://")
            || candidate.hasPrefix("https://")
            || candidate.hasPrefix("media-source://") {
            return candidate
        }
        let lower = candidate.lowercased()
        if lower.hasPrefix("local/") || lower.hasPrefix("hacsfiles/") || lower.hasPrefix("api/") || lower.hasPrefix("media/") {
            return "/" + candidate
        }
        return nil
    }
}

public struct LovelaceSectionConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String?
    public let columnSpan: Int
    public let hasBackground: Bool
    public let badges: [LovelaceBadgeConfig]
    public let visibilityConditions: [LovelaceVisibilityCondition]
    public let cards: [LovelaceCardConfig]

    public init(
        id: String,
        title: String? = nil,
        columnSpan: Int = 1,
        hasBackground: Bool = false,
        badges: [LovelaceBadgeConfig] = [],
        visibilityConditions: [LovelaceVisibilityCondition] = [],
        cards: [LovelaceCardConfig]
    ) {
        self.id = id
        self.title = title
        self.columnSpan = columnSpan
        self.hasBackground = hasBackground
        self.badges = badges
        self.visibilityConditions = visibilityConditions
        self.cards = cards
    }

    public init(
        json: HAJSONObject,
        index: Int,
        templateContext: LovelaceTemplateContext = .empty
    ) {
        let title = json["title"]?.stringValue
        let sectionID = "section-\(index)-\(title ?? "untitled")"
        self.id = sectionID
        self.title = title
        self.columnSpan = max(1, min(json["column_span"]?.intValue ?? 1, 4))

        if let bgBool = json["background"]?.boolValue {
            self.hasBackground = bgBool
        } else if json["background"]?.objectValue != nil {
            self.hasBackground = true
        } else {
            self.hasBackground = false
        }

        let rawBadges = json["badges"]?.arrayValue ?? []
        self.badges = rawBadges.enumerated().compactMap { idx, val in
            LovelaceBadgeConfig.parse(from: val, index: idx)
        }

        let rawVisibility = json["visibility"]?.arrayValue ?? []
        self.visibilityConditions = rawVisibility.compactMap(LovelaceVisibilityCondition.parse(from:))

        let rawCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) ?? []
        self.cards = rawCards.enumerated().map { cardIndex, dict in
            LovelaceCardConfig(json: dict, idPrefix: "\(sectionID)-card-\(cardIndex)", templateContext: templateContext)
        }
    }

    public func isVisible(using lookup: (String) -> HAEntitySnapshot?) -> Bool {
        guard !visibilityConditions.isEmpty else { return true }
        return visibilityConditions.allSatisfy { $0.isSatisfied(using: lookup) }
    }
}

public struct LovelaceEntityRowConfig: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let rowType: String
    public let entityID: String
    public let name: String?
    public let icon: String?
    public let secondaryInfo: String?
    public let attribute: String?
    public let actionName: String?
    public let tapAction: LovelaceAction?
    public let holdAction: LovelaceAction?

    public init(
        id: String? = nil,
        rowType: String = "entity",
        entityID: String,
        name: String? = nil,
        icon: String? = nil,
        secondaryInfo: String? = nil,
        attribute: String? = nil,
        actionName: String? = nil,
        tapAction: LovelaceAction? = nil,
        holdAction: LovelaceAction? = nil
    ) {
        self.id = id ?? entityID
        self.rowType = rowType
        self.entityID = entityID
        self.name = name
        self.icon = icon
        self.secondaryInfo = secondaryInfo
        self.attribute = attribute
        self.actionName = actionName
        self.tapAction = tapAction
        self.holdAction = holdAction
    }

    public static func parse(from value: HAJSONValue, index: Int) -> LovelaceEntityRowConfig? {
        if let entityID = value.stringValue, !entityID.isEmpty {
            return LovelaceEntityRowConfig(id: "\(index)-\(entityID)", entityID: entityID)
        }
        guard let obj = value.objectValue else { return nil }
        let rowType = obj["type"]?.stringValue?.lowercased() ?? "entity"

        if rowType == "divider" {
            return LovelaceEntityRowConfig(id: "divider-\(index)", rowType: "divider", entityID: "")
        }
        if rowType == "section" {
            return LovelaceEntityRowConfig(
                id: "section-\(index)",
                rowType: "section",
                entityID: "",
                name: obj["label"]?.stringValue ?? obj["name"]?.stringValue
            )
        }
        if rowType == "button" || rowType == "call-service" {
            let entityID = obj["entity"]?.stringValue ?? ""
            let tap: LovelaceAction? = if let tapObj = obj["tap_action"]?.objectValue {
                LovelaceAction(raw: tapObj, defaultEntityID: entityID.isEmpty ? nil : entityID)
            } else if let service = obj["service"]?.stringValue {
                .performAction(
                    service: service,
                    targetEntityIDs: entityID.isEmpty ? [] : [entityID],
                    data: obj["service_data"]?.objectValue ?? obj["data"]?.objectValue ?? [:]
                )
            } else {
                nil
            }
            let hold = obj["hold_action"]?.objectValue.flatMap {
                LovelaceAction(raw: $0, defaultEntityID: entityID.isEmpty ? nil : entityID)
            }
            return LovelaceEntityRowConfig(
                id: "btn-\(index)-\(entityID)",
                rowType: "button",
                entityID: entityID,
                name: obj["name"]?.stringValue,
                icon: obj["icon"]?.stringValue,
                actionName: obj["action_name"]?.stringValue,
                tapAction: tap,
                holdAction: hold
            )
        }

        guard let entityID = (obj["entity"]?.stringValue ?? obj["entity_id"]?.stringValue),
              !entityID.isEmpty else {
            return nil
        }
        let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        let hold = obj["hold_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
        return LovelaceEntityRowConfig(
            id: "\(index)-\(entityID)",
            rowType: rowType,
            entityID: entityID,
            name: obj["name"]?.stringValue,
            icon: obj["icon"]?.stringValue,
            secondaryInfo: obj["secondary_info"]?.stringValue,
            attribute: obj["attribute"]?.stringValue,
            actionName: obj["action_name"]?.stringValue,
            tapAction: tap,
            holdAction: hold
        )
    }
}

public struct LovelaceVisibilityCondition: Equatable, Hashable, Sendable {
    public let conditionType: String
    public let entityID: String?
    public let expectedStates: [String]
    public let excludedStates: [String]
    public let mediaQuery: String?
    public let users: [String]
    public let numericAbove: Double?
    public let numericBelow: Double?
    public let subConditions: [LovelaceVisibilityCondition]

    public func isSatisfied(
        using lookup: (String) -> HAEntitySnapshot?,
        currentUserID: String? = nil
    ) -> Bool {
        isSatisfied(candidateEntity: nil, using: lookup, currentUserID: currentUserID)
    }

    public func isSatisfied(
        candidateEntity: HAEntitySnapshot?,
        using lookup: (String) -> HAEntitySnapshot?,
        currentUserID: String? = nil
    ) -> Bool {
        switch conditionType {
        case "and":
            return subConditions.allSatisfy {
                $0.isSatisfied(candidateEntity: candidateEntity, using: lookup, currentUserID: currentUserID)
            }
        case "or":
            return subConditions.isEmpty || subConditions.contains {
                $0.isSatisfied(candidateEntity: candidateEntity, using: lookup, currentUserID: currentUserID)
            }
        case "not":
            return !subConditions.contains {
                $0.isSatisfied(candidateEntity: candidateEntity, using: lookup, currentUserID: currentUserID)
            }
        case "user":
            guard !users.isEmpty, let currentUserID, !currentUserID.isEmpty else { return true }
            return users.contains(currentUserID)
        case "numeric_state":
            let target = entityID.flatMap(lookup) ?? candidateEntity
            guard let numeric = target?.numericState else { return false }
            if let above = numericAbove, numeric <= above { return false }
            if let below = numericBelow, numeric >= below { return false }
            return true
        case "screen":
            guard let mq = mediaQuery?.lowercased() else { return true }
            // Evaluate `max-width: Npx` and `min-width: Npx` against 1920px Apple TV logical viewport
            if let maxPx = Self.extractMediaQueryPixels(pattern: #"max-width\s*:\s*(\d+)"#, in: mq),
               maxPx < 1280 {
                return false
            }
            if let minPx = Self.extractMediaQueryPixels(pattern: #"min-width\s*:\s*(\d+)"#, in: mq),
               minPx > 1920 {
                return false
            }
            return true
        default:
            let target = entityID.flatMap(lookup) ?? candidateEntity
            guard let currentState = target?.state else {
                return entityID == nil && candidateEntity == nil
            }
            if !expectedStates.isEmpty, !expectedStates.contains(currentState) {
                return false
            }
            if !excludedStates.isEmpty, excludedStates.contains(currentState) {
                return false
            }
            return true
        }
    }

    private static func extractMediaQueryPixels(pattern: String, in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        return Int((text as NSString).substring(with: match.range(at: 1)))
    }

    public static func parse(from value: HAJSONValue) -> LovelaceVisibilityCondition? {
        guard let obj = value.objectValue else { return nil }
        let condType = obj["condition"]?.stringValue?.lowercased() ?? "state"
        let subs = (obj["conditions"]?.arrayValue ?? []).compactMap(LovelaceVisibilityCondition.parse(from:))

        let parseStrings: (HAJSONValue?) -> [String] = { raw in
            if let single = raw?.stringValue { return [single] }
            if let arr = raw?.arrayValue { return arr.compactMap(\.stringValue) }
            return []
        }

        if condType == "screen" {
            return LovelaceVisibilityCondition(
                conditionType: "screen",
                entityID: nil,
                expectedStates: [],
                excludedStates: [],
                mediaQuery: obj["media_query"]?.stringValue,
                users: [],
                numericAbove: nil,
                numericBelow: nil,
                subConditions: []
            )
        }

        if condType == "user" {
            return LovelaceVisibilityCondition(
                conditionType: "user",
                entityID: nil,
                expectedStates: [],
                excludedStates: [],
                mediaQuery: nil,
                users: parseStrings(obj["users"]),
                numericAbove: nil,
                numericBelow: nil,
                subConditions: []
            )
        }

        return LovelaceVisibilityCondition(
            conditionType: condType,
            entityID: obj["entity"]?.stringValue,
            expectedStates: parseStrings(obj["state"]),
            excludedStates: parseStrings(obj["state_not"]),
            mediaQuery: nil,
            users: [],
            numericAbove: obj["above"]?.doubleValue,
            numericBelow: obj["below"]?.doubleValue,
            subConditions: subs
        )
    }
}

public struct LovelaceGaugeSeverity: Equatable, Hashable, Sendable {
    public let green: Double?
    public let yellow: Double?
    public let red: Double?
}

public struct LovelaceCardConfig: Identifiable, Equatable, Sendable {
    public let id: String
    public let rawType: String
    public let kind: LovelaceCardKind
    public let title: String?
    public let subtitle: String?
    public let primaryTemplate: String?
    public let secondaryTemplate: String?
    public let icon: String?
    public let color: String?
    public let badgeIcon: String?
    public let badgeColor: String?
    public let entityID: String?
    public let attribute: String?
    public let areaID: String?
    public let showCamera: Bool
    public let vertical: Bool
    public let showCurrentAsPrimary: Bool
    public let headingStyle: String
    public let sectionColumns: Int
    public let isSidebarCard: Bool
    public let entities: [LovelaceEntityRowConfig]
    public let stateFilter: [String]
    public let entityFilterConditions: [LovelaceVisibilityCondition]
    public let features: [LovelaceCardFeature]
    public let chips: [LovelaceChipConfig]
    public let headingBadges: [LovelaceBadgeConfig]
    public let childCards: [LovelaceCardConfig]
    public let customFieldCards: [String: LovelaceCardConfig]
    public let customFieldOrder: [String]
    public let stateSwitchCards: [String: LovelaceCardConfig]
    public let tapAction: LovelaceAction?
    public let holdAction: LovelaceAction?
    public let iconTapAction: LovelaceAction?
    public let visibilityConditions: [LovelaceVisibilityCondition]
    public let content: String?
    public let imagePath: String?
    public let columns: Int?
    public let minValue: Double?
    public let maxValue: Double?
    public let severity: LovelaceGaugeSeverity?
    public let unit: String?
    public let hoursToShow: Int
    public let showCurrent: Bool
    public let showForecast: Bool
    public let forecastSlots: Int?
    public let forecastType: String
    public let raw: HAJSONObject

    public init(
        json rawJSON: HAJSONObject,
        idPrefix: String,
        templateContext: LovelaceTemplateContext = .empty
    ) {
        let json = Self.expandCardJSON(rawJSON, templateContext: templateContext)
        self.id = idPrefix
        let rawType = json["type"]?.stringValue ?? "unknown"
        var resolvedKind = LovelaceCardKind(rawType: rawType)

        let varsObj = json["variables"]?.objectValue
        let extractedVarEntity = Self.extractVariableEntityID(from: varsObj)
        let resolvedEntityID = json["entity"]?.stringValue
            ?? json["camera_image"]?.stringValue
            ?? extractedVarEntity

        let hasCustomFields = !(json["custom_fields"]?.objectValue?.isEmpty ?? true)
        let hasJSTemplate = Self.containsButtonCardJSTemplate(in: json)

        // Upgrade simple UI-Lovelace-Minimalist `custom:button-card` thermostat/person templates,
        // but preserve full `button-card` rendering whenever `custom_fields` or `[[[ ... ]]]` JS templates are used.
        if resolvedKind == .buttonCard, !hasCustomFields, !hasJSTemplate, let resolvedEntityID {
            if resolvedEntityID.hasPrefix("climate.") {
                resolvedKind = .mushroomClimate
            } else if resolvedEntityID.hasPrefix("person.") {
                resolvedKind = .mushroomPerson
            }
        }

        self.rawType = rawType
        self.kind = resolvedKind

        self.primaryTemplate = json["primary"]?.stringValue
        self.secondaryTemplate = json["secondary"]?.stringValue
        let directTitle: String? = json["title"]?.stringValue
            ?? json["name"]?.stringValue
            ?? json["heading"]?.stringValue
        let fallbackTitle: String? = json["header"]?.stringValue
            ?? json["primary"]?.stringValue
            ?? Self.extractVariableString(from: varsObj, suffixes: ["name", "title", "label"])
        self.title = directTitle ?? fallbackTitle
        self.subtitle = json["subtitle"]?.stringValue
            ?? json["secondary"]?.stringValue
            ?? json["label"]?.stringValue
        self.icon = json["icon"]?.stringValue
            ?? Self.extractVariableString(from: varsObj, suffixes: ["icon"])
        self.color = json["color"]?.stringValue ?? json["icon_color"]?.stringValue
        self.badgeIcon = json["badge_icon"]?.stringValue
        self.badgeColor = json["badge_color"]?.stringValue
        self.entityID = resolvedEntityID
        self.attribute = json["attribute"]?.stringValue
        self.areaID = json["area"]?.stringValue ?? json["area_name"]?.stringValue
        self.showCamera = (json["show_camera"]?.boolValue == true)
            || (json["display_type"]?.stringValue?.lowercased() == "camera")
        self.vertical = (json["vertical"]?.boolValue == true)
            || (json["layout"]?.stringValue?.lowercased() == "vertical")
        self.showCurrentAsPrimary = json["show_current_as_primary"]?.boolValue ?? false
        self.headingStyle = json["heading_style"]?.stringValue?.lowercased() ?? "title"

        if let gridOptions = json["grid_options"]?.objectValue {
            if gridOptions["columns"]?.stringValue?.lowercased() == "full" {
                self.sectionColumns = 12
            } else if let cols = gridOptions["columns"]?.intValue {
                self.sectionColumns = max(1, min(cols, 12))
            } else {
                self.sectionColumns = resolvedKind.defaultSectionGridColumns
            }
        } else if let layoutCols = json["layout_options"]?.objectValue?["grid_columns"]?.intValue {
            self.sectionColumns = max(1, min(layoutCols * 3, 12))
        } else {
            self.sectionColumns = resolvedKind.defaultSectionGridColumns
        }

        self.isSidebarCard = json["view_layout"]?.objectValue?["position"]?.stringValue?.lowercased() == "sidebar"

        let rawEntities = json["entities"]?.arrayValue ?? []
        var parsedEntities = rawEntities.enumerated().compactMap { index, value in
            LovelaceEntityRowConfig.parse(from: value, index: index)
        }
        if parsedEntities.isEmpty, let seriesArr = json["series"]?.arrayValue {
            parsedEntities = seriesArr.enumerated().compactMap { index, value in
                LovelaceEntityRowConfig.parse(from: value, index: index)
            }
        }
        if parsedEntities.isEmpty, let targetObj = json["target"]?.objectValue {
            if let single = targetObj["entity_id"]?.stringValue {
                parsedEntities = [LovelaceEntityRowConfig(entityID: single)]
            } else if let many = targetObj["entity_id"]?.arrayValue?.compactMap(\.stringValue) {
                parsedEntities = many.enumerated().map { idx, id in
                    LovelaceEntityRowConfig(id: "\(idx)-\(id)", entityID: id)
                }
            }
        }
        self.entities = parsedEntities

        self.stateFilter = (json["state_filter"]?.arrayValue ?? []).compactMap { val in
            if let str = val.stringValue { return str }
            return val.objectValue?["value"]?.stringValue
        }

        if resolvedKind == .entityFilter {
            self.entityFilterConditions = (json["conditions"]?.arrayValue ?? [])
                .compactMap(LovelaceVisibilityCondition.parse(from:))
        } else {
            self.entityFilterConditions = []
        }

        let explicitFeatures = (json["features"]?.arrayValue?.compactMap(\.objectValue) ?? [])
            .compactMap(LovelaceCardFeature.parse(from:))
        let mushroomFeatures = LovelaceCardFeature.synthesizeMushroomFeatures(kind: resolvedKind, json: json)
        self.features = explicitFeatures + mushroomFeatures

        let rawChips = json["chips"]?.arrayValue ?? []
        self.chips = rawChips.enumerated().compactMap { idx, val in
            LovelaceChipConfig.parse(from: val, index: idx, idPrefix: "\(idPrefix)-chip")
        }

        let rawHeadingBadges = json["badges"]?.arrayValue ?? []
        var parsedBadges = rawHeadingBadges.enumerated().compactMap { idx, val in
            LovelaceBadgeConfig.parse(from: val, index: idx)
        }
        if parsedBadges.isEmpty, let varsObj {
            parsedBadges = Self.extractVariableSubBadges(from: varsObj)
        }
        self.headingBadges = parsedBadges

        var children: [LovelaceCardConfig] = []
        if let nestedCards = json["cards"]?.arrayValue?.compactMap(\.objectValue) {
            children = nestedCards.enumerated().map { index, dict in
                LovelaceCardConfig(json: dict, idPrefix: "\(idPrefix)-child-\(index)", templateContext: templateContext)
            }
        } else if let singleCard = json["card"]?.objectValue {
            children = [LovelaceCardConfig(json: singleCard, idPrefix: "\(idPrefix)-card", templateContext: templateContext)]
        }
        self.childCards = children

        // Parse embedded cards inside `custom_fields.<key>.card` (used heavily by `custom:button-card` templates)
        var parsedCustomCards: [String: LovelaceCardConfig] = [:]
        var orderedCustomKeys: [String] = []
        if let cfObj = json["custom_fields"]?.objectValue {
            orderedCustomKeys = Self.resolveCustomFieldOrder(customFields: cfObj, styles: json["styles"]?.objectValue)
            for key in orderedCustomKeys {
                if let fieldObj = cfObj[key]?.objectValue,
                   let cardObj = fieldObj["card"]?.objectValue {
                    var normalizedCard = cardObj
                    if normalizedCard["type"] == nil, normalizedCard["template"] != nil {
                        normalizedCard["type"] = .string("custom:button-card")
                    }
                    parsedCustomCards[key] = LovelaceCardConfig(
                        json: normalizedCard,
                        idPrefix: "\(idPrefix)-cf-\(key)",
                        templateContext: templateContext
                    )
                }
            }
        }
        self.customFieldCards = parsedCustomCards
        self.customFieldOrder = orderedCustomKeys

        // Parse `states:` map for `state-switch` / `custom:state-switch`
        var switchMap: [String: LovelaceCardConfig] = [:]
        if let statesObj = json["states"]?.objectValue {
            for (stateKey, stateVal) in statesObj {
                if let cardObj = stateVal.objectValue {
                    switchMap[stateKey] = LovelaceCardConfig(
                        json: cardObj,
                        idPrefix: "\(idPrefix)-state-\(stateKey)",
                        templateContext: templateContext
                    )
                }
            }
        }
        self.stateSwitchCards = switchMap

        let defaultEntity = self.entityID ?? self.entities.first(where: { !$0.entityID.isEmpty })?.entityID
        if let tapObj = json["tap_action"]?.objectValue {
            self.tapAction = LovelaceAction(raw: tapObj, defaultEntityID: defaultEntity)
        } else if let navPath = json["navigation_path"]?.stringValue ?? json["navigate"]?.stringValue {
            self.tapAction = .navigate(path: navPath)
        } else if let varNav = Self.extractVariableString(from: varsObj, suffixes: ["navigate_path", "navigation_path"]) {
            self.tapAction = .navigate(path: varNav)
        } else {
            self.tapAction = nil
        }

        self.holdAction = json["hold_action"]?.objectValue.flatMap {
            LovelaceAction(raw: $0, defaultEntityID: defaultEntity)
        }
        self.iconTapAction = json["icon_tap_action"]?.objectValue.flatMap {
            LovelaceAction(raw: $0, defaultEntityID: defaultEntity)
        }

        let rawVisibility = json["visibility"]?.arrayValue ?? []
        let conditionalExtra = resolvedKind == .conditional ? (json["conditions"]?.arrayValue ?? []) : []
        self.visibilityConditions = (rawVisibility + conditionalExtra).compactMap(LovelaceVisibilityCondition.parse(from:))

        self.content = json["content"]?.stringValue ?? json["url"]?.stringValue
        self.imagePath = LovelaceViewConfig.extractBackgroundImagePath(from: HAJSONValue.object(["image": json["image"] ?? .null]))
            ?? json["image"]?.stringValue
        self.columns = json["columns"]?.intValue
        self.minValue = json["min"]?.doubleValue
        self.maxValue = json["max"]?.doubleValue

        if let sevObj = json["severity"]?.objectValue {
            self.severity = LovelaceGaugeSeverity(
                green: sevObj["green"]?.doubleValue,
                yellow: sevObj["yellow"]?.doubleValue,
                red: sevObj["red"]?.doubleValue
            )
        } else {
            self.severity = nil
        }

        self.unit = json["unit"]?.stringValue
        self.hoursToShow = Self.resolveHoursToShow(json: json, kind: resolvedKind)
        self.showCurrent = json["show_current"]?.boolValue ?? json["show_main"]?.boolValue ?? true
        self.showForecast = json["show_forecast"]?.boolValue ?? true
        self.forecastSlots = json["num_segments"]?.intValue
            ?? json["forecast"]?.objectValue?["number_of_forecasts"]?.intValue
            ?? json["forecast_slots"]?.intValue
        self.forecastType = json["forecast_type"]?.stringValue?.lowercased()
            ?? json["forecast"]?.objectValue?["type"]?.stringValue?.lowercased()
            ?? json["mode"]?.stringValue?.lowercased()
            ?? (resolvedKind == .hourlyWeather ? "hourly" : "daily")
        self.raw = json
    }

    private static func expandCardJSON(_ json: HAJSONObject, templateContext: LovelaceTemplateContext) -> HAJSONObject {
        let lowerType = json["type"]?.stringValue?.lowercased() ?? ""

        // 1. Expand `custom:decluttering-card`
        if lowerType == "custom:decluttering-card",
           let tplName = json["template"]?.stringValue,
           let tplDef = templateContext.declutteringTemplates[tplName]?.objectValue,
           let tplCard = tplDef["card"]?.objectValue {
            var varsMap: [String: HAJSONValue] = [:]
            if let defaultsArr = tplDef["default"]?.arrayValue {
                for item in defaultsArr {
                    if let obj = item.objectValue {
                        for (k, v) in obj { varsMap[k] = v }
                    }
                }
            }
            if let cardVarsArr = json["variables"]?.arrayValue {
                for item in cardVarsArr {
                    if let obj = item.objectValue {
                        for (k, v) in obj { varsMap[k] = v }
                    }
                }
            }
            if case .object(let substituted) = substituteDeclutteringVars(.object(tplCard), vars: varsMap) {
                return substituted
            }
            return tplCard
        }

        // 2. Merge `button_card_templates` for `custom:button-card`
        if lowerType == "custom:button-card", !templateContext.buttonCardTemplates.isEmpty {
            return mergeButtonCardTemplates(into: json, templates: templateContext.buttonCardTemplates, depth: 0)
        }

        return json
    }

    private static func substituteDeclutteringVars(_ value: HAJSONValue, vars: [String: HAJSONValue]) -> HAJSONValue {
        switch value {
        case .string(let str):
            let trimmed = str.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[["), trimmed.hasSuffix("]]"), !trimmed.dropFirst(2).dropLast(2).contains("[[") {
                let key = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
                if let direct = vars[key] { return direct }
            }
            var updated = str
            for (k, v) in vars {
                if let replacement = v.stringValue ?? v.doubleValue.map({ String($0) }) {
                    updated = updated.replacingOccurrences(of: "[[\(k)]]", with: replacement)
                }
            }
            return .string(updated)
        case .array(let arr):
            return .array(arr.map { substituteDeclutteringVars($0, vars: vars) })
        case .object(let obj):
            return .object(obj.mapValues { substituteDeclutteringVars($0, vars: vars) })
        default:
            return value
        }
    }

    private static func mergeButtonCardTemplates(into cardJSON: HAJSONObject, templates: HAJSONObject, depth: Int) -> HAJSONObject {
        guard depth < 8 else { return cardJSON }
        let tplNames: [String] = {
            if let single = cardJSON["template"]?.stringValue { return [single] }
            if let arr = cardJSON["template"]?.arrayValue { return arr.compactMap(\.stringValue) }
            return []
        }()
        guard !tplNames.isEmpty else { return cardJSON }

        var mergedBase: HAJSONObject = [:]
        for name in tplNames {
            guard let rawTpl = templates[name]?.objectValue else { continue }
            let resolvedTpl = mergeButtonCardTemplates(into: rawTpl, templates: templates, depth: depth + 1)
            mergedBase = mergeButtonCardLayer(base: mergedBase, overlay: resolvedTpl, skipTemplateKey: true)
        }

        return mergeButtonCardLayer(base: mergedBase, overlay: cardJSON, skipTemplateKey: false)
    }

    private static func mergeButtonCardLayer(
        base: HAJSONObject,
        overlay: HAJSONObject,
        skipTemplateKey: Bool
    ) -> HAJSONObject {
        var result = base
        for (k, v) in overlay {
            if skipTemplateKey && k == "template" { continue }
            switch k {
            case "variables", "custom_fields":
                if let baseObj = result[k]?.objectValue, let nextObj = v.objectValue {
                    result[k] = .object(baseObj.merging(nextObj) { _, new in new })
                } else {
                    result[k] = v
                }
            case "styles":
                if let baseStyles = result["styles"]?.objectValue, let nextStyles = v.objectValue {
                    var combinedStyles = baseStyles
                    for (styleKey, styleVal) in nextStyles {
                        if let baseArr = combinedStyles[styleKey]?.arrayValue, let nextArr = styleVal.arrayValue {
                            combinedStyles[styleKey] = .array(baseArr + nextArr)
                        } else if let baseSub = combinedStyles[styleKey]?.objectValue, let nextSub = styleVal.objectValue {
                            combinedStyles[styleKey] = .object(baseSub.merging(nextSub) { _, new in new })
                        } else {
                            combinedStyles[styleKey] = styleVal
                        }
                    }
                    result["styles"] = .object(combinedStyles)
                } else {
                    result["styles"] = v
                }
            default:
                result[k] = v
            }
        }
        return result
    }

    private static func containsButtonCardJSTemplate(in json: HAJSONObject) -> Bool {
        for key in ["name", "icon", "label", "state_display"] {
            if let str = json[key]?.stringValue, str.contains("[[[") {
                return true
            }
        }
        return false
    }

    /// Resolves display order of `custom_fields` keys using `styles.grid`'s `grid-template-areas` when present,
    /// falling back to sorted keys.
    private static func resolveCustomFieldOrder(customFields: HAJSONObject, styles: HAJSONObject?) -> [String] {
        var ordered: [String] = []
        if let gridStyles = styles?["grid"]?.arrayValue {
            for item in gridStyles {
                if let areaString = item.objectValue?["grid-template-areas"]?.stringValue {
                    let tokens = areaString
                        .replacingOccurrences(of: "\"", with: " ")
                        .replacingOccurrences(of: "'", with: " ")
                        .split { $0.isWhitespace }
                        .map(String.init)
                    for token in tokens where customFields[token] != nil && !ordered.contains(token) {
                        ordered.append(token)
                    }
                }
            }
        }
        for key in customFields.keys.sorted() where !ordered.contains(key) {
            ordered.append(key)
        }
        return ordered
    }

    private static func extractVariableEntityID(from varsObj: HAJSONObject?) -> String? {
        guard let varsObj else { return nil }
        if let direct = varsObj["entity"]?.stringValue, looksLikeEntityID(direct) {
            return direct
        }
        for key in varsObj.keys.sorted() {
            let lower = key.lowercased()
            guard lower.hasSuffix("_entity") || lower.hasSuffix("entity_id") else { continue }
            if let val = varsObj[key]?.stringValue, looksLikeEntityID(val) {
                return val
            }
        }
        return nil
    }

    private static func extractVariableString(from varsObj: HAJSONObject?, suffixes: [String]) -> String? {
        guard let varsObj else { return nil }
        for suffix in suffixes {
            if let direct = varsObj[suffix]?.stringValue, !direct.isEmpty, !direct.contains("[[[") {
                return direct
            }
            for key in varsObj.keys.sorted() where key.lowercased().hasSuffix("_\(suffix)") {
                if let val = varsObj[key]?.stringValue, !val.isEmpty, !val.contains("[[[") {
                    return val
                }
            }
        }
        return nil
    }

    private static func extractVariableSubBadges(from varsObj: HAJSONObject) -> [LovelaceBadgeConfig] {
        var badges: [LovelaceBadgeConfig] = []
        for idx in 1...6 {
            guard let subObj = varsObj["entity_\(idx)"]?.objectValue,
                  let eid = subObj["entity_id"]?.stringValue ?? subObj["entity"]?.stringValue,
                  looksLikeEntityID(eid) else { continue }
            badges.append(
                LovelaceBadgeConfig(
                    id: "var-badge-\(idx)-\(eid)",
                    type: "entity",
                    entityID: eid,
                    icon: subObj["icon"]?.stringValue,
                    showName: false,
                    showState: false,
                    showIcon: true
                )
            )
        }
        return badges
    }

    private static func looksLikeEntityID(_ candidate: String) -> Bool {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dot = trimmed.firstIndex(of: "."),
              dot > trimmed.startIndex,
              trimmed.index(after: dot) < trimmed.endIndex,
              !trimmed.contains(" "),
              !trimmed.contains("/") else {
            return false
        }
        return true
    }

    private static func resolveHoursToShow(json: HAJSONObject, kind: LovelaceCardKind) -> Int {
        if let hours = json["hours_to_show"]?.intValue {
            return max(1, min(hours, 720))
        }
        if let days = json["days_to_show"]?.intValue {
            return max(1, min(days * 24, 720))
        }
        if let span = json["graph_span"]?.stringValue?.lowercased().trimmingCharacters(in: .whitespaces) {
            if span.hasSuffix("d"), let d = Int(span.dropLast()) {
                return max(1, min(d * 24, 720))
            }
            if span.hasSuffix("h"), let h = Int(span.dropLast()) {
                return max(1, min(h, 720))
            }
        }
        return kind == .statisticsGraph ? 120 : 24
    }

    /// Hides Bubble Card `card_type: "pop-up"` inline stacks unless opened as a pop-up!
    public var isHiddenBubblePopup: Bool {
        if kind == .bubbleCard, raw["card_type"]?.stringValue?.lowercased() == "pop-up" {
            return true
        }
        if kind == .verticalStack, let first = childCards.first, first.isHiddenBubblePopup {
            return true
        }
        return false
    }

    public var bubblePopupHash: String? {
        if kind == .bubbleCard, raw["card_type"]?.stringValue?.lowercased() == "pop-up" {
            return raw["hash"]?.stringValue
        }
        if kind == .verticalStack, let first = childCards.first {
            return first.bubblePopupHash
        }
        return nil
    }

    /// `double_tap_action` parsed from raw config (used by `custom:button-card`, `custom:bubble-card`, and core cards).
    public var doubleTapAction: LovelaceAction? {
        guard let rawAction = raw["double_tap_action"]?.objectValue else { return nil }
        return LovelaceAction(raw: rawAction, defaultEntityID: entityID)
    }

    /// Bubble Card `button_type: slider` or `show_slider: true`
    public var bubbleIsSlider: Bool {
        let buttonType = raw["button_type"]?.stringValue?.lowercased()
        let cardType = raw["card_type"]?.stringValue?.lowercased()
        return buttonType == "slider" || cardType == "slider" || raw["show_slider"]?.boolValue == true
    }

    /// Bubble Card `sub_button` items parsed from `raw["sub_button"]`.
    public var bubbleSubButtons: [LovelaceBubbleSubButton] {
        guard let arr = raw["sub_button"]?.arrayValue else { return [] }
        return arr.enumerated().compactMap { idx, val -> LovelaceBubbleSubButton? in
            guard let obj = val.objectValue else { return nil }
            let entity = obj["entity"]?.stringValue ?? self.entityID
            let name = obj["name"]?.stringValue
            let icon = obj["icon"]?.stringValue
            let showState = obj["show_state"]?.boolValue ?? false
            let showName = obj["show_name"]?.boolValue ?? (name != nil && icon == nil)
            let showIcon = obj["show_icon"]?.boolValue ?? true
            let tap = obj["tap_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entity) }
            return LovelaceBubbleSubButton(
                id: "\(id)-sub-\(idx)",
                entityID: entity,
                name: name,
                icon: icon,
                showState: showState,
                showName: showName,
                showIcon: showIcon,
                tapAction: tap
            )
        }
    }

    public func isVisible(
        using lookup: (String) -> HAEntitySnapshot?,
        currentUserID: String? = nil
    ) -> Bool {
        if raw["disabled"]?.boolValue == true { return false }
        if isHiddenBubblePopup { return false }
        guard !visibilityConditions.isEmpty else { return true }
        return visibilityConditions.allSatisfy { $0.isSatisfied(using: lookup, currentUserID: currentUserID) }
    }
}

public struct LovelaceBubbleSubButton: Identifiable, Equatable, Sendable {
    public let id: String
    public let entityID: String?
    public let name: String?
    public let icon: String?
    public let showState: Bool
    public let showName: Bool
    public let showIcon: Bool
    public let tapAction: LovelaceAction?

    public init(
        id: String,
        entityID: String? = nil,
        name: String? = nil,
        icon: String? = nil,
        showState: Bool = false,
        showName: Bool = false,
        showIcon: Bool = true,
        tapAction: LovelaceAction? = nil
    ) {
        self.id = id
        self.entityID = entityID
        self.name = name
        self.icon = icon
        self.showState = showState
        self.showName = showName
        self.showIcon = showIcon
        self.tapAction = tapAction
    }
}
