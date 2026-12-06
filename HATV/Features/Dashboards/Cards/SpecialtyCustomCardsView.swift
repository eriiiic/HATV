import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:ha-washdata-hero-card` (WashData washing-machine progress hero card).
struct WashDataHeroCardView: View {
    @Environment(\.haTheme) private var theme
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let stateEntity = card.entityID.flatMap(store.entity(for:))
        let pctEntity = card.raw["pct_entity"]?.stringValue.flatMap(store.entity(for:))
        let phaseEntity = card.raw["phase_entity"]?.stringValue.flatMap(store.entity(for:))
        let powerEntity = card.raw["power_entity"]?.stringValue.flatMap(store.entity(for:))
        let programEntity = card.raw["program_entity"]?.stringValue.flatMap(store.entity(for:))
        let timeEntity = card.raw["time_entity"]?.stringValue.flatMap(store.entity(for:))
        let elapsedEntity = card.raw["elapsed_entity"]?.stringValue.flatMap(store.entity(for:))

        let pct = min(max((pctEntity?.numericState ?? 0) / 100.0, 0), 1)
        let isRunning = stateEntity.map { !["off", "idle", "unavailable", "unknown"].contains($0.state.lowercased()) } ?? false
        let accent: Color = isRunning ? theme.primaryAccent : .secondary
        let title = card.title ?? stateEntity?.friendlyName ?? "Lave-linge"

        Button {
            if let eid = stateEntity?.entityID {
                store.moreInfoPresentation = .init(entityID: eid)
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.12), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: isRunning ? max(pct, 0.04) : 0)
                            .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "washer.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 58, height: 58)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            Text(stateEntity?.formattedState ?? "Off")
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(accent)
                            if let phase = phaseEntity?.formattedState, !phase.isEmpty,
                               !["unknown", "unavailable", "none", "off"].contains(phase.lowercased()) {
                                Text("· \(phase)")
                                    .font(HATypography.tileSecondary)
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                        .lineLimit(1)

                        if let prog = programEntity?.formattedState, !prog.isEmpty,
                           !["unknown", "unavailable", "none"].contains(prog.lowercased()) {
                            Text(prog)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if isRunning, let pctVal = pctEntity?.numericState {
                        Text("\(Int(pctVal.rounded()))%")
                            .font(HATypography.entityValue)
                            .foregroundStyle(accent)
                    }
                }

                if isRunning {
                    ProgressView(value: pct)
                        .tint(accent)
                }

                HStack(spacing: 12) {
                    if let remaining = timeEntity?.formattedState,
                       !["unknown", "unavailable", "0", "0 min"].contains(remaining.lowercased()) {
                        HATVStatusPill(title: remaining, symbolName: "timer", tint: accent)
                    }
                    if let elapsed = elapsedEntity?.formattedState,
                       !["unknown", "unavailable", "0", "0 min"].contains(elapsed.lowercased()) {
                        HATVStatusPill(title: elapsed, symbolName: "clock", tint: .secondary)
                    }
                    if let power = powerEntity?.formattedState,
                       !["unknown", "unavailable"].contains(power.lowercased()) {
                        HATVStatusPill(title: power, symbolName: "bolt.fill", tint: .haActiveAmber)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
    }
}

/// Native tvOS renderer for `custom:hue-like-light-card` (grouped light master control + individual light tiles).
struct HueLikeLightCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let lightEntities: [HAEntitySnapshot] = card.entities.compactMap { row in
            store.entity(for: row.entityID)
        }
        let onCount = lightEntities.filter(\.isActive).count
        let anyOn = onCount > 0
        let title = card.title.flatMap { store.displayTemplateText($0) } ?? "Lights"

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Circle()
                        .fill((anyOn ? Color.haActiveAmber : Color.secondary).opacity(0.18))
                        .frame(width: 38, height: 38)
                        .overlay {
                            Image(systemName: anyOn ? "lightbulb.fill" : "lightbulb")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(anyOn ? Color.haActiveAmber : Color.secondary)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Text(anyOn ? "\(onCount) / \(lightEntities.count) on" : "All off")
                            .font(HATypography.caption)
                            .foregroundStyle(anyOn ? Color.haActiveAmber : Color.secondary)
                    }

                    Spacer()

                    if !lightEntities.isEmpty {
                        Button {
                            let targetIDs = lightEntities.map(\.entityID)
                            Task {
                                await store.callService(
                                    domain: "light",
                                    service: anyOn ? "turn_off" : "turn_on",
                                    entityIDs: targetIDs
                                )
                            }
                        } label: {
                            Label(anyOn ? "All Off" : "All On", systemImage: anyOn ? "power" : "lightbulb.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: anyOn, tint: .haActiveAmber))
                    }
                }

                if !lightEntities.isEmpty {
                    let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: min(max(lightEntities.count, 1), 2))
                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(lightEntities) { light in
                            HATVEntityTile(
                                entity: light,
                                onTap: {
                                    Task { await store.performPrimaryAction(for: light) }
                                },
                                onLongPress: {
                                    store.moreInfoPresentation = .init(entityID: light.entityID)
                                }
                            )
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Native tvOS renderer for `custom:blitzortung-lightning-card` (lightning strike counter, distance & bearing).
struct LightningCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let counterEntity = card.raw["counter_entity"]?.stringValue.flatMap(store.entity(for:))
        let distanceEntity = card.raw["distance_entity"]?.stringValue.flatMap(store.entity(for:))
        let azimuthEntity = card.raw["azimuth_entity"]?.stringValue.flatMap(store.entity(for:))

        let strikeCount = Int(counterEntity?.numericState ?? 0)
        let isActive = strikeCount > 0
        let accent: Color = isActive ? .haActiveAmber : .secondary
        let title = card.title ?? "Lightning"

        Button {
            if let eid = counterEntity?.entityID ?? distanceEntity?.entityID {
                store.moreInfoPresentation = .init(entityID: eid)
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: 42, height: 42)
                        .overlay {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(accent)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Text(isActive ? "\(strikeCount) strikes detected" : "No nearby lightning")
                            .font(HATypography.caption)
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    Text("\(strikeCount)")
                        .font(HATypography.entityValue)
                        .foregroundStyle(accent)
                }

                if isActive {
                    HStack(spacing: 10) {
                        if let dist = distanceEntity?.formattedState {
                            HATVStatusPill(title: dist, symbolName: "location.circle.fill", tint: .haWarning)
                        }
                        if let az = azimuthEntity?.formattedState {
                            HATVStatusPill(title: az, symbolName: "safari.fill", tint: .haInfo)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        VStack(spacing: 16) {
            WashDataHeroCardView(
                card: LovelaceCardConfig(json: ["type": .string("custom:ha-washdata-hero-card"), "title": .string("Lave-linge")], idPrefix: "w"),
                store: AppStore()
            )
            LightningCardView(
                card: LovelaceCardConfig(json: ["type": .string("custom:blitzortung-lightning-card"), "title": .string("Foudre")], idPrefix: "l"),
                store: AppStore()
            )
        }
        .frame(width: 500)
    }
}
