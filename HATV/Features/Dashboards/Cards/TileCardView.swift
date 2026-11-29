import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `tile`, `button`, `light` (`hui-light-card`), `humidifier` (`hui-humidifier-card`),
/// all interactive `custom:mushroom-*` tile cards (`entity`, `light`, `fan`, `cover`, `lock`, `alarm`,
/// `person`, `humidifier`, `number`, `select`, `vacuum`, `update`), `custom:button-card`, `custom:bubble-card`,
/// and `custom:bar-card`.
struct TileCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        // Support `custom:bubble-card` separator style natively as a section heading
        if card.kind == .bubbleCard, card.raw["card_type"]?.stringValue?.lowercased() == "separator" {
            HeadingCardView(card: card, store: store)
        } else if card.kind == .light {
            haLightCard
        } else if card.kind == .humidifier {
            haHumidifierCard
        } else if card.kind == .mushroomPerson {
            mushroomPersonCard
        } else if card.kind == .mushroomUpdate {
            mushroomUpdateCard
        } else if card.kind == .barCard {
            barCardView
        } else {
            standardOrMushroomTile
        }
    }

    // MARK: - 1. Standard `tile`, `button`, & `custom:mushroom-*` Tile

    private func stripButtonCardJSTemplate(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        let stripped = text.replacingOccurrences(
            of: #"\[\[\[[\s\S]*?\]\]\]"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? nil : stripped
    }

    @ViewBuilder
    private var standardOrMushroomTile: some View {
        let resolvedTitle = stripButtonCardJSTemplate(store.resolveTemplateText(card.title) ?? card.title)
        let resolvedSubtitle = stripButtonCardJSTemplate(store.resolveTemplateText(card.subtitle) ?? card.subtitle)

        if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            let customColor = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            let isVertical = card.vertical || card.kind == .button
            let hasBottomRow = !card.features.isEmpty || !card.headingBadges.isEmpty

            HATVEntityTile(
                entity: entity,
                customTitle: resolvedTitle,
                customSubtitle: resolvedSubtitle,
                customIcon: card.icon,
                customColor: customColor,
                vertical: isVertical,
                hasFeatures: hasBottomRow,
                onTap: {
                    Task {
                        if let tap = card.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                        } else if card.kind == .tile && !entity.domain.isToggleable {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } else {
                            await store.performPrimaryAction(for: entity)
                        }
                    }
                },
                onLongPress: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                features: {
                    if !card.features.isEmpty {
                        CardFeaturesBarView(features: card.features, entity: entity, store: store)
                    }
                    if !card.headingBadges.isEmpty {
                        LovelaceBadgeStripView(badges: card.headingBadges, store: store, alignment: .leading)
                    }
                }
            )
        } else {
            let tint = HAEntityColor.resolveLovelaceColor(card.color) ?? .haAccent
            Button {
                Task {
                    await store.executeLovelaceAction(card.tapAction, fallbackEntityID: card.entityID)
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(tint.opacity(0.18))
                        .frame(width: HATVMetrics.haTileIconCircleSize, height: HATVMetrics.haTileIconCircleSize)
                        .overlay {
                            Image(systemName: HAIconResolver.symbolName(forRawIcon: card.icon))
                                .font(.system(size: HATVMetrics.haTileIconGlyphSize, weight: .semibold))
                                .foregroundStyle(tint)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(resolvedTitle ?? card.entityID ?? "Action")
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let resolvedSubtitle, !resolvedSubtitle.isEmpty {
                            Text(resolvedSubtitle)
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
            }
            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint))
        }
    }

    // MARK: - 2. Dedicated Home Assistant `hui-light-card`

    @ViewBuilder
    private var haLightCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haActiveAmber
        let pct = Double(entity?.brightnessPercent ?? (entity?.isActive == true ? 100 : 0))
        let symbol = card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "lightbulb.fill"

        HACardSurface(tint: entity?.isActive == true ? accent : nil) {
            VStack(spacing: 12) {
                HStack {
                    Text(card.title ?? entity?.friendlyName ?? "Light")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                    if let entity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }

                Button {
                    if let entity {
                        Task { await store.performPrimaryAction(for: entity) }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .trim(from: 0.15, to: 0.85)
                            .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(90))
                        Circle()
                            .trim(from: 0.15, to: 0.15 + 0.70 * (pct / 100.0))
                            .stroke(entity?.isActive == true ? accent : Color.secondary, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(90))
                        VStack(spacing: 3) {
                            Image(systemName: symbol)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(entity?.isActive == true ? accent : Color.secondary)
                            Text(entity?.formattedState ?? "Off")
                                .font(HATypography.captionBold)
                                .foregroundStyle(.primary)
                        }
                    }
                    .frame(width: 112, height: 112)
                    .padding(6)
                }
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 64, fillOpacity: 0.01))

                if let entity, entity.supportsBrightness {
                    CardFeaturesBarView(features: [.lightBrightness], entity: entity, store: store)
                }
            }
        }
    }

    // MARK: - 3. Dedicated Home Assistant `hui-humidifier-card`

    @ViewBuilder
    private var haHumidifierCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let targetHum = entity?.attributes["humidity"]?.intValue ?? 50
        let minHum = entity?.attributes["min_humidity"]?.intValue ?? 30
        let maxHum = max(minHum + 1, entity?.attributes["max_humidity"]?.intValue ?? 80)
        let progress = Double(min(max(targetHum, minHum), maxHum) - minHum) / Double(maxHum - minHum)

        HACardSurface(tint: entity?.isActive == true ? .haInfo : nil) {
            VStack(spacing: 12) {
                HStack {
                    Text(card.title ?? entity?.friendlyName ?? "Humidifier")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                    if let entity {
                        Button {
                            Task { await store.performPrimaryAction(for: entity) }
                        } label: {
                            Image(systemName: "power")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: .haInfo))
                    }
                }

                ZStack {
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * progress)
                        .stroke(entity?.isActive == true ? Color.haInfo : Color.secondary, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    VStack(spacing: 2) {
                        Text("\(targetHum)%")
                            .font(HATypography.entityValue.monospacedDigit())
                        Text(entity?.state.capitalized ?? "Off")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 118, height: 118)

                if let entity {
                    CardFeaturesBarView(features: [.targetHumidity], entity: entity, store: store)
                }
            }
        }
    }

    // MARK: - 4. HACS `custom:mushroom-person-card` (Avatar + Zone Badge)

    @ViewBuilder
    private var mushroomPersonCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let isHome = entity?.state.lowercased() == "home"
        let accent: Color = isHome ? .haSuccess : .secondary
        let avatarPath = entity?.entityPicturePath

        Button {
            if let entityID = card.entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    if let avatarPath, !avatarPath.isEmpty {
                        HAAuthenticatedImageView(source: avatarPath, store: store) {
                            Image(systemName: "person.fill")
                                .foregroundStyle(accent)
                        }
                        .frame(width: 42, height: 42)
                        .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(accent.opacity(0.20))
                            .frame(width: 42, height: 42)
                            .overlay {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(accent)
                            }
                    }

                    Circle()
                        .fill(isHome ? Color.haSuccess : Color.haWarning)
                        .frame(width: 14, height: 14)
                        .overlay {
                            Image(systemName: isHome ? "house.fill" : "location.fill")
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(Color.white)
                        }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title ?? entity?.friendlyName ?? "Person")
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text(entity?.formattedState ?? "Unknown")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(isHome ? Color.haSuccess : Color.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.haTileRowHeight, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
    }

    // MARK: - 5. HACS `custom:mushroom-update-card`

    @ViewBuilder
    private var mushroomUpdateCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let hasUpdate = entity?.isActive == true
        let installed = entity?.attributes["installed_version"]?.stringValue
        let latest = entity?.attributes["latest_version"]?.stringValue
        let versionLine: String = if hasUpdate, let installed, let latest {
            "\(installed) → \(latest)"
        } else {
            installed.map { "Up to date (\($0))" } ?? entity?.formattedState ?? "Up to date"
        }

        if let entity {
            HATVEntityTile(
                entity: entity,
                customTitle: card.title,
                customSubtitle: versionLine,
                customIcon: card.icon ?? (hasUpdate ? "mdi:package-up" : "mdi:package-check"),
                customColor: hasUpdate ? .haInfo : .haSuccess,
                hasFeatures: !card.features.isEmpty,
                onTap: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                onLongPress: {
                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                },
                features: {
                    if !card.features.isEmpty {
                        CardFeaturesBarView(features: card.features, entity: entity, store: store)
                    }
                }
            )
        } else {
            standardOrMushroomTile
        }
    }

    // MARK: - 6. HACS `custom:bar-card`

    @ViewBuilder
    private var barCardView: some View {
        let rowIDs: [String] = {
            if !card.entities.isEmpty {
                return card.entities.map(\.entityID)
            }
            if let single = card.entityID {
                return [single]
            }
            return []
        }()

        VStack(spacing: 8) {
            ForEach(rowIDs, id: \.self) { entityID in
                singleBarRow(entityID: entityID)
            }
        }
    }

    private func singleBarRow(entityID: String) -> some View {
        let entity = store.entity(for: entityID)
        let customName = card.entities.first(where: { $0.entityID == entityID })?.name
        let minVal = card.minValue ?? 0
        let maxVal = max(minVal + 0.001, card.maxValue ?? 100)
        let current = entity?.numericState ?? minVal
        let ratio = min(max((current - minVal) / (maxVal - minVal), 0), 1)
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary

        return Button {
            store.moreInfoPresentation = .init(entityID: entityID)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(customName ?? card.title ?? entity?.friendlyName ?? entityID)
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Spacer()
                    Text(entity?.formattedState ?? "—")
                        .font(HATypography.captionBold.monospacedDigit())
                        .foregroundStyle(accent)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(accent)
                            .frame(width: max(6, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 12)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        TileCardView(
            card: LovelaceCardConfig(json: ["type": .string("light"), "name": .string("Ceiling Light")], idPrefix: "tile"),
            store: AppStore()
        )
        .frame(width: 320)
    }
}
