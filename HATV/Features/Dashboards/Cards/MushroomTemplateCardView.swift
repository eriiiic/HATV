import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders HACS `custom:mushroom-template-card` using live Home Assistant WebSocket Jinja2 template rendering
/// (`primary`, `secondary`, `icon`, `icon_color`) styled identically to `HATileCard`.
struct MushroomTemplateCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let primaryText = resolveDisplay(card.primaryTemplate ?? card.title, fallback: entity?.friendlyName ?? "Status")
        let secondaryText = resolveDisplay(card.secondaryTemplate ?? card.subtitle, fallback: entity?.formattedState)
        let rawIcon = card.icon.flatMap { store.resolveTemplateText($0) ?? ($0.contains("{{") ? nil : $0) }
        let symbol = rawIcon.map { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "sparkles"
        let rawColor = card.color.flatMap { store.resolveTemplateText($0) ?? ($0.contains("{{") ? nil : $0) }
        let accent = HAEntityColor.resolveLovelaceColor(rawColor, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
        let isActive = (rawColor != nil && rawColor?.lowercased() != "disabled" && rawColor?.lowercased() != "grey")
            || (entity?.isActive == true)

        Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: entity?.entityID)
                } else if let entity {
                    await store.performPrimaryAction(for: entity)
                }
            }
        } label: {
            if card.vertical {
                VStack(spacing: 8) {
                    iconCircle(symbol: symbol, accent: accent, isActive: isActive)
                    VStack(spacing: 2) {
                        Text(primaryText)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let secondaryText, !secondaryText.isEmpty {
                            Text(secondaryText)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 12) {
                    iconCircle(symbol: symbol, accent: accent, isActive: isActive)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(primaryText)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let secondaryText, !secondaryText.isEmpty {
                            Text(secondaryText)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
            }
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        .contextMenu {
            if let entity {
                Button {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                } label: {
                    Label("More Info & Controls", systemImage: "slider.horizontal.3")
                }
            }
        }
    }

    private func iconCircle(symbol: String, accent: Color, isActive: Bool) -> some View {
        Circle()
            .fill(isActive ? accent.opacity(0.20) : Color.white.opacity(0.08))
            .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                    .foregroundStyle(isActive ? accent : .secondary)
            }
    }

    private func resolveDisplay(_ templateOrPlain: String?, fallback: String?) -> String {
        guard let templateOrPlain, !templateOrPlain.isEmpty else {
            return fallback ?? ""
        }
        if let rendered = store.resolveTemplateText(templateOrPlain) {
            return rendered
        }
        return fallback ?? "…"
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MushroomTemplateCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:mushroom-template-card"),
                    "primary": .string("Chauffage Matemale"),
                    "secondary": .string("Confort · 20.5 °C"),
                    "icon": .string("mdi:radiator"),
                    "icon_color": .string("orange"),
                ],
                idPrefix: "mt"
            ),
            store: AppStore()
        )
        .frame(width: 360)
    }
}
