import Foundation
import HATVModels
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

/// Result of evaluating a `custom:button-card`'s `[[[ ... ]]]` JavaScript templates and CSS styles.
public struct ButtonCardEvaluation: Equatable, Sendable {
    public let name: String?
    public let icon: String?
    public let label: String?
    public let stateDisplay: String?
    public let cardBackground: String?
    public let cardBorder: String?
    public let cardOpacity: Double?
    public let iconColor: String?
    public let nameColor: String?
    public let labelColor: String?
    public let confirmationText: String?
    public let customFieldHTML: [(key: String, html: String)]

    public init(
        name: String? = nil,
        icon: String? = nil,
        label: String? = nil,
        stateDisplay: String? = nil,
        cardBackground: String? = nil,
        cardBorder: String? = nil,
        cardOpacity: Double? = nil,
        iconColor: String? = nil,
        nameColor: String? = nil,
        labelColor: String? = nil,
        confirmationText: String? = nil,
        customFieldHTML: [(key: String, html: String)] = []
    ) {
        self.name = name
        self.icon = icon
        self.label = label
        self.stateDisplay = stateDisplay
        self.cardBackground = cardBackground
        self.cardBorder = cardBorder
        self.cardOpacity = cardOpacity
        self.iconColor = iconColor
        self.nameColor = nameColor
        self.labelColor = labelColor
        self.confirmationText = confirmationText
        self.customFieldHTML = customFieldHTML
    }

    public static func == (lhs: ButtonCardEvaluation, rhs: ButtonCardEvaluation) -> Bool {
        lhs.name == rhs.name
            && lhs.icon == rhs.icon
            && lhs.label == rhs.label
            && lhs.stateDisplay == rhs.stateDisplay
            && lhs.cardBackground == rhs.cardBackground
            && lhs.cardBorder == rhs.cardBorder
            && lhs.cardOpacity == rhs.cardOpacity
            && lhs.iconColor == rhs.iconColor
            && lhs.nameColor == rhs.nameColor
            && lhs.labelColor == rhs.labelColor
            && lhs.confirmationText == rhs.confirmationText
            && lhs.customFieldHTML.count == rhs.customFieldHTML.count
            && zip(lhs.customFieldHTML, rhs.customFieldHTML).allSatisfy { $0.key == $1.key && $0.html == $1.html }
    }
}

/// Structured native UI elements parsed from evaluated `custom:button-card` HTML (`custom_fields`).
public enum ButtonCardVisualBlock: Equatable, Sendable {
    case photoBanner(url: String)
    case peopleAvatars([ButtonCardAvatarItem])
    case chips([ButtonCardChipItem])
    case metric(value: String, color: String?, sublines: [ButtonCardIconText])
    case columns([ButtonCardColumnItem])
    case textLines([ButtonCardIconText])
}

public struct ButtonCardColumnItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let icon: String?
    public let iconColor: String?
    public let lines: [String]

    public init(id: String, icon: String? = nil, iconColor: String? = nil, lines: [String]) {
        self.id = id
        self.icon = icon
        self.iconColor = iconColor
        self.lines = lines
    }
}

public struct ButtonCardAvatarItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let imageURL: String
    public let label: String?
    public let isHome: Bool

    public init(id: String, imageURL: String, label: String? = nil, isHome: Bool = false) {
        self.id = id
        self.imageURL = imageURL
        self.label = label
        self.isHome = isHome
    }
}

public struct ButtonCardChipItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let icon: String?
    public let text: String
    public let background: String?
    public let foreground: String?

    public init(id: String, icon: String? = nil, text: String, background: String? = nil, foreground: String? = nil) {
        self.id = id
        self.icon = icon
        self.text = text
        self.background = background
        self.foreground = foreground
    }
}

public struct ButtonCardIconText: Identifiable, Equatable, Sendable {
    public let id: String
    public let icon: String?
    public let text: String
    public let color: String?

    public init(id: String, icon: String? = nil, text: String, color: String? = nil) {
        self.id = id
        self.icon = icon
        self.text = text
        self.color = color
    }
}

/// Evaluates Home Assistant `custom:button-card` `[[[ ... ]]]` JavaScript templates natively using Apple's
/// built-in `JavaScriptCore` engine on tvOS/macOS, and parses resulting HTML fragments into native SwiftUI models.
public enum ButtonCardJSEvaluator {
    public static func containsJSTemplate(_ text: String?) -> Bool {
        guard let text else { return false }
        return text.contains("[[[") && text.contains("]]]")
    }

