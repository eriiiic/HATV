import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders HACS `custom:mushroom-chips-card` horizontal pill rows (`back`, `weather`, `template`,
/// `conditional`, `action`, `light`, and `entity` chips) with live Jinja2 evaluation.
struct MushroomChipsCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let resolvedChips = card.chips.compactMap(unwrapChip(_:))

        if !resolvedChips.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(resolvedChips) { chip in
                        chipButton(for: chip)
                    }
                }
                .padding(.vertical, 2)
            }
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
        let resolvedIconRaw = chip.icon.flatMap { store.resolveTemplateText($0) ?? $0 }
        let resolvedColorRaw = chip.iconColor.flatMap { store.resolveTemplateText($0) ?? $0 }
        let accent = HAEntityColor.resolveLovelaceColor(resolvedColorRaw, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary

        Button {
            Task {
                await handleChipTap(chip, entity: entity)
            }
        } label: {
            HStack(spacing: 6) {
                if let symbol = chipSymbol(chip: chip, entity: entity, resolvedIconRaw: resolvedIconRaw) {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }

                if let label = chipText(chip: chip, entity: entity), !label.isEmpty {
                    Text(label)
                        .font(HATypography.captionBold)
                        .foregroundStyle(.primary)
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
        if let resolvedIconRaw, !resolvedIconRaw.contains("{{"), !resolvedIconRaw.isEmpty {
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
            if !tmpl.contains("{{") && !tmpl.contains("{%") {
                return tmpl
            }
            return entity?.formattedState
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
