import Charts
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `weather-forecast`, `custom:weather-chart-card`, `custom:hourly-weather`,
/// `custom:clock-weather-card` / `custom:meteofrance-weather-card` (`.clockWeather`), and
/// `custom:windrose-card` / `custom:compass-card` (`.windrose`).
struct WeatherForecastCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var resolvedWeatherEntityID: String? {
        if let explicit = card.entityID, explicit.hasPrefix("weather.") {
            return explicit
        }
        if let weatherAttr = card.raw["weather_entity"]?.stringValue, !weatherAttr.isEmpty {
            return weatherAttr
        }
        if let firstRow = card.entities.first(where: { $0.entityID.hasPrefix("weather.") })?.entityID {
            return firstRow
        }
        if let explicit = card.entityID, !explicit.isEmpty, card.kind != .windrose {
            return explicit
        }
        return store.entities.values.first(where: { $0.domain == .weather })?.entityID
    }

    private var preferredForecastType: String {
        if card.kind == .hourlyWeather { return "hourly" }
        let rawType = card.forecastType.lowercased()
        if rawType == "hourly" || rawType == "twice_daily" || rawType == "daily" {
            return rawType
        }
        return "daily"
    }

    var body: some View {
        if card.kind == .windrose {
            windroseCard
        } else {
            weatherCardBody
        }
    }

    // MARK: - Primary Weather, Clock-Weather, Hourly & Weather-Chart Card

    @ViewBuilder
    private var weatherCardBody: some View {
        let entityID = resolvedWeatherEntityID
        let entity = entityID.flatMap(store.entity(for:))
        let fType = preferredForecastType
        let forecast = entityID.map { store.weatherForecast(for: $0, preferredType: fType) } ?? []
        let isHourly = (fType == "hourly") || isHourlySpaced(forecast)
        let isTwiceDaily = fType == "twice_daily"
        let defaultSlots = card.sectionColumns >= 10 ? (isHourly ? 8 : 7) : (isHourly ? 6 : 5)
        let slotCount = min(max(card.forecastSlots ?? defaultSlots, 3), 12)
        let visibleSlots = Array(forecast.prefix(slotCount))
        let isClockCard = card.rawType.lowercased().contains("clock")

        let hasFeatures = !card.features.isEmpty && entity != nil
        let mainAction: @MainActor () -> Void = {
            _ = Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                } else if let entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        }

        let mainContent = VStack(alignment: .leading, spacing: 14) {
            if isClockCard {
                clockBanner
            }

            if card.showCurrent || (visibleSlots.isEmpty && card.kind != .hourlyWeather) {
                currentConditionsHeader(entity: entity)
            } else if let title = store.displayTemplateText(card.title), !title.isEmpty {
                Text(title)
                    .font(HATypography.cardTitle)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
            }

            meteoFranceExtrasStrip

            if card.kind == .weatherChart, visibleSlots.count >= 2 {
                weatherTemperatureAndPrecipChart(slots: visibleSlots, isHourly: isHourly)
            }

            if (card.showForecast || card.kind == .hourlyWeather || card.kind == .weatherChart || card.kind == .clockWeather),
               !visibleSlots.isEmpty {
                forecastSlotsStrip(
                    slots: visibleSlots,
                    isHourly: isHourly,
                    isTwiceDaily: isTwiceDaily
                )
            } else if visibleSlots.isEmpty, !card.showCurrent {
                Text(entity?.secondaryStatus ?? entity?.formattedState ?? "Loading weather forecast…")
                    .font(HATypography.callout)
                    .foregroundStyle(Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Group {
            if hasFeatures, let entity {
                HACardSurface {
                    VStack(alignment: .leading, spacing: 14) {
                        Button(action: mainAction) {
                            mainContent
                                .padding(4)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent, cornerRadius: 12, fillOpacity: 0.01))

                        CardFeaturesBarView(features: card.features, entity: entity, store: store)
                    }
                }
                .focusSection()
            } else {
                Button(action: mainAction) {
                    mainContent
                        .padding(HATVMetrics.cardPadding)
                }
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
            }
        }
        .contextMenu {
            Button {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
            } label: {
                Label("Weather Details", systemImage: "cloud.sun.fill")
            }
        }
        .onPlayPauseCommand {
            Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
        }
        .task(id: "\(entityID ?? "none")#\(fType)") {
            if let entityID {
                await store.loadWeatherForecastIfNeeded(for: entityID, type: fType)
            }
        }
    }

    private var clockBanner: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(alignment: .firstTextBaseline) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.primary)
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(HATypography.callout)
                    .foregroundStyle(Color.secondary)
                Spacer()
            }
        }
    }

    private func currentConditionsHeader(entity: HAEntitySnapshot?) -> some View {
        let roundTemp = card.raw["round_temperature"]?.boolValue == true
        let tempText: String = {
            if let temp = entity?.weatherTemperature {
                let formatted = roundTemp
                    ? "\(Int(temp.rounded()))"
                    : temp.formatted(.number.precision(.fractionLength(0...1)))
                return "\(formatted)\(entity?.temperatureUnit ?? "°")"
            }
            return entity?.formattedState ?? "—"
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: HAIconResolver.weatherSymbolName(for: entity?.state))
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.haAccent)
                    .symbolRenderingMode(.multicolor)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entity?.secondaryStatus ?? HAEntitySnapshot.humanizedWeatherCondition(entity?.state ?? "Weather"))
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)

                    let resolvedTitle = [card.title, entity?.friendlyName]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .first(where: { !$0.isEmpty }) ?? "Weather"
                    Text(resolvedTitle)
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(tempText)
                        .font(HATypography.entityValue)
                        .foregroundStyle(Color.primary)

                    if let secondaryAttr = configuredSecondaryInfoText(for: entity) {
                        Text(secondaryAttr)
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    } else if let feelsLike = entity?.apparentTemperature {
                        Text("Feels \(Int(feelsLike.rounded()))\(entity?.temperatureUnit ?? "°")")
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                    } else if let humidity = entity?.humidity {
                        Label("\(humidity)%", systemImage: "humidity.fill")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }
            }

            // Atmospheric metrics pill bar (Humidity, Wind + Cardinal Bearing, Pressure, UV, Visibility)
            let metrics = atmosphericMetrics(for: entity)
            if !metrics.isEmpty {
                HAFlowLayout(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                        HStack(spacing: 5) {
                            Image(systemName: metric.icon)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.haAccent)
                            Text(metric.label.isEmpty ? metric.value : "\(metric.label) \(metric.value)")
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.06), in: Capsule())
                    }
                }
            }
        }
    }

    private func configuredSecondaryInfoText(for entity: HAEntitySnapshot?) -> String? {
        guard let entity,
              let attr = card.raw["secondary_info_attribute"]?.stringValue?.lowercased(),
              !attr.isEmpty else {
            return nil
        }
        switch attr {
        case "humidity":
            return entity.humidity.map { "\($0)% humidity" }
        case "wind_speed":
            guard let w = entity.windSpeed else { return nil }
            let dir = entity.windCardinalDirection.map { " (\($0))" } ?? ""
            return "\(w.formatted(.number.precision(.fractionLength(0...1)))) \(entity.windSpeedUnit ?? "")\(dir)"
        case "apparent_temperature":
            return entity.apparentTemperature.map { "Feels \(Int($0.rounded()))\(entity.temperatureUnit)" }
        case "dew_point":
            return entity.dewPoint.map { "Dew \(Int($0.rounded()))\(entity.temperatureUnit)" }
        case "pressure":
            return entity.pressure.map { "\(Int($0.rounded())) \(entity.pressureUnit ?? "hPa")" }
        case "uv_index":
            return entity.uvIndex.map { "UV \($0.formatted(.number.precision(.fractionLength(0...1))))" }
        case "visibility":
            return entity.visibility.map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) \(entity.visibilityUnit ?? "km")" }
        default:
            return entity.attributes[attr]?.stringValue
        }
    }

    @ViewBuilder
    private var meteoFranceExtrasStrip: some View {
        let rainEntity = (card.raw["rainForecastEntity"]?.stringValue ?? card.raw["rain_forecast_entity"]?.stringValue)
            .flatMap(store.entity(for:))
        let alertEntity = (card.raw["alertEntity"]?.stringValue ?? card.raw["alert_entity"]?.stringValue)
            .flatMap(store.entity(for:))
        let uvEntity = (card.raw["uvEntity"]?.stringValue ?? card.raw["uv_entity"]?.stringValue)
            .flatMap(store.entity(for:))

        if rainEntity != nil || alertEntity != nil || uvEntity != nil {
            HStack(spacing: 8) {
                if let rainEntity {
                    Label("Next hour: \(rainEntity.formattedState)", systemImage: "umbrella.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haInfo)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.haInfo.opacity(0.14), in: Capsule())
                }
                if let alertEntity {
                    let stateLower = alertEntity.state.lowercased()
                    let isSafe = stateLower == "vert" || stateLower == "green" || stateLower == "off" || stateLower == "none"
                    let alertColor: Color = isSafe ? .haSuccess : (stateLower == "rouge" ? .haError : .haWarning)
                    Label("Vigilance: \(alertEntity.formattedState)", systemImage: isSafe ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(alertColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(alertColor.opacity(0.15), in: Capsule())
                }
                if let uvEntity {
                    Label("UV \(uvEntity.formattedState)", systemImage: "sun.max.trianglebadge.exclamationmark.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haActiveAmber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.haActiveAmber.opacity(0.14), in: Capsule())
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func weatherTemperatureAndPrecipChart(slots: [HAWeatherForecastEntry], isHourly: Bool) -> some View {
        let highs = slots.compactMap(\.temperature)
        let lows = slots.compactMap(\.lowTemperature)
        let allTemps = highs + lows
        let minTemp = (allTemps.min() ?? 0) - 2
        let maxTemp = (allTemps.max() ?? 20) + 2

        return Chart {
            ForEach(slots) { slot in
                if let high = slot.temperature {
                    AreaMark(
                        x: .value("Time", slot.datetime),
                        yStart: .value("Baseline", minTemp),
                        yEnd: .value("High", high)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.haActiveAmber.opacity(0.26), Color.haActiveAmber.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Time", slot.datetime),
                        y: .value("High", high),
                        series: .value("Series", "High")
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .foregroundStyle(Color.haActiveAmber)

                    PointMark(
                        x: .value("Time", slot.datetime),
                        y: .value("High", high)
                    )
                    .symbolSize(26)
                    .foregroundStyle(Color.haActiveAmber)
                }

                if !isHourly, let low = slot.lowTemperature {
                    LineMark(
                        x: .value("Time", slot.datetime),
                        y: .value("Low", low),
                        series: .value("Series", "Low")
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.0, dash: [5, 4]))
                    .foregroundStyle(Color.haInfo)
                }
            }
        }
        .chartYScale(domain: minTemp...max(minTemp + 4, maxTemp))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.white.opacity(0.08))
                AxisValueLabel {
                    if let temp = value.as(Double.self) {
                        Text("\(Int(temp.rounded()))°")
                            .font(HATypography.overline)
                            .foregroundStyle(Color.secondary)
                    }
                }
            }
        }
        .frame(height: 118)
    }

    @ViewBuilder
    private func forecastSlotsStrip(
        slots: [HAWeatherForecastEntry],
        isHourly: Bool,
        isTwiceDaily: Bool
    ) -> some View {
        let strip = HStack(spacing: 8) {
            ForEach(slots) { slot in
                VStack(spacing: 5) {
                    Text(slotLabel(for: slot, isHourly: isHourly, isTwiceDaily: isTwiceDaily))
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Image(systemName: HAIconResolver.weatherSymbolName(for: slot.condition))
                        .font(.system(size: 19, weight: .semibold))
                        .symbolRenderingMode(.multicolor)
                        .frame(height: 22)

                    if let high = slot.temperature {
                        Text("\(Int(high.rounded()))°")
                            .font(HATypography.callout)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    if !isHourly, let low = slot.lowTemperature {
                        Text("\(Int(low.rounded()))°")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    if let precipMM = slot.precipitation, precipMM >= 0.1 {
                        Text("\(precipMM.formatted(.number.precision(.fractionLength(0...1))))mm")
                            .font(HATypography.overline)
                            .foregroundStyle(Color.haInfo)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else if let precipProb = slot.precipitationProbability, precipProb > 0 {
                        Text("\(precipProb)%")
                            .font(HATypography.overline)
                            .foregroundStyle(Color.haInfo)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(minWidth: slots.count > 6 ? 84 : 0, maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .background(
                    Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            }
        }

        if slots.count > 6 {
            ScrollView(.horizontal, showsIndicators: false) {
                strip
            }
        } else {
            strip
        }
    }

    // MARK: - Windrose / Compass Card (`custom:windrose-card`, `custom:compass-card`)

    @ViewBuilder
    private var windroseCard: some View {
        let dirEntityID = card.raw["wind_direction_entity"]?.objectValue?["entity"]?.stringValue
            ?? card.raw["wind_direction_entity"]?.stringValue
            ?? card.raw["indicator_sensors"]?.arrayValue?.first?.objectValue?["sensor"]?.stringValue
            ?? card.entityID
            ?? resolvedWeatherEntityID
        let speedEntityID = card.raw["windspeed_entities"]?.arrayValue?.first?.objectValue?["entity"]?.stringValue
            ?? card.raw["wind_speed_entity"]?.stringValue
            ?? card.entities.first?.entityID

        let dirSnapshot = dirEntityID.flatMap(store.entity(for:))
        let speedSnapshot = speedEntityID.flatMap(store.entity(for:))
        let weatherSnapshot = resolvedWeatherEntityID.flatMap(store.entity(for:))

        let degrees = dirSnapshot?.numericState
            ?? dirSnapshot?.windBearing
            ?? weatherSnapshot?.windBearing
            ?? 0
        let cardinal = HAEntitySnapshot.cardinalDirection(forDegrees: degrees)
        let speed = speedSnapshot?.numericState ?? dirSnapshot?.windSpeed ?? weatherSnapshot?.windSpeed
        let speedUnit = speedSnapshot?.unitOfMeasurement ?? dirSnapshot?.windSpeedUnit ?? weatherSnapshot?.windSpeedUnit ?? "km/h"
        let gust = weatherSnapshot?.windGustSpeed

        let targetEntity = dirEntityID ?? resolvedWeatherEntityID

        Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: targetEntity)
                } else if let targetEntity {
                    store.moreInfoPresentation = .init(entityID: targetEntity)
                }
            }
        } label: {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 2)
                        .frame(width: 112, height: 112)

                    Circle()
                        .strokeBorder(Color.white.opacity(0.06), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .frame(width: 74, height: 74)

                    ForEach(["N", "E", "S", "W"], id: \.self) { label in
                        Text(label)
                            .font(HATypography.overline)
                            .foregroundStyle(label == "N" ? Color.haError : Color.secondary)
                            .offset(compassLabelOffset(for: label, radius: 44))
                    }

                    Image(systemName: "location.north.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Color.haAccent)
                        .rotationEffect(.degrees(degrees))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.displayTemplateText(card.title) ?? dirSnapshot?.friendlyName ?? "Wind Compass")
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(cardinal)
                            .font(HATypography.entityValue)
                            .foregroundStyle(Color.haAccent)
                        Text("\(Int(degrees.rounded()))°")
                            .font(HATypography.callout.monospacedDigit())
                            .foregroundStyle(Color.secondary)
                    }

                    if let speed {
                        Label(
                            "\(speed.formatted(.number.precision(.fractionLength(0...1)))) \(speedUnit)",
                            systemImage: "wind"
                        )
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.primary)
                    }

                    if let gust {
                        Text("Gusts \(gust.formatted(.number.precision(.fractionLength(0...1)))) \(speedUnit)")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
        .contextMenu {
            Button {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: targetEntity) }
            } label: {
                Label("More Info", systemImage: "info.circle")
            }
        }
        .onPlayPauseCommand {
            Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: targetEntity) }
        }
    }

    // MARK: - Formatting Helpers

    private func isHourlySpaced(_ slots: [HAWeatherForecastEntry]) -> Bool {
        guard slots.count >= 2 else { return false }
        let delta = abs(slots[1].datetime.timeIntervalSince(slots[0].datetime))
        return delta > 0 && delta <= 4 * 3600
    }

    private func slotLabel(for slot: HAWeatherForecastEntry, isHourly: Bool, isTwiceDaily: Bool) -> String {
        if isHourly {
            return slot.datetime.formatted(.dateTime.hour().minute())
        }
        if isTwiceDaily {
            let day = slot.datetime.formatted(.dateTime.weekday(.abbreviated))
            let suffix = (slot.isDaytime == false) ? "Night" : "Day"
            return "\(day) \(suffix)"
        }
        return slot.datetime.formatted(.dateTime.weekday(.abbreviated))
    }

    private func atmosphericMetrics(for entity: HAEntitySnapshot?) -> [(icon: String, label: String, value: String)] {
        guard let entity else { return [] }
        var items: [(String, String, String)] = []
        if let humidity = entity.humidity {
            items.append(("humidity.fill", "", "\(humidity)%"))
        }
        if let wind = entity.windSpeed {
            let dir = entity.windCardinalDirection.map { " \($0)" } ?? ""
            items.append(("wind", "", "\(wind.formatted(.number.precision(.fractionLength(0...1)))) \(entity.windSpeedUnit ?? "")\(dir)"))
        }
        if let pressure = entity.pressure {
            items.append(("gauge.with.dots.needle.50percent", "", "\(Int(pressure.rounded())) \(entity.pressureUnit ?? "hPa")"))
        }
        if let uv = entity.uvIndex {
            items.append(("sun.max.fill", "UV", uv.formatted(.number.precision(.fractionLength(0...1)))))
        }
        if let vis = entity.visibility, items.count < 4 {
            items.append(("eye.fill", "", "\(vis.formatted(.number.precision(.fractionLength(0...1)))) \(entity.visibilityUnit ?? "km")"))
        }
        return items
    }

    private func compassLabelOffset(for label: String, radius: CGFloat) -> CGSize {
        switch label {
        case "N": return CGSize(width: 0, height: -radius)
        case "E": return CGSize(width: radius, height: 0)
        case "S": return CGSize(width: 0, height: radius)
        case "W": return CGSize(width: -radius, height: 0)
        default: return .zero
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        WeatherForecastCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("custom:weather-chart-card"), "title": .string("Météo Matemale")],
                idPrefix: "w"
            ),
            store: AppStore()
        )
        .frame(width: 600)
    }
}
