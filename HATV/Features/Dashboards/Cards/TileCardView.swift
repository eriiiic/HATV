import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `tile`, `button`, `light` (`hui-light-card`), `humidifier` (`hui-humidifier-card`),
/// all interactive `custom:mushroom-*` tile cards (`entity`, `light`, `fan`, `cover`, `lock`, `alarm`,
/// `person`, `humidifier`, `number`, `select`, `vacuum`, `update`), `custom:button-card`, `custom:bubble-card`
/// (including `separator` and `horizontal-buttons-stack`), and `custom:bar-card`.
struct TileCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct BubbleHorizontalButton: Identifiable {
        let id: String
        let name: String
        let icon: String?
        let link: String
        let entityID: String?
    }

    private var bubbleHorizontalButtons: [BubbleHorizontalButton] {
        var list: [BubbleHorizontalButton] = []
        for idx in 1...12 {
            let link = card.raw["\(idx)_link"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !link.isEmpty else { continue }
            let name = card.raw["\(idx)_name"]?.stringValue ?? link.trimmingCharacters(in: CharacterSet(charactersIn: "#/")).capitalized
            let icon = card.raw["\(idx)_icon"]?.stringValue
            let entity = card.raw["\(idx)_entity"]?.stringValue
            list.append(BubbleHorizontalButton(id: "hb-\(idx)-\(link)", name: name, icon: icon, link: link, entityID: entity))
        }
        return list
    }

    var body: some View {
        let bubbleType = card.raw["card_type"]?.stringValue?.lowercased()
        if card.kind == .bubbleCard, bubbleType == "separator" {
            HeadingCardView(card: card, store: store)
        } else if card.kind == .bubbleCard, bubbleType == "horizontal-buttons-stack" {
            bubbleHorizontalButtonsStack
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

    @ViewBuilder
    private var bubbleHorizontalButtonsStack: some View {
        let buttons = bubbleHorizontalButtons
        if !buttons.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(buttons) { btn in
                        let entity = btn.entityID.flatMap(store.entity(for:))
                        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haPrimary
                        let symbol = btn.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                            ?? entity.map(HAIconResolver.symbolName(for:))
                            ?? "square.grid.2x2.fill"
                        Button {
                            store.navigateToLovelacePath(btn.link)
                        } label: {
                            Label(btn.name, systemImage: symbol)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: entity?.isActive == true, tint: accent))
                    }
                }
                .padding(.vertical, 4)
            }
            .focusSection()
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
        let resolvedTitle = stripButtonCardJSTemplate(store.displayTemplateText(card.title))
        let resolvedSubtitle = stripButtonCardJSTemplate(store.displayTemplateText(card.subtitle))

        if let entityID = card.entityID, let entity = store.entity(for: entityID) {
            let customColor = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            let isVertical = card.vertical || card.kind == .button
            let hasBottomRow = !card.features.isEmpty || !card.headingBadges.isEmpty

            if entity.domain == .timer && entity.state.lowercased() == "active" {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HATVEntityTile(
                        entity: entity,
                        customTitle: resolvedTitle,
                        customSubtitle: resolvedSubtitle ?? entity.timerFormattedRemaining(at: context.date),
                        customIcon: card.icon,
                        customColor: customColor,
                        vertical: isVertical,
                        hasFeatures: hasBottomRow,
                        onTap: {
                            Task {
                                if let tap = card.tapAction {
                                    await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                                } else {
                                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                                }
                            }
                        },
                        onLongPress: {
                            Task {
                                await store.executeHoldAction(card.holdAction, fallbackEntityID: entity.entityID)
                            }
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
                }
            } else {
                HATVEntityTile(
                    entity: entity,
                    customTitle: resolvedTitle,
                    customSubtitle: resolvedSubtitle ?? (entity.domain == .timer ? entity.timerFormattedRemaining() : nil),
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
                        Task {
                            await store.executeHoldAction(card.holdAction, fallbackEntityID: entity.entityID)
                        }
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
            }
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
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Light"

        HACardSurface(tint: entity?.isActive == true ? accent : nil) {
            VStack(spacing: 12) {
                HStack {
                    Text(resolvedTitle)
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
                        .accessibilityLabel("More controls for \(resolvedTitle)")
                    }
                }

                Button {
                    if let entity {
                        Task {
                            if let tap = card.tapAction {
                                await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                            } else {
                                await store.performPrimaryAction(for: entity)
                            }
                        }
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
                .accessibilityLabel("Toggle \(resolvedTitle), \(entity?.formattedState ?? "Off")")

                if let entity, entity.supportsBrightness {
                    CardFeaturesBarView(features: [.lightBrightness], entity: entity, store: store)
                }
            }
        }
        .focusSection()
    }

    // MARK: - 3. Dedicated Home Assistant `hui-humidifier-card`

    @ViewBuilder
    private var haHumidifierCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let targetHum = entity?.attributes["humidity"]?.intValue ?? 50
        let minHum = entity?.attributes["min_humidity"]?.intValue ?? 30
        let maxHum = max(minHum + 1, entity?.attributes["max_humidity"]?.intValue ?? 80)
        let progress = Double(min(max(targetHum, minHum), maxHum) - minHum) / Double(maxHum - minHum)
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Humidifier"

        HACardSurface(tint: entity?.isActive == true ? .haInfo : nil) {
            VStack(spacing: 12) {
                HStack {
                    Text(resolvedTitle)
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
                        .accessibilityLabel("Toggle \(resolvedTitle)")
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
        .focusSection()
    }

    // MARK: - 4. HACS `custom:mushroom-person-card` (Avatar + Zone Badge)

    @ViewBuilder
    private var mushroomPersonCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let isHome = entity?.state.lowercased() == "home"
        let accent: Color = isHome ? .haSuccess : .secondary
        let avatarPath = entity?.entityPicturePath
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Person"

        Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: card.entityID)
                } else if let entityID = card.entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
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
                    Text(resolvedTitle)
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
        .contextMenu {
            if let entityID = card.entityID {
                Button {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                } label: {
                    Label("More Info", systemImage: "person.fill")
                }
                FavoriteToggleMenuButton(entityID: entityID, store: store)
            }
        }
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
                customTitle: store.displayTemplateText(card.title),
                customSubtitle: versionLine,
                customIcon: card.icon ?? (hasUpdate ? "mdi:package-up" : "mdi:package-check"),
                customColor: hasUpdate ? .haInfo : .haSuccess,
                hasFeatures: !card.features.isEmpty,
                onTap: {
                    Task {
                        if let tap = card.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                        } else {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        }
                    }
                },
                onLongPress: {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entity.entityID) }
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
        .focusSection()
    }

    private func singleBarRow(entityID: String) -> some View {
        let entity = store.entity(for: entityID)
        let rowConfig = card.entities.first(where: { $0.entityID == entityID })
        let customName = store.displayTemplateText(rowConfig?.name ?? card.title)
        let minVal = card.minValue ?? 0
        let maxVal = max(minVal + 0.001, card.maxValue ?? 100)
        let current = entity?.numericState ?? minVal
        let ratio = min(max((current - minVal) / (maxVal - minVal), 0), 1)
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary

        return Button {
            Task {
                if let tap = rowConfig?.tapAction ?? card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                } else {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(customName ?? entity?.friendlyName ?? entityID)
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
        .contextMenu {
            Button {
                Task { await store.executeHoldAction(rowConfig?.holdAction ?? card.holdAction, fallbackEntityID: entityID) }
            } label: {
                Label("More Info", systemImage: "info.circle")
            }
            FavoriteToggleMenuButton(entityID: entityID, store: store)
        }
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
