import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders HACS `custom:mushroom-chips-card` multi-row wrapping pill rows (`back`, `weather`, `template`,
/// `conditional`, `action`, `light`, `alarm-control-panel`, and `entity` chips) with live Jinja2 evaluation and avatars.
struct MushroomChipsCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var chipAlignment: HorizontalAlignment {
        switch card.raw["alignment"]?.stringValue?.lowercased() {
        case "center": .center
        case "end", "right": .trailing
        default: .leading
        }
    }

    var body: some View {
        let resolvedChips = card.chips.compactMap(unwrapChip(_:))

        if !resolvedChips.isEmpty {
            HAFlowLayout(alignment: chipAlignment, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(resolvedChips) { chip in
                    if chip.type == "spacer" {
                        Spacer(minLength: 16)
                            .frame(width: 24, height: 1)
                    } else {
                        chipButton(for: chip)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: chipAlignment, vertical: .center))
            .padding(.vertical, 2)
            .focusSection()
        }
    }

    private func unwrapChip(_ chip: LovelaceChipConfig) -> LovelaceChipConfig? {
        if chip.type == "conditional" {
            let visible = chip.conditions.allSatisfy { $0.isSatisfied(using: store.entity(for:)) }
            guard visible, let child = chip.childChip?.value else { return nil }
            return unwrapChip(child)
        }
        if !chip.conditions.isEmpty {
            guard chip.conditions.allSatisfy({ $0.isSatisfied(using: store.entity(for:)) }) else {
                return nil
            }
        }
        return chip
    }

    @ViewBuilder
    private func chipButton(for chip: LovelaceChipConfig) -> some View {
        let entity = chip.entityID.flatMap(store.entity(for:))
        let resolvedIconRaw = chip.icon.flatMap { raw in
            AppStore.containsJinjaTemplate(raw) ? store.resolveTemplateText(raw) : raw
        }
        let resolvedColorRaw = chip.iconColor.flatMap { raw in
            AppStore.containsJinjaTemplate(raw) ? store.resolveTemplateText(raw) : raw
        }
        let accent = HAEntityColor.resolveLovelaceColor(resolvedColorRaw, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
        let avatarSource = resolveChipAvatar(chip: chip, entity: entity)
        let label = chipText(chip: chip, entity: entity)

        Button {
            Task {
                await handleChipTap(chip, entity: entity)
            }
        } label: {
            HStack(spacing: 6) {
                if let avatarSource, !avatarSource.isEmpty {
                    HAAuthenticatedImageView(source: avatarSource, store: store) {
                        Image(systemName: "person.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 24, height: 24)
                    .clipShape(Circle())
                } else if let symbol = chipSymbol(chip: chip, entity: entity, resolvedIconRaw: resolvedIconRaw) {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                }

                if let label, !label.isEmpty {
                    Text(label)
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(
            HAPillButtonStyle(
                isSelected: entity?.isActive == true,
                tint: accent,
                cornerRadius: 18
            )
        )
        .accessibilityLabel(label ?? entity?.friendlyName ?? chip.type.capitalized)
        .contextMenu {
            if chip.holdAction != nil || entity != nil {
                Button {
                    Task { await store.executeHoldAction(chip.holdAction, fallbackEntityID: entity?.entityID) }
                } label: {
                    Label("More Info", systemImage: "info.circle")
                }
            }
        }
        .onPlayPauseCommand {
            if chip.holdAction != nil || entity != nil {
                Task { await store.executeHoldAction(chip.holdAction, fallbackEntityID: entity?.entityID) }
            }
        }
    }

    private func resolveChipAvatar(chip: LovelaceChipConfig, entity: HAEntitySnapshot?) -> String? {
        if let pic = chip.pictureTemplate {
            let resolved = AppStore.containsJinjaTemplate(pic) ? store.resolveTemplateText(pic) : pic
            if let resolved, !resolved.isEmpty {
                return resolved
            }
        }
        if chip.useEntityPicture, let entityPic = entity?.entityPicturePath, !entityPic.isEmpty {
            return entityPic
        }
        return nil
    }

    private func handleChipTap(_ chip: LovelaceChipConfig, entity: HAEntitySnapshot?) async {
        if chip.type == "back" {
            store.navigateBackFromSubview()
            return
        }
        if let tap = chip.tapAction {
            await store.executeLovelaceAction(tap, fallbackEntityID: entity?.entityID)
        } else if let entity {
            await store.performPrimaryAction(for: entity)
        }
    }

    private func chipSymbol(chip: LovelaceChipConfig, entity: HAEntitySnapshot?, resolvedIconRaw: String?) -> String? {
        if chip.type == "back" {
            return "chevron.left"
        }
        if chip.type == "weather" {
            return HAIconResolver.weatherSymbolName(for: entity?.state)
        }
        if let resolvedIconRaw, !resolvedIconRaw.isEmpty {
            return HAIconResolver.symbolName(forRawIcon: resolvedIconRaw)
        }
        if let entity {
            return HAIconResolver.symbolName(for: entity)
        }
        return chip.type == "menu" ? "line.3.horizontal" : nil
    }

    private func chipText(chip: LovelaceChipConfig, entity: HAEntitySnapshot?) -> String? {
        if chip.type == "back" {
            return store.isShowingSubview ? "Back" : nil
        }
        if chip.contentInfo == "none" {
            return nil
        }
        if chip.contentInfo == "name" {
            return entity?.friendlyName
        }
        if chip.type == "weather", let entity {
            var parts: [String] = []
            if chip.showTemperature { parts.append(entity.formattedState) }
            if chip.showConditions, let cond = entity.secondaryStatus { parts.append(cond) }
            return parts.joined(separator: " · ")
        }
        if let tmpl = chip.contentTemplate {
            if let rendered = store.resolveTemplateText(tmpl) {
                return rendered
            }
            if !AppStore.containsJinjaTemplate(tmpl) {
                return tmpl
            }
            return entity?.formattedState ?? "…"
        }
        return entity?.formattedState
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MushroomChipsCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:mushroom-chips-card"),
                    "alignment": .string("center"),
                    "chips": .array([
                        .object(["type": .string("template"), "icon": .string("mdi:home"), "content": .string("21.5 °C")]),
                    ]),
                ],
                idPrefix: "chips"
            ),
            store: AppStore()
        )
    }
}
