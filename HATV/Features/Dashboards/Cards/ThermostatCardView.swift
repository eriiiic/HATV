import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-thermostat-card`, `custom:mushroom-climate-card`, and `custom:better-thermostat-ui-card`
/// providing **full direct dashboard & room control** (270° horseshoe dial, `-`/`+` single & dual-setpoint controls,
/// HVAC mode selector, and Preset mode pills like Eco/Comfort/Away) without needing to open the More-Info popup.
struct ThermostatCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    /// Convenience initializer for embedding a rich interactive thermostat card directly inside Room Detail & TV Smart Home views.
    static func forEntity(_ entity: HAEntitySnapshot, store: AppStore) -> ThermostatCardView {
        ThermostatCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("thermostat"),
                    "entity": .string(entity.entityID),
                ],
                idPrefix: "room-thermostat-\(entity.entityID)"
            ),
            store: store
        )
    }

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haClimateHeat

        if card.kind == .mushroomClimate, let entity {
            mushroomClimateCard(entity: entity, accent: accent)
        } else {
            fullThermostatDial(entity: entity, accent: accent)
        }
    }

    // MARK: - 1. Full Home Assistant `hui-thermostat-card` & `better-thermostat-ui-card`

    private func fullThermostatDial(entity: HAEntitySnapshot?, accent: Color) -> some View {
        let minTemp = entity?.minTemperature ?? 7
        let maxTemp = max(minTemp + 1, entity?.maxTemperature ?? 35)
        let dualMidpoint: Double? = {
            guard let low = entity?.targetTemperatureLow, let high = entity?.targetTemperatureHigh else { return nil }
            return (low + high) / 2.0
        }()
        let target = entity?.targetTemperature ?? dualMidpoint ?? entity?.currentTemperature
        let progress = target.map { min(max(($0 - minTemp) / (maxTemp - minTemp), 0), 1) } ?? 0
        let unit = entity?.temperatureUnit ?? "°"
        let hasLiveEntity = entity != nil && entity?.isUnavailable == false
        let svcDomain = entity?.domain == .waterHeater ? "water_heater" : "climate"

        let primaryText: String = {
            guard hasLiveEntity else { return "—" }
            if card.showCurrentAsPrimary, let curr = entity?.currentTemperature {
                return "\(curr.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
            }
            if let low = entity?.targetTemperatureLow, let high = entity?.targetTemperatureHigh, entity?.targetTemperature == nil {
                return "\(low.formatted(.number.precision(.fractionLength(0...1))))–\(high.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
            }
            if let t = target {
                return "\(t.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
            }
            return entity?.formattedState ?? "—"
        }()
        let secondaryVal = card.showCurrentAsPrimary ? entity?.targetTemperature : entity?.currentTemperature
        let hvacModes = entity?.hvacModes ?? []
        let presets = entity?.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentPreset = entity?.attributes["preset_mode"]?.stringValue
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Thermostat"

        return HACardSurface(tint: entity?.isActive == true ? accent : nil) {
            VStack(spacing: 14) {
                // Header
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(resolvedTitle)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)

                        if let area = entity.flatMap({ store.areaName(for: $0.entityID) }) {
                            Text(area)
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if let humidity = entity?.humidity {
                        HStack(spacing: 4) {
                            Image(systemName: "humidity.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(humidity)%")
                                .font(HATypography.captionBold)
                        }
                        .foregroundStyle(Color.haInfo)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.haInfo.opacity(0.14), in: Capsule())
                    }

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

                // Center Dial + Single or Dual Setpoint Controls
                HStack(spacing: 18) {
                    if let entity, hasLiveEntity, let currentTarget = entity.targetTemperature {
                        Button {
                            let next = max(minTemp, currentTarget - entity.temperatureStep)
                            Task {
                                await store.callService(
                                    domain: svcDomain,
                                    service: "set_temperature",
                                    entityIDs: [entity.entityID],
                                    data: ["temperature": .number(next)]
                                )
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 16, weight: .bold))
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(HAPillButtonStyle(cornerRadius: 999))
                        .accessibilityLabel("Decrease target temperature")
                    }

                    ZStack {
                        Circle()
                            .trim(from: 0.15, to: 0.85)
                            .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                            .rotationEffect(.degrees(90))

                        Circle()
                            .trim(from: 0.15, to: 0.15 + 0.70 * progress)
                            .stroke(
                                entity?.isActive == true ? accent : Color.secondary,
                                style: StrokeStyle(lineWidth: 13, lineCap: .round)
                            )
                            .rotationEffect(.degrees(90))

                        VStack(spacing: 2) {
                            Text(hasLiveEntity ? statusBadgeText(entity: entity, currentPreset: currentPreset) : "Unavailable")
                                .font(HATypography.captionBold)
                                .foregroundStyle(entity?.isActive == true ? accent : Color.secondary)
                                .lineLimit(1)

                            Text(primaryText)
                                .font(HATypography.bigState.monospacedDigit())
                                .foregroundStyle(Color.primary)
                                .minimumScaleFactor(0.75)
                                .lineLimit(1)

                            if hasLiveEntity, let secondaryVal {
                                Text(
                                    card.showCurrentAsPrimary
                                        ? "Target \(secondaryVal.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
                                        : "Now \(secondaryVal.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
                                )
                                .font(HATypography.caption.monospacedDigit())
                                .foregroundStyle(Color.secondary)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .frame(width: 172, height: 172)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(resolvedTitle): \(primaryText)")

                    if let entity, hasLiveEntity, let currentTarget = entity.targetTemperature {
                        Button {
                            let next = min(maxTemp, currentTarget + entity.temperatureStep)
                            Task {
                                await store.callService(
                                    domain: svcDomain,
                                    service: "set_temperature",
                                    entityIDs: [entity.entityID],
                                    data: ["temperature": .number(next)]
                                )
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: accent, cornerRadius: 999))
                        .accessibilityLabel("Increase target temperature")
                    }
                }

                // Independent Low & High controls when in dual-setpoint `heat_cool` mode
                if let entity,
                   hasLiveEntity,
                   entity.targetTemperature == nil,
                   let low = entity.targetTemperatureLow,
                   let high = entity.targetTemperatureHigh {
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Text("Low")
                                .font(HATypography.overline)
                                .foregroundStyle(Color.haClimateHeat)
                            Button("-") {
                                let nextLow = max(minTemp, low - entity.temperatureStep)
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_temperature",
                                        entityIDs: [entity.entityID],
                                        data: ["target_temp_low": .number(nextLow), "target_temp_high": .number(high)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Decrease heat setpoint")

                            Button("+") {
                                let nextLow = min(high - entity.temperatureStep, low + entity.temperatureStep)
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_temperature",
                                        entityIDs: [entity.entityID],
                                        data: ["target_temp_low": .number(nextLow), "target_temp_high": .number(high)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haClimateHeat))
                            .accessibilityLabel("Increase heat setpoint")
                        }

                        Spacer(minLength: 4)

                        HStack(spacing: 6) {
                            Text("High")
                                .font(HATypography.overline)
                                .foregroundStyle(Color.haClimateCool)
                            Button("-") {
                                let nextHigh = max(low + entity.temperatureStep, high - entity.temperatureStep)
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_temperature",
                                        entityIDs: [entity.entityID],
                                        data: ["target_temp_low": .number(low), "target_temp_high": .number(nextHigh)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Decrease cool setpoint")

                            Button("+") {
                                let nextHigh = min(maxTemp, high + entity.temperatureStep)
                                Task {
                                    await store.callService(
                                        domain: "climate",
                                        service: "set_temperature",
                                        entityIDs: [entity.entityID],
                                        data: ["target_temp_low": .number(low), "target_temp_high": .number(nextHigh)]
                                    )
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haClimateCool))
                            .accessibilityLabel("Increase cool setpoint")
                        }
                    }
                }

                // Direct HVAC Mode Selector right on the card
                if let entity, entity.domain == .climate, !hvacModes.isEmpty,
                   !card.features.contains(where: { if case .climateHvacModes = $0 { return true }; return false }) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(hvacModes, id: \.self) { mode in
                                let isCurrent = entity.state.lowercased() == mode.lowercased()
                                Button {
                                    Task {
                                        await store.callService(
                                            domain: "climate",
                                            service: "set_hvac_mode",
                                            entityIDs: [entity.entityID],
                                            data: ["hvac_mode": .string(mode)]
                                        )
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: hvacModeSymbol(mode))
                                            .font(.system(size: 12, weight: .semibold))
                                        Text(hvacModeLabel(mode))
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: isCurrent, tint: hvacModeColor(mode, fallback: accent)))
                            }
                        }
                    }
                }

                // Direct Preset Modes (`Comfort`, `Eco`, `Away`, `Frost`, etc.) right on the card
                if let entity, entity.domain == .climate, !presets.isEmpty,
                   !card.features.contains(where: { if case .climatePresetModes = $0 { return true }; return false }) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(presets.prefix(6), id: \.self) { preset in
                                Button(preset.replacingOccurrences(of: "_", with: " ").capitalized) {
                                    Task {
                                        await store.callService(
                                            domain: "climate",
                                            service: "set_preset_mode",
                                            entityIDs: [entity.entityID],
                                            data: ["preset_mode": .string(preset)]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: currentPreset == preset, tint: .haPrimary))
                            }
                        }
                    }
                }

                if let entity, !card.features.isEmpty {
                    CardFeaturesBarView(features: card.features, entity: entity, store: store)
                }
            }
        }
        .focusSection()
    }

    // MARK: - 2. HACS `custom:mushroom-climate-card` with Direct Inline Controls

    private func mushroomClimateCard(entity: HAEntitySnapshot, accent: Color) -> some View {
        let presets = entity.attributes["preset_modes"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentPreset = entity.attributes["preset_mode"]?.stringValue
        let subtitleParts: [String] = [
            entity.currentTemperature.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))\(entity.temperatureUnit)" },
            (entity.hvacAction ?? entity.state).replacingOccurrences(of: "_", with: " ").capitalized,
            currentPreset.map { $0.replacingOccurrences(of: "_", with: " ").capitalized },
        ].compactMap { $0 }
        let resolvedTitle = store.displayTemplateText(card.title) ?? entity.friendlyName

        return HACardSurface(tint: entity.isActive ? accent : nil, padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Task {
                        if let tap = card.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                        } else {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(entity.isActive ? accent.opacity(0.22) : Color.white.opacity(0.08))
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(
                                    systemName: card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                                        ?? HAIconResolver.symbolName(for: entity)
                                )
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(entity.isActive ? accent : Color.secondary)
                            }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(resolvedTitle)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(subtitleParts.joined(separator: " · "))
                                .font(HATypography.tileSecondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)
                    }
                    .padding(4)
                }
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 10, fillOpacity: 0.01))
                .contextMenu {
                    Button {
                        Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entity.entityID) }
                    } label: {
                        Label("More Info & Controls", systemImage: "slider.horizontal.3")
                    }
                }

                CardFeaturesBarView(features: card.features, entity: entity, store: store)

                if !presets.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(presets.prefix(5), id: \.self) { preset in
                                Button(preset.replacingOccurrences(of: "_", with: " ").capitalized) {
                                    Task {
                                        await store.callService(
                                            domain: "climate",
                                            service: "set_preset_mode",
                                            entityIDs: [entity.entityID],
                                            data: ["preset_mode": .string(preset)]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: currentPreset == preset, tint: .haPrimary))
                            }
                        }
                    }
                }
            }
        }
        .focusSection()
    }

    // MARK: - Helpers

    private func statusBadgeText(entity: HAEntitySnapshot?, currentPreset: String?) -> String {
        let action = (entity?.hvacAction ?? entity?.state ?? "Idle")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
        if let currentPreset, !currentPreset.isEmpty, currentPreset.lowercased() != "none" {
            return "\(action) · \(currentPreset.capitalized)"
        }
        return action
    }

    private func hvacModeSymbol(_ mode: String) -> String {
        switch mode.lowercased() {
        case "off": return "power"
        case "heat": return "flame.fill"
        case "cool": return "snowflake"
        case "heat_cool", "auto": return "arrow.triangle.2.circlepath"
        case "dry": return "drop.fill"
        case "fan_only": return "fan.fill"
        default: return "thermometer.medium"
        }
    }

    private func hvacModeLabel(_ mode: String) -> String {
        switch mode.lowercased() {
        case "heat_cool": return "Auto"
        case "fan_only": return "Fan"
        default: return mode.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func hvacModeColor(_ mode: String, fallback: Color) -> Color {
        switch mode.lowercased() {
        case "off": return .secondary
        case "heat": return .haClimateHeat
        case "cool": return .haClimateCool
        case "auto", "heat_cool": return .haSuccess
        default: return fallback
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        ThermostatCardView(
            card: LovelaceCardConfig(json: ["type": .string("thermostat"), "name": .string("Chauffage Salon")], idPrefix: "t"),
            store: AppStore()
        )
        .frame(width: 380)
    }
}