    public static func stripJSTemplates(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        let stripped = text.replacingOccurrences(
            of: #"\[\[\[[\s\S]*?\]\]\]"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? nil : stripped
    }

    /// Evaluates a single `[[[ ... ]]]` template string or returns the literal string unchanged.
    public static func evaluateTemplate(
        _ raw: String?,
        entity: HAEntitySnapshot?,
        entities: [String: HAEntitySnapshot],
        areas: [HAArea],
        variables: HAJSONObject?,
        entitiesRevision: Int = 0
    ) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard containsJSTemplate(raw) else { return raw }
        #if canImport(JavaScriptCore)
        guard let session = JSEvalSession(
            entity: entity,
            entities: entities,
            areas: areas,
            variables: variables,
            entitiesRevision: entitiesRevision
        ) else {
            return stripJSTemplates(raw)
        }
        return session.evaluate(raw)
        #else
        return stripJSTemplates(raw)
        #endif
    }

    /// Evaluates all dynamic properties (`name`, `icon`, `label`, `styles`, `custom_fields`, `confirmation`)
    /// of a `custom:button-card` in a single shared `JSContext` pass.
    public static func evaluateCard(
        _ card: LovelaceCardConfig,
        entities: [String: HAEntitySnapshot],
        areas: [HAArea],
        entitiesRevision: Int = 0
    ) -> ButtonCardEvaluation {
        let entity = card.entityID.flatMap { entities[$0] }
        let vars = card.raw["variables"]?.objectValue

        #if canImport(JavaScriptCore)
        let session = JSEvalSession(
            entity: entity,
            entities: entities,
            areas: areas,
            variables: vars,
            entitiesRevision: entitiesRevision
        )
        let eval: (String?) -> String? = { raw in
            guard let raw, !raw.isEmpty else { return nil }
            guard containsJSTemplate(raw) else { return raw }
            return session?.evaluate(raw)
        }
        #else
        let eval: (String?) -> String? = { raw in
            guard let raw, !raw.isEmpty else { return nil }
            guard containsJSTemplate(raw) else { return raw }
            return stripJSTemplates(raw)
        }
        #endif

        let rawName = card.raw["name"]?.stringValue ?? card.title
        let rawIcon = card.raw["icon"]?.stringValue ?? card.icon
        let rawLabel = card.raw["label"]?.stringValue ?? card.subtitle
        let rawStateDisplay = card.raw["state_display"]?.stringValue

        let evaluatedName = eval(rawName)
        let evaluatedIcon = eval(rawIcon)
        let evaluatedLabel = eval(rawLabel)
        let evaluatedStateDisplay = eval(rawStateDisplay)

        // Evaluate `styles` blocks (card, icon, name, label)
        let stylesObj = card.raw["styles"]?.objectValue
        let cardStyles = extractStyleProperties(from: stylesObj?["card"], eval: eval)
        let iconStyles = extractStyleProperties(from: stylesObj?["icon"], eval: eval)
        let nameStyles = extractStyleProperties(from: stylesObj?["name"], eval: eval)
        let labelStyles = extractStyleProperties(from: stylesObj?["label"], eval: eval)

        let cardOpacity = cardStyles["opacity"].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }

        // Evaluate `tap_action.confirmation.text` if present
        let rawConfirmText = card.raw["tap_action"]?.objectValue?["confirmation"]?.objectValue?["text"]?.stringValue
        let evaluatedConfirm = eval(rawConfirmText)

        // Evaluate non-card `custom_fields` templates in resolved display order
        var htmlFields: [(key: String, html: String)] = []
        if let cfObj = card.raw["custom_fields"]?.objectValue {
            let keys = card.customFieldOrder.isEmpty ? cfObj.keys.sorted() : card.customFieldOrder
            for key in keys {
                guard let val = cfObj[key] else { continue }
                if let str = val.stringValue {
                    if let rendered = eval(str)?.trimmingCharacters(in: .whitespacesAndNewlines), !rendered.isEmpty {
                        htmlFields.append((key: key, html: rendered))
                    }
                }
            }
        }

