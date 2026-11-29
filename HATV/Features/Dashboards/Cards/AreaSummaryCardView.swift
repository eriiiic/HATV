import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `area` cards and HACS `custom:room-summary-card` tiles with live room
/// temperature/humidity, inline thermostat `-` / setpoint / `+` controls right on the room card,
/// optional `show_camera` backdrop, active light badges, quick entity toggles, and subview navigation.
struct AreaSummaryCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let area = store.resolveArea(matching: card.areaID)
        let areaEntities = area.map(store.entities(in:)) ?? []
        let primaryEntity = card.entityID.flatMap(store.entity(for:))

        let configuredLightIDs = stringEntityIDs(from: card.raw["lights"])
        let lights: [HAEntitySnapshot] = if !configuredLightIDs.isEmpty {
            configuredLightIDs.compactMap(store.entity(for:))
        } else {
            areaEntities.filter { $0.domain == .light }
        }
        let lightsOn = lights.filter(\.isActive).count

        let configuredSensorIDs = stringEntityIDs(from: card.raw["sensors"])
        let configuredSensors = configuredSensorIDs.compactMap(store.entity(for:))

        // Discover primary thermostat/climate entity for this room so users can see & adjust heating directly on the dashboard!
        let roomClimate: HAEntitySnapshot? = {
            if let primaryEntity, primaryEntity.domain == .climate { return primaryEntity }
            if let explicitRow = card.entities.compactMap({ store.entity(for: $0.entityID) }).first(where: { $0.domain == .climate }) {
                return explicitRow
            }
            if let configuredClimate = configuredSensors.first(where: { $0.domain == .climate }) {
                return configuredClimate
            }
            return areaEntities.first(where: { $0.domain == .climate && !$0.isUnavailable })
        }()

        let roomCamera: HAEntitySnapshot? = card.showCamera
            ? areaEntities.first(where: { $0.domain == .camera && !$0.isUnavailable })
            : nil

        let tempText = temperatureSummary(configuredSensors: configuredSensors, areaEntities: areaEntities, climate: roomClimate)
        let humidityText = humiditySummary(configuredSensors: configuredSensors, areaEntities: areaEntities, climate: roomClimate)
        let climateHeating = roomClimate.map { $0.hvacAction == "heating" || ($0.state == "heat" && $0.isActive) } ?? false
        let climateCooling = roomClimate.map { $0.hvacAction == "cooling" || ($0.state == "cool" && $0.isActive) } ?? false
        let openAlert = areaEntities.contains {
            $0.domain == .binarySensor && $0.isActive && ["door", "window", "garage_door", "motion", "occupancy"].contains($0.deviceClass ?? "")
        }

        let isRoomActive = lightsOn > 0 || climateHeating || climateCooling || (primaryEntity?.isActive == true)
        let accent: Color = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: primaryEntity)
            ?? (lightsOn > 0 ? .haActiveAmber : (climateHeating ? .haClimateHeat : (climateCooling ? .haClimateCool : .haPrimary)))

        let rawTitle = card.raw["area_name"]?.stringValue
            ?? card.title
            ?? area?.name
            ?? primaryEntity?.friendlyName
            ?? card.areaID?.replacingOccurrences(of: "_", with: " ").capitalized
            ?? "Room"
        let displayTitle = store.resolveTemplateText(rawTitle) ?? rawTitle
        let areaPictureSource = card.imagePath ?? area?.picture

        let symbol = HAIconResolver.symbolName(
            forRawIcon: card.icon ?? area?.icon ?? primaryEntity?.icon,
            fallback: "house.fill"
        )

        let quickEntities = card.entities
            .filter { $0.entityID != roomClimate?.entityID }
            .prefix(4)
            .compactMap { row -> (LovelaceEntityRowConfig, HAEntitySnapshot)? in
                guard let snap = store.entity(for: row.entityID) else { return nil }
                return (row, snap)
            }

        HACardSurface(tint: isRoomActive ? accent : nil, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    Task {
                        await handlePrimaryTap(area: area, primaryEntity: primaryEntity)
                    }
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        if let roomCamera {
                            LiveCameraSnapshotView(entityID: roomCamera.entityID, store: store, refreshInterval: 8.0)
                                .opacity(0.42)
                            LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
                        } else if let areaPictureSource, !areaPictureSource.isEmpty {
                            HAAuthenticatedImageView(source: areaPictureSource, store: store)
                                .opacity(0.36)
                            LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 10) {
                                Circle()
                                    .fill(isRoomActive ? accent.opacity(0.22) : Color.white.opacity(0.08))
                                    .frame(width: 42, height: 42)
                                    .overlay {
                                        Image(systemName: symbol)
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundStyle(isRoomActive ? accent : Color.secondary)
                                    }

                                Spacer(minLength: 4)

                                HStack(spacing: 6) {
                                    if lightsOn > 0 {
                                        miniBadge(icon: "lightbulb.fill", text: "\(lightsOn)", tint: .haActiveAmber)
                                    }
                                    if climateHeating {
                                        miniBadge(icon: "flame.fill", text: roomClimate?.targetTemperature.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))°" }, tint: .haClimateHeat)
                                    } else if climateCooling {
                                        miniBadge(icon: "snowflake", text: roomClimate?.targetTemperature.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))°" }, tint: .haClimateCool)
                                    }
                                    if openAlert {
                                        miniBadge(icon: "sensor.tag.radiowaves.forward.fill", text: nil, tint: .haWarning)
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(displayTitle)
                                    .font(HATypography.cardTitle)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(secondaryLine(temp: tempText, humidity: humidityText, climate: roomClimate, areaEntities: areaEntities, lightsOn: lightsOn))
                                    .font(HATypography.tileSecondary)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(
                    HAFocusableSurfaceButtonStyle(
                        accent: accent,
                        cornerRadius: HATVMetrics.cardCornerRadius,
                        fillOpacity: 0.01
                    )
                )

                // Direct Inline Room Thermostat Control Strip (adjust target setpoint or open thermostat dial right from the room card!)
                if let climate = roomClimate {
                    Divider()
                        .overlay(Color.white.opacity(0.07))

                    inlineRoomThermostatBar(climate: climate)
                }

                if !quickEntities.isEmpty {
                    Divider()
                        .overlay(Color.white.opacity(0.07))

                    HStack(spacing: 8) {
                        ForEach(quickEntities, id: \.0.id) { row, entity in
                            let entityAccent = HAEntityColor.accent(for: entity)
                            let rowIcon = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                                ?? HAIconResolver.symbolName(for: entity)
                            Button {
                                Task {
                                    if let tap = row.tapAction {
                                        await store.executeLovelaceAction(tap, fallbackEntityID: entity.entityID)
                                    } else {
                                        await store.performPrimaryAction(for: entity)
                                    }
                                }
                            } label: {
                                Image(systemName: rowIcon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(entity.isActive ? entityAccent : Color.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 28)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: entity.isActive, tint: entityAccent, cornerRadius: 8))
                            .contextMenu {
                                Button {
                                    store.moreInfoPresentation = .init(entityID: entity.entityID)
                                } label: {
                                    Label(entity.friendlyName, systemImage: "slider.horizontal.3")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
        .focusSection()
    }

    private func inlineRoomThermostatBar(climate: HAEntitySnapshot) -> some View {
        let climateTint = HAEntityColor.accent(for: climate)
        let target = climate.targetTemperature
        let unit = climate.temperatureUnit
        let preset = climate.attributes["preset_mode"]?.stringValue

        return HStack(spacing: 6) {
            if let target {
                Button {
                    let next = max(climate.minTemperature, target - climate.temperatureStep)
                    Task {
                        await store.callService(
                            domain: "climate",
                            service: "set_temperature",
                            entityIDs: [climate.entityID],
                            data: ["temperature": .number(next)]
                        )
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(HAPillButtonStyle(cornerRadius: 8))
            }

            Button {
                store.moreInfoPresentation = .init(entityID: climate.entityID)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: climate.isActive ? "flame.fill" : "thermometer.medium")
                        .font(.system(size: 12, weight: .semibold))
                    if let target {
                        Text("\(target.formatted(.number.precision(.fractionLength(0...1))))\(unit)")
                            .monospacedDigit()
                    } else {
                        Text(climate.formattedState)
                    }
                    if let preset, !preset.isEmpty, preset.lowercased() != "none" {
                        Text("· \(preset.capitalized)")
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(HAPillButtonStyle(isSelected: climate.isActive, tint: climateTint, cornerRadius: 8))

            if let target {
                Button {
                    let next = min(climate.maxTemperature, target + climate.temperatureStep)
                    Task {
                        await store.callService(
                            domain: "climate",
                            service: "set_temperature",
                            entityIDs: [climate.entityID],
                            data: ["temperature": .number(next)]
                        )
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(HAPillButtonStyle(isSelected: climate.isActive, tint: climateTint, cornerRadius: 8))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func handlePrimaryTap(area: HAArea?, primaryEntity: HAEntitySnapshot?) async {
        if let tapAction = card.tapAction {
            await store.executeLovelaceAction(tapAction, fallbackEntityID: primaryEntity?.entityID)
        } else if let area {
            store.selectedAreaID = area.areaID
            store.selectedTab = .areas
        } else if let primaryEntity {
            await store.performPrimaryAction(for: primaryEntity)
        } else if let rawArea = card.areaID {
            store.navigateToLovelacePath(rawArea)
        }
    }

    private func miniBadge(icon: String, text: String?, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
            if let text {
                Text(text)
                    .font(HATypography.overline)
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(tint.opacity(0.18), in: Capsule())
    }

    private func stringEntityIDs(from value: HAJSONValue?) -> [String] {
        guard let arr = value?.arrayValue else { return [] }
        return arr.compactMap { item in
            if let s = item.stringValue { return s }
            return item.objectValue?["entity"]?.stringValue
        }
    }

    private func temperatureSummary(
        configuredSensors: [HAEntitySnapshot],
        areaEntities: [HAEntitySnapshot],
        climate: HAEntitySnapshot?
    ) -> String? {
        if let explicit = configuredSensors.first(where: { $0.deviceClass == "temperature" || ($0.unitOfMeasurement?.contains("°") == true) }),
           !explicit.isUnavailable {
            return explicit.formattedState
        }
        if let climate, let temp = climate.currentTemperature {
            return "\(temp.formatted(.number.precision(.fractionLength(0...1)))) \(climate.temperatureUnit)"
        }
        if let sensor = areaEntities.first(where: { $0.domain == .sensor && $0.deviceClass == "temperature" && !$0.isUnavailable }) {
            return sensor.formattedState
        }
        return nil
    }

    private func humiditySummary(
        configuredSensors: [HAEntitySnapshot],
        areaEntities: [HAEntitySnapshot],
        climate: HAEntitySnapshot?
    ) -> String? {
        if let explicit = configuredSensors.first(where: { $0.deviceClass == "humidity" || $0.unitOfMeasurement == "%" }),
           !explicit.isUnavailable {
            return explicit.formattedState
        }
        if let sensor = areaEntities.first(where: { $0.domain == .sensor && $0.deviceClass == "humidity" && !$0.isUnavailable }) {
            return sensor.formattedState
        }
        if let hum = climate?.humidity {
            return "\(hum)%"
        }
        return nil
    }

    private func secondaryLine(
        temp: String?,
        humidity: String?,
        climate: HAEntitySnapshot?,
        areaEntities: [HAEntitySnapshot],
        lightsOn: Int
    ) -> String {
        var parts: [String] = []
        if let temp { parts.append(temp) }
        if let humidity { parts.append(humidity) }
        if let target = climate?.targetTemperature, climate?.isActive == true {
            parts.append("→ \(target.formatted(.number.precision(.fractionLength(0...1))))\(climate?.temperatureUnit ?? "°")")
        }
        if parts.isEmpty {
            if lightsOn > 0 {
                parts.append("\(lightsOn) light\(lightsOn == 1 ? "" : "s") on")
            } else if !areaEntities.isEmpty {
                parts.append("\(areaEntities.count) devices")
            } else if let subtitle = card.subtitle.flatMap(store.resolveTemplateText(_:)) ?? card.subtitle {
                parts.append(subtitle)
            } else {
                parts.append("Tap to open")
            }
        }
        return parts.joined(separator: " · ")
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AreaSummaryCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("custom:room-summary-card"),
                    "area": .string("living_room"),
                    "area_name": .string("Salon"),
                ],
                idPrefix: "room"
            ),
            store: AppStore()
        )
        .frame(width: 340)
    }
}
