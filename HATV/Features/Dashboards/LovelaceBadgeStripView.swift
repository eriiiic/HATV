import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant Lovelace badges (`hui-view-badges`, `hui-entity-badge`, `hui-state-label-badge`,
/// `hui-entity-filter-badge`, `hui-alert-badge`, `hui-shortcut-badge`, `energy/*-total`, and `custom:mushroom-template-badge`)
/// with multi-row centered flow wrapping and authentic `ha-badge` styling matching iPhone & Android Companion apps.
struct LovelaceBadgeStripView: View {
    @Environment(\.haTheme) private var theme
    let badges: [LovelaceBadgeConfig]
    @Bindable var store: AppStore
    var alignment: HorizontalAlignment = .center
    /// Set only on the view's main badge strip: its first badge receives focus from the top bar.
    var entryFocus: FocusState<Bool>.Binding?
    /// One row that scrolls sideways when the badges don't fit, instead of wrapping onto more rows.
    var singleRow: Bool = false

    var body: some View {
        let expanded = expandBadges(badges)
        if !expanded.isEmpty, singleRow {
            ViewThatFits(in: .horizontal) {
                badgeRow(expanded)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
                ScrollView(.horizontal, showsIndicators: false) {
                    badgeRow(expanded)
                        .padding(.horizontal, 4)
                }
                .scrollClipDisabled()
            }
            .padding(.vertical, 2)
        } else if !expanded.isEmpty {
            HAFlowLayout(alignment: alignment, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(expanded) { badge in
                    badgeItem(badge)
                        .modifier(OptionalFocusedModifier(binding: badge.id == expanded.first?.id ? entryFocus : nil))
                }
            }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
            .padding(.vertical, 2)
        }
    }

    private func badgeRow(_ expanded: [LovelaceBadgeConfig]) -> some View {
        HStack(spacing: 8) {
            ForEach(expanded) { badge in
                badgeItem(badge)
                    .modifier(OptionalFocusedModifier(binding: badge.id == expanded.first?.id ? entryFocus : nil))
            }
        }
    }

    private func expandBadges(_ input: [LovelaceBadgeConfig]) -> [LovelaceBadgeConfig] {
        var output: [LovelaceBadgeConfig] = []
        let allowedFilterStates: (LovelaceBadgeConfig) -> Set<String> = { badge in
            Set(badge.stateFilter.map { $0.lowercased() })
        }

        for badge in input {
            guard badge.isVisible(using: store.entity(for:)) else { continue }

            if badge.type == "entity-filter" {
                let allowed = allowedFilterStates(badge)
                for (idx, row) in badge.filterEntities.enumerated() where !row.entityID.isEmpty {
                    guard let snap = store.entity(for: row.entityID) else { continue }
                    if !allowed.isEmpty && !allowed.contains(snap.state.lowercased()) {
                        continue
                    }
                    if !badge.filterConditions.isEmpty,
                       !badge.filterConditions.allSatisfy({ $0.isSatisfied(candidateEntity: snap, using: store.entity(for:)) }) {
                        continue
                    }
                    output.append(
                        LovelaceBadgeConfig(
                            id: "\(badge.id)-ef-\(idx)-\(row.entityID)",
                            type: "entity",
                            entityID: row.entityID,
                            name: row.name ?? badge.name,
                            icon: row.icon ?? badge.icon,
                            color: badge.color,
                            showName: row.name != nil || badge.showName,
                            showState: badge.showState,
                            showIcon: badge.showIcon,
                            tapAction: row.tapAction ?? badge.tapAction,
                            holdAction: row.holdAction ?? badge.holdAction
                        )
                    )
                }
            } else {
                output.append(badge)
            }
        }
        return output
    }

    @ViewBuilder
    private func badgeItem(_ badge: LovelaceBadgeConfig) -> some View {
        let entity = badge.entityID.flatMap(store.entity(for:))
        let resolvedColorRaw = badge.color.flatMap { store.resolveTemplateText($0) }
        let tint = resolveBadgeTint(badge: badge, entity: entity, resolvedColorRaw: resolvedColorRaw)
        let resolvedIconRaw = badge.icon.flatMap { store.resolveTemplateText($0) }
        let symbol = resolveBadgeSymbol(badge: badge, entity: entity, resolvedIconRaw: resolvedIconRaw)
        let avatarSource = resolveAvatarSource(badge: badge, entity: entity)
        let texts = resolveBadgeTexts(badge: badge, entity: entity)
        let a11ySummary = [texts.label, texts.content].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")

        Button {
            Task {
                if let tap = badge.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: badge.entityID)
                } else if let entityID = badge.entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            HStack(spacing: 8) {
                if badge.showIcon {
                    if let avatarSource, !avatarSource.isEmpty {
                        HAAuthenticatedImageView(source: avatarSource, store: store) {
                            Image(systemName: symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(tint)
                        }
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                }

                if texts.label != nil || texts.content != nil {
                    // Label and value sit on one line so a badge keeps the strip's single-row height.
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let topLabel = texts.label, !topLabel.isEmpty {
                            Text(topLabel)
                                .font(HATypography.caption)
                                // .secondary was too faint on the badge capsule over a bright wallpaper.
                                .foregroundStyle(Color.primary.opacity(0.72))
                                .lineLimit(1)
                        }
                        if let mainContent = texts.content, !mainContent.isEmpty {
                            Text(mainContent)
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .padding(.leading, (badge.showIcon && avatarSource != nil) ? 5 : 12)
            .padding(.trailing, (texts.label == nil && texts.content == nil) ? 10 : 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
        }
        .buttonStyle(HABadgeCapsuleButtonStyle(tint: tint))
        .accessibilityLabel(a11ySummary.isEmpty ? (entity?.friendlyName ?? badge.name ?? badge.type) : a11ySummary)
        .onPlayPauseCommand {
            if badge.holdAction != nil || badge.entityID != nil {
                Task {
                    await store.executeHoldAction(badge.holdAction, fallbackEntityID: badge.entityID)
                }
            }
        }
        .contextMenu {
            if let holdAction = badge.holdAction {
                Button("Hold Action") {
                    Task {
                        await store.executeHoldAction(holdAction, fallbackEntityID: badge.entityID)
                    }
                }
            }
            if let entityID = badge.entityID {
                Button("More Info") {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
                FavoriteToggleMenuButton(entityID: entityID, store: store)
            }
        }
    }

    private func resolveBadgeTint(
        badge: LovelaceBadgeConfig,
        entity: HAEntitySnapshot?,
        resolvedColorRaw: String?
    ) -> Color {
        if badge.type == "alert" {
            return HAEntityColor.resolveLovelaceColor(resolvedColorRaw, fallbackEntity: entity) ?? .haError
        }
        if badge.type.contains("mushroom-template") || badge.type == "shortcut" {
            return HAEntityColor.resolveLovelaceColor(resolvedColorRaw, fallbackEntity: entity)
                ?? entity.map(HAEntityColor.accent(for:))
                ?? theme.primaryAccent
        }
        if let customColor = resolvedColorRaw, !customColor.isEmpty {
            if let entity {
                return entity.isActive
                    ? (HAEntityColor.resolveLovelaceColor(customColor, fallbackEntity: entity) ?? theme.primaryAccent)
                    : Color.secondary
            }
            return HAEntityColor.resolveLovelaceColor(customColor) ?? theme.primaryAccent
        }
        if let entity {
            return HAEntityColor.accent(for: entity)
        }
        return theme.primaryAccent
    }

    private func resolveBadgeSymbol(
        badge: LovelaceBadgeConfig,
        entity: HAEntitySnapshot?,
        resolvedIconRaw: String?
    ) -> String {
        if let resolvedIconRaw, !resolvedIconRaw.isEmpty, !resolvedIconRaw.contains("{{"), !resolvedIconRaw.contains("{%") {
            return HAIconResolver.symbolName(forRawIcon: resolvedIconRaw)
        }
        if let entity {
            return HAIconResolver.symbolName(for: entity)
        }
        switch badge.type {
        case "power-total": return "bolt.fill"
        case "gas-total": return "flame.fill"
        case "water-total": return "drop.fill"
        case "alert": return "exclamationmark.triangle.fill"
        case "shortcut": return "arrow.up.forward.circle.fill"
        default: return "circle.fill"
        }
    }

    private func resolveAvatarSource(badge: LovelaceBadgeConfig, entity: HAEntitySnapshot?) -> String? {
        if let rawPic = badge.imagePath,
           let resolved = store.resolveTemplateText(rawPic),
           !resolved.isEmpty,
           !resolved.contains("{{"),
           !resolved.contains("{%") {
            return resolved
        }
        if badge.showEntityPicture || entity?.domain == .person {
            if let entityPic = entity?.entityPicturePath, !entityPic.isEmpty {
                return entityPic
            }
        }
        return nil
    }

    private func resolveBadgeTexts(badge: LovelaceBadgeConfig, entity: HAEntitySnapshot?) -> (label: String?, content: String?) {
        // 1. `custom:mushroom-template-badge` or `shortcut`
        if badge.type.contains("mushroom-template") || badge.type == "shortcut" {
            let top = badge.labelTemplate.flatMap { store.displayTemplateText($0, placeholder: "") }
            let main = badge.contentTemplate.flatMap { store.displayTemplateText($0) }
                ?? badge.name.flatMap { store.displayTemplateText($0) }
                ?? entity?.formattedState
            return (Self.visibleBadgeText(top), Self.visibleBadgeText(main))
        }

        // 2. Energy total badges (`power-total`, `gas-total`, `water-total`)
        if badge.type == "power-total" || badge.type == "gas-total" || badge.type == "water-total" {
            let ids: [String] = switch badge.type {
            case "gas-total": store.energyPrefs?.gasIDs ?? []
            case "water-total": store.energyPrefs?.waterIDs ?? []
            default: store.energyPrefs?.gridConsumptionIDs ?? []
            }
            let firstSnap = ids.compactMap(store.entity(for:)).first
            let resolvedLabel = badge.name.flatMap { store.displayTemplateText($0) }
            return (resolvedLabel, firstSnap?.formattedState ?? badge.type.replacingOccurrences(of: "-total", with: "").capitalized)
        }

        // 3. Standard `entity`, `state-label`, & `alert` badges (`ha-badge` label + content layout)
        let resolvedName = badge.name.flatMap { store.displayTemplateText($0) } ?? entity?.friendlyName
        let stateText = formatStateContent(badge: badge, entity: entity)

        if badge.showState && badge.showName {
            return (resolvedName, stateText)
        }
        if badge.showState {
            return (nil, stateText)
        }
        if badge.showName {
            return (nil, resolvedName)
        }
        return (nil, nil)
    }

    /// Template results such as `false`, `None` or an empty string mean "nothing to show", not text.
    static func visibleBadgeText(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        switch trimmed.lowercased() {
        case "false", "none", "null", "undefined", "unknown", "unavailable": return nil
        default: return trimmed
        }
    }

    private func formatStateContent(badge: LovelaceBadgeConfig, entity: HAEntitySnapshot?) -> String? {
        guard let entity else { return badge.name.flatMap { store.displayTemplateText($0) } }
        guard !badge.stateContent.isEmpty else {
            return entity.formattedState
        }

        let parts: [String] = badge.stateContent.compactMap { token in
            switch token {
            case "state":
                return entity.formattedState
            case "name":
                return badge.name.flatMap { store.displayTemplateText($0) } ?? entity.friendlyName
            case "last_changed", "last_updated":
                return entity.secondaryStatus ?? entity.formattedState
            default:
                guard let attr = entity.attributes[token] else { return nil }
                if let s = attr.stringValue, !s.isEmpty { return s }
                if let d = attr.doubleValue {
                    return d.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(d))" : String(format: "%.1f", d)
                }
                if let b = attr.boolValue { return b ? "On" : "Off" }
                return nil
            }
        }
        return parts.isEmpty ? entity.formattedState : parts.joined(separator: " · ")
    }
}

/// Capsule button style matching Home Assistant's `ha-badge` (`var(--ha-card-background)`, 1pt divider border, `--badge-color` focus ring).
private struct HABadgeCapsuleButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, tint: tint)
    }

    private struct BodyView: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.haTheme) private var theme
        let configuration: Configuration
        let tint: Color

        var body: some View {
            configuration.label
                .background {
                    Capsule()
                        .fill(theme.cardSurfaceColor.opacity(theme.cardFillOpacity))
                    if isFocused {
                        Capsule()
                            .fill(tint.opacity(0.18))
                    }
                }
                .overlay {
                    Capsule()
                        .strokeBorder(
                            isFocused ? tint : theme.cardBorderBaseColor.opacity(max(theme.cardBorderOpacity, 0.14)),
                            lineWidth: isFocused ? 2 : 1
                        )
                }
                .shadow(
                    color: isFocused ? tint.opacity(0.30) : .black.opacity(0.18),
                    radius: isFocused ? 10 : 3,
                    y: isFocused ? 4 : 1
                )
                .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0)))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isFocused)
                .environment(\.colorScheme, theme.cardColorScheme)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LovelaceBadgeStripView(
            badges: [
                LovelaceBadgeConfig(id: "b1", entityID: "sensor.salon", name: "Salon", showName: true, showState: true),
                LovelaceBadgeConfig(id: "b2", type: "shortcut", contentTemplate: "Cameras", icon: "mdi:cctv", color: "cyan"),
            ],
            store: AppStore()
        )
    }
}
