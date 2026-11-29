import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `weather-forecast`, `custom:hourly-weather`, and `custom:weather-chart-card`
/// with live conditions and daily or hourly forecast slots.
struct WeatherForecastCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let resolvedEntityID = card.entityID
            ?? store.entities.values.first(where: { $0.domain == .weather })?.entityID
        let entity = resolvedEntityID.flatMap(store.entity(for:))
        let isHourly = card.forecastType == "hourly" || card.kind == .hourlyWeather
        let forecastType = isHourly ? "hourly" : "daily"
        let cacheKey = resolvedEntityID.map { "\($0)#\(forecastType)" }
        let forecast = cacheKey.flatMap { store.weatherForecastCache[$0] }
            ?? resolvedEntityID.flatMap { store.weatherForecastCache[$0] }
            ?? []

        Button {
            if let resolvedEntityID {
                Task {
                    if let tap = card.tapAction {
                        await store.executeLovelaceAction(tap, fallbackEntityID: resolvedEntityID)
                    } else {
                        store.moreInfoPresentation = .init(entityID: resolvedEntityID)
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: HAIconResolver.weatherSymbolName(for: entity?.state))
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(.haAccent)
                        .symbolRenderingMode(.multicolor)
                        .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title ?? entity?.friendlyName ?? "Weather")
                            .font(HATypography.tileSecondary)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entity?.formattedState ?? "—")
                                .font(HATypography.entityValue)
                                .foregroundStyle(.primary)

                            if let condition = entity?.secondaryStatus, !condition.isEmpty {
                                Text(condition)
                                    .font(HATypography.callout)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 3) {
                        if let humidity = entity?.humidity {
                            Label("\(humidity)%", systemImage: "humidity.fill")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let wind = entity?.windSpeed {
                            Label(
                                "\(wind.formatted(.number.precision(.fractionLength(0...1)))) \(entity?.windSpeedUnit ?? "")",
                                systemImage: "wind"
                            )
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                if card.showForecast || card.kind == .hourlyWeather || card.kind == .weatherChart, !forecast.isEmpty {
                    let slotCount = isHourly ? 6 : 5
                    HStack(spacing: 8) {
                        ForEach(forecast.prefix(slotCount)) { slot in
                            VStack(spacing: 6) {
                                Text(
                                    isHourly
                                        ? slot.datetime.formatted(.dateTime.hour().minute())
                                        : slot.datetime.formatted(.dateTime.weekday(.abbreviated))
                                )
                                .font(HATypography.captionBold)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                                Image(systemName: HAIconResolver.weatherSymbolName(for: slot.condition))
                                    .font(.system(size: 18, weight: .semibold))
                                    .symbolRenderingMode(.multicolor)
                                    .frame(height: 22)

                                if let high = slot.temperature {
                                    Text("\(Int(high.rounded()))°")
                                        .font(HATypography.callout)
                                        .foregroundStyle(.primary)
                                }

                                if !isHourly, let low = slot.lowTemperature {
                                    Text("\(Int(low.rounded()))°")
                                        .font(HATypography.caption)
                                        .foregroundStyle(.secondary)
                                } else if let precip = slot.precipitationProbability, precip > 0 {
                                    Text("\(precip)%")
                                        .font(HATypography.overline)
                                        .foregroundStyle(.haInfo)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                            .background(
                                Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
        .task(id: "\(resolvedEntityID ?? "")#\(forecastType)") {
            if let resolvedEntityID {
                await store.loadWeatherForecastIfNeeded(for: resolvedEntityID, type: forecastType)
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        WeatherForecastCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("weather-forecast"), "name": .string("Météo Matemale")],
                idPrefix: "w"
            ),
            store: AppStore()
        )
        .frame(width: 560)
    }
}