        return ButtonCardEvaluation(
            name: evaluatedName,
            icon: evaluatedIcon,
            label: evaluatedLabel,
            stateDisplay: evaluatedStateDisplay,
            cardBackground: cardStyles["background"] ?? cardStyles["background-color"],
            cardBorder: cardStyles["border"],
            cardOpacity: cardOpacity,
            iconColor: iconStyles["color"],
            nameColor: nameStyles["color"],
            labelColor: labelStyles["color"],
            confirmationText: evaluatedConfirm,
            customFieldHTML: htmlFields
        )
    }

    private static func extractStyleProperties(
        from value: HAJSONValue?,
        eval: (String?) -> String?
    ) -> [String: String] {
        guard let arr = value?.arrayValue else { return [:] }
        var props: [String: String] = [:]
        for item in arr {
            guard let dict = item.objectValue else { continue }
            for (k, v) in dict {
                if let str = v.stringValue, let resolved = eval(str), !resolved.isEmpty {
                    props[k.lowercased()] = resolved
                } else if let num = v.doubleValue {
                    props[k.lowercased()] = String(num)
                }
            }
        }
        return props
    }

    // MARK: - JavaScriptCore Engine (tvOS / macOS) with Revision-Keyed Shared Context Cache

    #if canImport(JavaScriptCore)
    private final class SharedContextCache: @unchecked Sendable {
        static let shared = SharedContextCache()
        private let lock = NSLock()
        private var cachedRevision: Int = -1
        private var cachedEntityCount: Int = -1
        private var cachedAreaCount: Int = -1
        private var cachedContext: JSContext?

        func context(
            entities: [String: HAEntitySnapshot],
            areas: [HAArea],
            revision: Int
        ) -> JSContext? {
            lock.lock()
            defer { lock.unlock() }

            if revision > 0,
               revision == cachedRevision,
               entities.count == cachedEntityCount,
               areas.count == cachedAreaCount,
               let existing = cachedContext {
                return existing
            }

            guard let ctx = JSContext() else { return nil }
            var statesDict: [String: Any] = [:]
            statesDict.reserveCapacity(entities.count)
            for (eid, snap) in entities {
                statesDict[eid] = JSEvalSession.entityToFoundation(snap)
            }

            var areasDict: [String: Any] = [:]
            for area in areas {
                var a: [String: Any] = [
                    "area_id": area.areaID,
                    "name": area.name,
                ]
                if let pic = area.picture, !pic.isEmpty {
                    a["picture"] = pic
                }
                areasDict[area.areaID] = a
            }

            let rootPayload: [String: Any] = [
                "states": statesDict,
                "areas": areasDict,
            ]
            guard let jsonData = try? JSONSerialization.data(withJSONObject: rootPayload, options: []),
                  let jsonString = String(data: jsonData, encoding: .utf8) else {
                return nil
            }

            ctx.setObject(jsonString, forKeyedSubscript: "__hatvStateJSON" as NSString)
            ctx.evaluateScript("""
                var __p = JSON.parse(__hatvStateJSON);
                var __states = __p.states || {};
                var __hass = { states: __states, areas: __p.areas || {} };
                var __window = { innerWidth: 1920, innerHeight: 1080 };
                var __entity = undefined;
                var __variables = {};
            """)

            if revision > 0 {
                cachedRevision = revision
                cachedEntityCount = entities.count
                cachedAreaCount = areas.count
                cachedContext = ctx
            }
            return ctx
        }
    }

    private final class JSEvalSession {
        private let context: JSContext

        init?(
            entity: HAEntitySnapshot?,
            entities: [String: HAEntitySnapshot],
            areas: [HAArea],
            variables: HAJSONObject?,
            entitiesRevision: Int
        ) {
            guard let ctx = SharedContextCache.shared.context(
                entities: entities,
                areas: areas,
                revision: entitiesRevision
            ) else {
                return nil
            }
            self.context = ctx

            // Bind per-card `__entity` (O(1) lookup from cached `__states`) and compact `__variables`
            if let eid = entity?.entityID {
                ctx.setObject(eid, forKeyedSubscript: "__hatvCardEntityID" as NSString)
                ctx.evaluateScript("__entity = __states[__hatvCardEntityID];")
            } else {
                ctx.evaluateScript("__entity = undefined;")
            }

            if let variables, !variables.isEmpty,
               let varsData = try? JSONSerialization.data(withJSONObject: Self.jsonObjectToFoundation(variables), options: []),
               let varsJSON = String(data: varsData, encoding: .utf8) {
                ctx.setObject(varsJSON, forKeyedSubscript: "__hatvVarsJSON" as NSString)
                ctx.evaluateScript("__variables = JSON.parse(__hatvVarsJSON);")
            } else {
                ctx.evaluateScript("__variables = {};")
            }
        }

        func evaluate(_ raw: String) -> String? {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("[[["), trimmed.hasSuffix("]]]") else {
                // Handle inline `[[[ ... ]]]` embedded inside larger strings if any
                return evaluateEmbeddedTemplates(raw)
            }
            let body = String(trimmed.dropFirst(3).dropLast(3))
            return runFunctionBody(body)
        }

        private func evaluateEmbeddedTemplates(_ raw: String) -> String? {
            guard let regex = try? NSRegularExpression(pattern: #"\[\[\[([\s\S]*?)\]\]\]"#) else {
                return raw
            }
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { return raw }
            var output = raw
            for match in matches.reversed() {
                let body = ns.substring(with: match.range(at: 1))
                let replacement = runFunctionBody(body) ?? ""
                if let swiftRange = Range(match.range, in: output) {
                    output.replaceSubrange(swiftRange, with: replacement)
                }
            }
            return output
        }

        private func runFunctionBody(_ body: String) -> String? {
            context.exception = nil
            let wrapped = """
            (function(states, entity, variables, hass, window) {
                try {
                    \(body)
                } catch (e) {
                    return null;
                }
            })(__states, __entity, __variables, __hass, __window)
            """
            guard let result = context.evaluateScript(wrapped) else { return nil }
            if result.isNull || result.isUndefined { return nil }
            let str = result.toString() ?? ""
            if str == "null" || str == "undefined" { return nil }
            return str
        }

        private static func entityToFoundation(_ snap: HAEntitySnapshot) -> [String: Any] {
            var attrs: [String: Any] = [:]
            for (k, v) in snap.attributes {
                attrs[k] = jsonValueToFoundation(v)
            }
            return [
                "entity_id": snap.entityID,
                "state": snap.state,
                "attributes": attrs,
                "last_changed": snap.lastChanged?.ISO8601Format() ?? "",
                "last_updated": snap.lastUpdated?.ISO8601Format() ?? "",
            ]
        }

        private static func jsonObjectToFoundation(_ obj: HAJSONObject) -> [String: Any] {
            var out: [String: Any] = [:]
            for (k, v) in obj {
                out[k] = jsonValueToFoundation(v)
            }
            return out
        }

        private static func jsonValueToFoundation(_ value: HAJSONValue) -> Any {
            switch value {
            case .string(let s): return s
            case .number(let d): return d.isFinite ? d : 0
            case .bool(let b): return b
            case .array(let a): return a.map(jsonValueToFoundation)
            case .object(let o): return jsonObjectToFoundation(o)
            case .null: return NSNull()
            }
        }
    }
    #endif
}

