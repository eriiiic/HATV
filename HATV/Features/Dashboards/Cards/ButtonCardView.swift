import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:button-card`, supporting:
/// - Multi-level `button_card_templates` inheritance
/// - Live `JavaScriptCore` evaluation of `[[[ ... ]]]` templates (`name`, `icon`, `label`, `styles`, `custom_fields`, `confirmation`)
/// - Composite room / weather / header / summary cards with photo banners, person avatars, metric readouts,
///   colored status chips, and embedded `custom_fields.*.card` sub-cards (e.g. horizontal `chip_row` controls & charts)
/// - Compact interactive chip / tile button-cards with dynamic accent/border styling and Siri Remote focus.
struct ButtonCardView: View {
    @Environment(\.haTheme) private var theme
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var showName: Bool {
        card.raw["show_name"]?.boolValue ?? true
    }

    private var showIcon: Bool {
        card.raw["show_icon"]?.boolValue ?? true
    }

    private var showLabel: Bool {
        card.raw["show_label"]?.boolValue ?? false
    }

    private var showState: Bool {
        card.raw["show_state"]?.boolValue ?? false
    }

    private var hasActiveTapAction: Bool {
        guard let tap = card.tapAction else {
            return card.entityID != nil
        }
        if case .none = tap { return false }
        return true
    }

    var body: some View {
        let eval = ButtonCardJSEvaluator.evaluateCard(
            card,
            entities: store.entities,
            areas: store.areas,
            entitiesRevision: store.entitiesRevision
        )
        let hasEmbeddedCards = !card.customFieldCards.isEmpty
        let hasHTMLFields = !eval.customFieldHTML.isEmpty

        if hasEmbeddedCards && !hasHTMLFields && !showName && !showIcon {
            // Pure layout container (e.g. `chip_row` with `a`, `b`, `c` sub-cards)
            horizontalSubCardRow
        } else if hasEmbeddedCards || hasHTMLFields {
            compositeButtonCard(eval: eval)
        } else {
            leafButtonCard(eval: eval)
        }
    }

    // MARK: - 1. Horizontal Sub-Card Row Container (`chip_row`)

    @ViewBuilder
    private var horizontalSubCardRow: some View {
        let orderedCards: [LovelaceCardConfig] = card.customFieldOrder.compactMap { card.customFieldCards[$0] }
        let visibleCards = orderedCards.filter { $0.isVisible(using: store.entity(for:)) }
        if !visibleCards.isEmpty {
            HStack(alignment: .center, spacing: 8) {
                ForEach(visibleCards) { child in
                    LovelaceCardRouterView(card: child, store: store)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: - 2. Composite / Room / Weather / Header / Summary Button-Card

    private struct PartitionedBlocks {
        var photoURL: String?
        var peopleAvatars: [ButtonCardAvatarItem] = []
        var headerMetric: (value: String, color: String?, sublines: [ButtonCardIconText])?
        var bodyBlocks: [(id: String, block: ButtonCardVisualBlock)] = []
    }

    private func partitionCustomBlocks(from fields: [(key: String, html: String)]) -> PartitionedBlocks {
        var result = PartitionedBlocks()
        for field in fields {
            let blocks = ButtonCardHTMLParser.parse(fieldKey: field.key, html: field.html)
            for (idx, block) in blocks.enumerated() {
                switch block {
                case .photoBanner(let url):
                    if result.photoURL == nil {
                        result.photoURL = url
                    } else {
                        result.bodyBlocks.append((id: "\(field.key)-\(idx)", block: block))
                    }
                case .peopleAvatars(let avatars):
                    if result.peopleAvatars.isEmpty {
                        result.peopleAvatars = avatars
                    } else {
                        result.bodyBlocks.append((id: "\(field.key)-\(idx)", block: block))
                    }
                case .metric(let value, let color, let sublines):
                    if result.headerMetric == nil && (field.key == "temp" || field.key == "head" || field.key == "metric") {
                        result.headerMetric = (value, color, sublines)
                    } else {
                        result.bodyBlocks.append((id: "\(field.key)-\(idx)", block: block))
                    }
                default:
                    result.bodyBlocks.append((id: "\(field.key)-\(idx)", block: block))
                }
            }
        }
        return result
    }

    @ViewBuilder
    private func compositeButtonCard(eval: ButtonCardEvaluation) -> some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let resolvedTitle = showName ? (eval.name.flatMap { store.displayTemplateText($0) } ?? eval.name) : nil
        let resolvedLabel = showLabel ? (eval.label.flatMap { store.displayTemplateText($0) } ?? eval.label) : nil
        let resolvedIcon = showIcon ? eval.icon : nil
        let iconAccent = resolveCSSColor(eval.iconColor, fallbackEntity: entity)
            ?? HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? theme.primaryAccent
        let borderAccent = extractBorderColor(eval.cardBorder)
        let bgTint = resolveCSSColor(eval.cardBackground, fallbackEntity: entity)

        let partitioned = partitionCustomBlocks(from: eval.customFieldHTML)
        let photoURL = partitioned.photoURL
        let peopleAvatars = partitioned.peopleAvatars
        let headerMetric = partitioned.headerMetric
        let bodyBlocks = partitioned.bodyBlocks

        let orderedSubCards: [LovelaceCardConfig] = card.customFieldOrder.compactMap { card.customFieldCards[$0] }
            .filter { $0.isVisible(using: store.entity(for:)) }

        let surfaceContent = VStack(alignment: .leading, spacing: 12) {
            // Header Row: Icon + Name + Optional Photo Pill / People Avatars + Right Metric
            let hasHeaderContent = (resolvedTitle != nil && !(resolvedTitle?.isEmpty ?? true))
                || resolvedIcon != nil
                || photoURL != nil
                || !peopleAvatars.isEmpty
                || headerMetric != nil

            if hasHeaderContent {
                HStack(alignment: .center, spacing: 12) {
                    if let resolvedIcon, !resolvedIcon.isEmpty {
                        Circle()
                            .fill(iconAccent.opacity(0.18))
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(systemName: HAIconResolver.symbolName(forRawIcon: resolvedIcon, fallback: "square.grid.2x2.fill"))
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(iconAccent)
                            }
                    }

                    if let resolvedTitle, !resolvedTitle.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(resolvedTitle)
                                .font(HATypography.cardTitle)
                                .foregroundStyle(resolveCSSColor(eval.nameColor, fallbackEntity: entity) ?? Color.primary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                            if let resolvedLabel, !resolvedLabel.isEmpty {
                                Text(resolvedLabel)
                                    .font(HATypography.caption)
                                    .foregroundStyle(resolveCSSColor(eval.labelColor, fallbackEntity: entity) ?? Color.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .layoutPriority(1)
                    }

                    if let photoURL {
                        HAAuthenticatedImageView(source: photoURL, store: store) {
                            Color.white.opacity(0.06)
                        }
                        .frame(minWidth: 0, maxWidth: 160, minHeight: 46, maxHeight: 50)
                        .clipShape(Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                        }
                    }

                    Spacer(minLength: 8)

                    if !peopleAvatars.isEmpty {
                        peopleAvatarStrip(avatars: peopleAvatars)
                    }

                    if let metric = headerMetric {
                        metricReadoutView(value: metric.value, color: metric.color, sublines: metric.sublines, entity: entity)
                            .layoutPriority(2)
                    }
                }
            }

            // Body visual blocks (status chips, forecast text lines, etc.)
            ForEach(bodyBlocks, id: \.id) { item in
                visualBlockView(item.block, entity: entity)
            }

            // Embedded sub-cards (e.g., `controls` chip_row, `chart` apexcharts-card, `row` action buttons)
            ForEach(orderedSubCards) { subCard in
                LovelaceCardRouterView(card: subCard, store: store)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if hasActiveTapAction && orderedSubCards.isEmpty {
            Button {
                triggerTapAction(eval: eval, fallbackEntityID: entity?.entityID)
            } label: {
                surfaceContent
                    .padding(HATVMetrics.cardPadding)
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: borderAccent ?? iconAccent))
            .opacity(eval.cardOpacity ?? 1.0)
            .onPlayPauseCommand {
                if let doubleTap = card.doubleTapAction {
                    Task { await store.executeLovelaceAction(doubleTap, fallbackEntityID: entity?.entityID) }
                } else if let eid = entity?.entityID {
                    store.moreInfoPresentation = .init(entityID: eid)
                }
            }
            .contextMenu {
                if let doubleTap = card.doubleTapAction {
                    Button {
                        Task { await store.executeLovelaceAction(doubleTap, fallbackEntityID: entity?.entityID) }
                    } label: {
                        Label("Secondary Action", systemImage: "bolt.fill")
                    }
                }
                if let eid = entity?.entityID {
                    Button {
                        store.moreInfoPresentation = .init(entityID: eid)
                    } label: {
                        Label("More Info", systemImage: "info.circle")
                    }
                }
            }
        } else {
            HACardSurface {
                VStack(alignment: .leading, spacing: 10) {
                    if hasActiveTapAction {
                        Button {
                            triggerTapAction(eval: eval, fallbackEntityID: entity?.entityID)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "hand.tap.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(resolvedTitle ?? entity?.friendlyName ?? "Open")
                                    .font(HATypography.captionBold)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: borderAccent ?? iconAccent, cornerRadius: 10))
                    }
                    surfaceContent
                }
            }
            .overlay {
                if let borderAccent {
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .strokeBorder(borderAccent.opacity(0.85), lineWidth: 2)
                }
            }
            .background {
                if let bgTint {
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .fill(bgTint.opacity(0.35))
                }
            }
            .opacity(eval.cardOpacity ?? 1.0)
        }
    }

    // MARK: - 3. Leaf Interactive Button-Card (Chips, Door/Detector Tiles, Frost/Away Controls)

    @ViewBuilder
    private func leafButtonCard(eval: ButtonCardEvaluation) -> some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let resolvedName = showName
            ? (eval.name.flatMap { store.displayTemplateText($0) } ?? eval.name ?? entity?.friendlyName)
            : nil
        let resolvedLabel: String? = {
            if showLabel, let lbl = eval.label, !lbl.isEmpty {
                return store.displayTemplateText(lbl) ?? lbl
            }
            if showState {
                if let sd = eval.stateDisplay, !sd.isEmpty {
                    return store.displayTemplateText(sd) ?? sd
                }
                return entity?.formattedState
            }
            return nil
        }()
        let symbol = eval.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let iconColor = resolveCSSColor(eval.iconColor, fallbackEntity: entity)
            ?? HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? (entity.map(HAEntityColor.accent(for:)) ?? theme.primaryAccent)
        let nameColor = resolveCSSColor(eval.nameColor, fallbackEntity: entity) ?? Color.primary
        let labelColor = resolveCSSColor(eval.labelColor, fallbackEntity: entity) ?? Color.secondary
        let bgTint = resolveCSSColor(eval.cardBackground, fallbackEntity: entity)
        let borderTint = extractBorderColor(eval.cardBorder)
        let isCompactChip = !showLabel && !showState && card.raw["layout"]?.stringValue?.lowercased() == "icon_name"

        Button {
            triggerTapAction(eval: eval, fallbackEntityID: entity?.entityID)
        } label: {
            if isCompactChip {
                HStack(spacing: 7) {
                    if showIcon {
                        Image(systemName: symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(iconColor)
                    }
                    if let resolvedName, !resolvedName.isEmpty {
                        Text(resolvedName)
                            .font(HATypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(nameColor)
                            // Two lines break between words ("Hors / ligne") instead of truncating "Hors li…".
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if let bgTint {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(bgTint.opacity(0.65))
                    }
                }
                .overlay {
                    if let borderTint {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(borderTint.opacity(0.8), lineWidth: 1.5)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    if showIcon {
                        Circle()
                            .fill(iconColor.opacity(0.18))
                            .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                            .overlay {
                                Image(systemName: symbol)
                                    .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                                    .foregroundStyle(iconColor)
                            }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        if let resolvedName, !resolvedName.isEmpty {
                            Text(resolvedName)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(nameColor)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                        if let resolvedLabel, !resolvedLabel.isEmpty {
                            Text(resolvedLabel)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(labelColor)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
                .background {
                    if let bgTint {
                        RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                            .fill(bgTint.opacity(0.5))
                    }
                }
                .overlay {
                    if let borderTint {
                        RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                            .strokeBorder(borderTint.opacity(0.85), lineWidth: 1.5)
                    }
                }
            }
        }
        .buttonStyle(
            HAFocusableSurfaceButtonStyle(
                accent: borderTint ?? iconColor,
                cornerRadius: isCompactChip ? 12 : theme.cardCornerRadius
            )
        )
        .opacity(eval.cardOpacity ?? 1.0)
        .onPlayPauseCommand {
            if card.holdAction != nil || entity != nil {
                Task {
                    await store.executeHoldAction(card.holdAction, fallbackEntityID: entity?.entityID)
                }
            }
        }
        .contextMenu {
            if let holdAction = card.holdAction {
                Button("Hold Action") {
                    Task {
                        await store.executeHoldAction(holdAction, fallbackEntityID: entity?.entityID)
                    }
                }
            }
            if let entityID = entity?.entityID {
                Button("More Info") {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
                FavoriteToggleMenuButton(entityID: entityID, store: store)
            }
        }
    }

    // MARK: - Subviews for Parsed HTML Blocks

    @ViewBuilder
    private func peopleAvatarStrip(avatars: [ButtonCardAvatarItem]) -> some View {
        HStack(spacing: 8) {
            ForEach(avatars) { avatar in
                ZStack(alignment: .bottomTrailing) {
                    HAAuthenticatedImageView(source: avatar.imageURL, store: store) {
                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .overlay {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(Color.secondary)
                            }
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(avatar.isHome ? Color.haSuccess : Color.white.opacity(0.25), lineWidth: 2)
                    }
                    .opacity(avatar.isHome ? 1.0 : 0.45)

                    if avatar.isHome {
                        Circle()
                            .fill(Color.haSuccess)
                            .frame(width: 11, height: 11)
                            .overlay {
                                Circle().strokeBorder(Color.black.opacity(0.6), lineWidth: 1.5)
                            }
                    }
                }
            }
        }
    }

    static func hasVisibleContent(_ line: String) -> Bool {
        line.contains { $0.isLetter || $0.isNumber || $0.isSymbol }
    }

    @ViewBuilder
    private func metricReadoutView(
        value: String,
        color: String?,
        sublines: [ButtonCardIconText],
        entity: HAEntitySnapshot?
    ) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            // A value must never truncate ("10.…"): shrink it instead, and win the width over the title.
            Text(value)
                .font(HATypography.entityValue)
                .foregroundStyle(resolveCSSColor(color, fallbackEntity: entity) ?? Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            ForEach(sublines) { line in
                HStack(spacing: 4) {
                    if let icon = line.icon {
                        Image(systemName: HAIconResolver.symbolName(forRawIcon: icon, fallback: "circle.fill"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    Text(line.text)
                        .font(HATypography.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(resolveCSSColor(line.color, fallbackEntity: entity) ?? Color.secondary)
            }
        }
    }

    @ViewBuilder
    private func visualBlockView(_ block: ButtonCardVisualBlock, entity: HAEntitySnapshot?) -> some View {
        switch block {
        case .photoBanner(let url):
            HAAuthenticatedImageView(source: url, store: store) {
                Color.white.opacity(0.06)
            }
            .frame(maxWidth: .infinity, minHeight: 80, maxHeight: 110)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

        case .peopleAvatars(let avatars):
            peopleAvatarStrip(avatars: avatars)

        case .chips(let chips):
            HAFlowLayout(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(chips) { chip in
                    let bg = resolveCSSColor(chip.background, fallbackEntity: entity) ?? Color.white.opacity(0.12)
                    let fg = resolveCSSColor(chip.foreground, fallbackEntity: entity) ?? Color.primary
                    HStack(spacing: 5) {
                        if let icon = chip.icon {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: icon, fallback: "circle.fill"))
                                .font(.system(size: 13, weight: .semibold))
                        }
                        if !chip.text.isEmpty {
                            Text(chip.text)
                                .font(HATypography.caption)
                                .fontWeight(.medium)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .foregroundStyle(fg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(bg, in: Capsule())
                }
            }

        case .metric(let value, let color, let sublines):
            metricReadoutView(value: value, color: color, sublines: sublines, entity: entity)

        case .columns(let items):
            HStack(alignment: .top, spacing: 8) {
                ForEach(items) { col in
                    VStack(spacing: 4) {
                        if let firstLine = col.lines.first {
                            Text(firstLine)
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        if let icon = col.icon {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: icon, fallback: "cloud.sun.fill"))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(resolveCSSColor(col.iconColor, fallbackEntity: entity) ?? Color.haAccent)
                                .frame(height: 22)
                        }
                        // Skip punctuation-only lines (an empty precipitation field renders as ".").
                        ForEach(Array(col.lines.dropFirst().filter(Self.hasVisibleContent).enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(idx == 0 ? HATypography.callout : HATypography.caption)
                                .foregroundStyle(idx == 0 ? Color.primary : Color.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

        case .textLines(let lines):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines) { line in
                    HStack(spacing: 6) {
                        if let icon = line.icon {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: icon, fallback: "circle.fill"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(resolveCSSColor(line.color, fallbackEntity: entity) ?? theme.primaryAccent)
                        }
                        if !line.text.isEmpty {
                            Text(line.text)
                                .font(HATypography.body)
                                .foregroundStyle(resolveCSSColor(line.color, fallbackEntity: entity) ?? Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions & CSS Color Helpers

    private func triggerTapAction(eval: ButtonCardEvaluation, fallbackEntityID: String?) {
        guard let tap = card.tapAction else {
            if let fallbackEntityID {
                Task { await store.executeLovelaceAction(nil, fallbackEntityID: fallbackEntityID) }
            }
            return
        }
        let resolvedAction: LovelaceAction = {
            if case .confirmed(let inner, let rawText) = tap {
                let finalText = eval.confirmationText ?? ButtonCardJSEvaluator.stripJSTemplates(rawText)
                return .confirmed(action: inner, text: finalText)
            }
            return tap
        }()
        Task {
            await store.executeLovelaceAction(resolvedAction, fallbackEntityID: fallbackEntityID)
        }
    }

    private func resolveCSSColor(_ raw: String?, fallbackEntity: HAEntitySnapshot?) -> Color? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.contains("var(--secondary-text-color)") { return .secondary }
        if lower.contains("var(--primary-text-color)") { return .primary }
        if lower.contains("var(--primary-color)") { return theme.primaryAccent }
        if lower.contains("var(--accent-color)") { return .haAccent }
        if lower.contains("var(--secondary-background-color)") || lower.contains("var(--ha-card-background)") {
            return Color.primary.opacity(0.08)
        }
        if lower == "transparent" || lower == "none" { return nil }
        return HAEntityColor.resolveLovelaceColor(trimmed, fallbackEntity: fallbackEntity)
    }

    private func extractBorderColor(_ rawBorder: String?) -> Color? {
        guard let rawBorder, !rawBorder.isEmpty else { return nil }
        let lower = rawBorder.lowercased()
        if lower.contains("none") || lower.hasPrefix("0") { return nil }
        // First match functional CSS colors that contain internal spaces: rgba(...), rgb(...), hsla(...), hsl(...), var(...)
        if let regex = try? NSRegularExpression(pattern: #"(?:rgba?|hsla?|var)\([^)]+\)"#, options: .caseInsensitive),
           let match = regex.firstMatch(in: rawBorder, range: NSRange(location: 0, length: (rawBorder as NSString).length)) {
            let expr = (rawBorder as NSString).substring(with: match.range)
            if let color = resolveCSSColor(expr, fallbackEntity: nil) {
                return color
            }
        }
        // Fallback: match `#hex` or named color tokens at end of `1.5px solid #e53935`
        let tokens = rawBorder.split(whereSeparator: \.isWhitespace).map(String.init)
        for token in tokens.reversed() {
            if let color = resolveCSSColor(token, fallbackEntity: nil) {
                return color
            }
        }
        return nil
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        ButtonCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:button-card"),
                    "name": .string("Salon"),
                    "icon": .string("mdi:sofa"),
                ],
                idPrefix: "bc-preview"
            ),
            store: AppStore()
        )
        .frame(width: 460)
    }
}
