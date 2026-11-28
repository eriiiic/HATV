import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `weather-forecast` cards with live conditions and multi-day forecast strip.
struct WeatherForecastCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let forecast = card.entityID.flatMap { store.weatherForecastCache[$0] } ?? []

        HATVGlassPanel(tint: .haAccent) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 20) {
                    Image(systemName: HAIconResolver.weatherSymbolName(for: entity?.state))
                        .font(.system(size: 52, weight: .semibold))
                        .foregroundStyle(.haAccent)
                        .symbolRenderingMode(.multicolor)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title ?? entity?.friendlyName ?? "Weather")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(entity?.formattedState ?? "—")
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 6) {
                        Text(entity?.secondaryStatus ?? "")
                            .font(.headline.weight(.semibold))
                        if let humidity = entity?.humidity {
                            Text("Humidity \(humidity)%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let wind = entity?.windSpeed {
                            Text("Wind \(wind.formatted(.number.precision(.fractionLength(0...1)))) \(entity?.windSpeedUnit ?? "")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if card.showForecast, !forecast.isEmpty {
                    HStack(spacing: 14) {
                        ForEach(forecast.prefix(5)) { day in
                            VStack(spacing: 8) {
                                Text(day.datetime, format: .dateTime.weekday(.abbreviated))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)

                                Image(systemName: HAIconResolver.weatherSymbolName(for: day.condition))
                                    .font(.title3)
                                    .symbolRenderingMode(.multicolor)

                                if let high = day.temperature {
                                    Text("\(Int(high.rounded()))°")
                                        .font(.callout.weight(.bold))
                                }

                                if let low = day.lowTemperature {
                                    Text("\(Int(low.rounded()))°")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
            }
        }
        .task(id: card.entityID) {
            if let entityID = card.entityID {
                await store.loadWeatherForecastIfNeeded(for: entityID)
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        WeatherForecastCardView(
            card: LovelaceCardConfig(json: ["type": .string("weather-forecast"), "name": .string("Home Weather")], idPrefix: "w"),
            store: AppStore()
        )
    }
}