// MARK: - HTML-to-Structured-Blocks Parser for Evaluated `custom_fields`

public enum ButtonCardHTMLParser {
    private static let bgURLRegex = try? NSRegularExpression(
        pattern: #"background(?:-image)?\s*:[^;"]*url\(\s*['"]?([^'")]+)['"]?\s*\)"#,
        options: .caseInsensitive
    )
    private static let imgTagRegex = try? NSRegularExpression(
        pattern: #"<img\b[^>]*\bsrc\s*=\s*['"]([^'"]+)['"][^>]*>"#,
        options: .caseInsensitive
    )
    private static let spanChipRegex = try? NSRegularExpression(
        pattern: #"<span\b([^>]*)>([\s\S]*?)</span>"#,
        options: .caseInsensitive
    )
    private static let haIconRegex = try? NSRegularExpression(
        pattern: #"<ha-icon\b[^>]*\bicon\s*=\s*['"]([^'"]+)['"][^>]*>(?:</ha-icon>)?"#,
        options: .caseInsensitive
    )
    private static let styleColorRegex = try? NSRegularExpression(
        pattern: #"(?:^|[;\s"])color\s*:\s*([^;"']+)"#,
        options: .caseInsensitive
    )
    private static let styleBackgroundRegex = try? NSRegularExpression(
        pattern: #"background(?:-color)?\s*:\s*([^;"']+)"#,
        options: .caseInsensitive
    )
    private static let largeFontSpanRegex = try? NSRegularExpression(
        pattern: #"<span\b[^>]*font-size\s*:\s*(2[0-9]|[3-9][0-9])px[^>]*>([\s\S]*?)</span>"#,
        options: .caseInsensitive
    )
    private static let divBlockRegex = try? NSRegularExpression(
        pattern: #"<div\b[^>]*>([\s\S]*?)</div>"#,
        options: .caseInsensitive
    )
    private static let htmlTagRegex = try? NSRegularExpression(
        pattern: #"</?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?>"#,
        options: []
    )

    /// Parses an evaluated `custom_fields` HTML string into native SwiftUI visual blocks.
    public static func parse(fieldKey: String, html: String) -> [ButtonCardVisualBlock] {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let ns = trimmed as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 1. Photo banner (`background:url('...')`)
        if let bgMatch = bgURLRegex?.firstMatch(in: trimmed, range: fullRange),
           bgMatch.numberOfRanges > 1 {
            let url = ns.substring(with: bgMatch.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.isEmpty {
                return [.photoBanner(url: url)]
            }
        }

        // 2. People avatars (`<img src="...">`)
        if let imgMatches = imgTagRegex?.matches(in: trimmed, range: fullRange), !imgMatches.isEmpty {
            var avatars: [ButtonCardAvatarItem] = []
            for (idx, m) in imgMatches.enumerated() where m.numberOfRanges > 1 {
                let src = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                // Look ahead up to 220 chars after the <img> for a green home-dot indicator (#43a047)
                let lookEnd = min(ns.length, m.range.location + m.range.length + 220)
                let snippet = ns.substring(with: NSRange(location: m.range.location, length: lookEnd - m.range.location))
                let isHome = snippet.localizedCaseInsensitiveContains("#43a047")
                    || snippet.localizedCaseInsensitiveContains("rgb(67,160,71")
                let altLabel = extractAttribute("title", from: ns.substring(with: m.range))
                    ?? extractAttribute("alt", from: ns.substring(with: m.range))
                avatars.append(
                    ButtonCardAvatarItem(
                        id: "\(fieldKey)-av-\(idx)",
                        imageURL: src,
                        label: altLabel,
                        isHome: isHome
                    )
                )
            }
            if !avatars.isEmpty {
                return [.peopleAvatars(avatars)]
            }
        }

        // 3. Large metric block (e.g. `temp` or `head` with `font-size:26px` / `40px`)
        if let bigMatch = largeFontSpanRegex?.firstMatch(in: trimmed, range: fullRange),
           bigMatch.numberOfRanges > 2 {
            let openTag = ns.substring(with: bigMatch.range)
            let valueText = stripHTML(ns.substring(with: bigMatch.range(at: 2)))
            let color = extractCSSProperty(styleColorRegex, in: openTag)
            if !valueText.isEmpty {
                let remainder = ns.replacingCharacters(in: bigMatch.range, with: "")
                let sublines = extractIconTextLines(from: remainder, idPrefix: "\(fieldKey)-sub")
                return [.metric(value: valueText, color: color, sublines: sublines)]
            }
        }

        // 3b. Multi-column grid/flex strips (e.g. `days` 5-day weather forecast grid in Matemale v2)
        if trimmed.localizedCaseInsensitiveContains("display:grid")
            || trimmed.localizedCaseInsensitiveContains("display: grid")
            || trimmed.localizedCaseInsensitiveContains("grid-template-columns") {
            let colItems = extractDirectChildDivColumns(from: trimmed, fieldKey: fieldKey)
            if colItems.count >= 2 {
                return [.columns(colItems)]
            }
        }

        // 4. Pill chips (`<span style="...background:...border-radius:...">`)
        if let spanMatches = spanChipRegex?.matches(in: trimmed, range: fullRange), !spanMatches.isEmpty {
            var chips: [ButtonCardChipItem] = []
            for (idx, m) in spanMatches.enumerated() where m.numberOfRanges > 2 {
                let attrs = ns.substring(with: m.range(at: 1))
                let inner = ns.substring(with: m.range(at: 2))
                guard attrs.localizedCaseInsensitiveContains("background")
                        || attrs.localizedCaseInsensitiveContains("border-radius") else {
                    continue
                }
                let bg = extractCSSProperty(styleBackgroundRegex, in: attrs)
                let fg = extractCSSProperty(styleColorRegex, in: attrs)
                let icon = extractFirstHAIcon(in: inner)
                let text = stripHTML(inner)
                if !text.isEmpty || icon != nil {
                    chips.append(
                        ButtonCardChipItem(
                            id: "\(fieldKey)-chip-\(idx)",
                            icon: icon,
                            text: text,
                            background: bg,
                            foreground: fg
                        )
                    )
                }
            }
            if !chips.isEmpty {
                return [.chips(chips)]
            }
        }

        // 5. Generic icon + text lines
        let lines = extractIconTextLines(from: trimmed, idPrefix: "\(fieldKey)-line")
        if !lines.isEmpty {
            return [.textLines(lines)]
        }

        return []
    }

    private static func extractDirectChildDivColumns(from html: String, fieldKey: String) -> [ButtonCardColumnItem] {
        // Strip outer wrapper `<div ...>...</div>`
        guard let firstClose = html.firstIndex(of: ">"),
              let lastOpen = html.range(of: "</div>", options: [.backwards, .caseInsensitive])?.lowerBound,
              firstClose < lastOpen else {
            return []
        }
        let inner = String(html[html.index(after: firstClose)..<lastOpen])

        guard let tagRegex = try? NSRegularExpression(pattern: #"<(/?)div\b[^>]*>"#, options: .caseInsensitive) else {
            return []
        }
        let ns = inner as NSString
        let matches = tagRegex.matches(in: inner, range: NSRange(location: 0, length: ns.length))
        var depth = 0
        var startContentOffset: Int?
        var chunks: [String] = []

        for match in matches {
            let isClosing = ns.substring(with: match.range(at: 1)) == "/"
            if !isClosing {
                if depth == 0 {
                    startContentOffset = match.range.location + match.range.length
                }
                depth += 1
            } else {
                depth -= 1
                if depth == 0, let start = startContentOffset {
                    let len = match.range.location - start
                    if len > 0 {
                        chunks.append(ns.substring(with: NSRange(location: start, length: len)))
                    }
                    startContentOffset = nil
                }
            }
        }

        return chunks.enumerated().compactMap { idx, chunk in
            let icon = extractFirstHAIcon(in: chunk)
            let iconColor = extractCSSProperty(styleColorRegex, in: chunk)
            let lines = extractIconTextLines(from: chunk, idPrefix: "\(fieldKey)-c\(idx)")
                .map(\.text)
                .filter { !$0.isEmpty }
            guard !lines.isEmpty || icon != nil else { return nil }
            return ButtonCardColumnItem(id: "\(fieldKey)-col-\(idx)", icon: icon, iconColor: iconColor, lines: lines)
        }
    }

    private static func extractIconTextLines(from html: String, idPrefix: String) -> [ButtonCardIconText] {
        let normalized = html
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "</div>", with: "</div>\n", options: .caseInsensitive)

        let rawSegments = normalized.components(separatedBy: .newlines)
        var lines: [ButtonCardIconText] = []
        for (idx, segment) in rawSegments.enumerated() {
            let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let icon = extractFirstHAIcon(in: trimmed)
            let color = extractCSSProperty(styleColorRegex, in: trimmed)
            let text = stripHTML(trimmed)
            if !text.isEmpty || icon != nil {
                lines.append(ButtonCardIconText(id: "\(idPrefix)-\(idx)", icon: icon, text: text, color: color))
            }
        }
        return lines
    }

    private static func extractFirstHAIcon(in html: String) -> String? {
        let ns = html as NSString
        guard let match = haIconRegex?.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        return ns.substring(with: match.range(at: 1))
    }

    private static func extractCSSProperty(_ regex: NSRegularExpression?, in text: String) -> String? {
        let ns = text as NSString
        guard let match = regex?.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        let val = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        return val.isEmpty ? nil : val
    }

    private static func extractAttribute(_ name: String, from tag: String) -> String? {
        let pattern = #"\b\#(name)\s*=\s*['"]([^'"]+)['"]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else {
            return nil
        }
        let val = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        return val.isEmpty ? nil : val
    }

    public static func stripHTML(_ input: String) -> String {
        var cleaned = input
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&middot;", with: "·", options: .caseInsensitive)
            .replacingOccurrences(of: "&deg;", with: "°", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
        if let regex = htmlTagRegex {
            let ns = cleaned as NSString
            cleaned = regex.stringByReplacingMatches(in: cleaned, options: [], range: NSRange(location: 0, length: ns.length), withTemplate: " ")
        }
        return cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
