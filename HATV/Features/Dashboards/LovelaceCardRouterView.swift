import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Routes every Home Assistant standard & HACS `LovelaceCardConfig` to its faithful native SwiftUI view.
struct LovelaceCardRouterView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        switch card.kind {
        case .heading, .mushroomTitle:
            HeadingCardView(card: card, store: store)

        case .tile, .button, .light, .humidifier,
             .mushroomLight, .mushroomEntity, .mushroomCover, .mushroomFan, .buttonCard:
            TileCardView(card: card, store: store)

        case .entity, .statistic, .clock:
            EntityCardView(card: card, store: store)

        case .entities, .entityFilter:
            EntitiesCardView(card: card, store: store)

        case .glance:
            GlanceCardView(card: card, store: store)

        case .thermostat, .mushroomClimate, .betterThermostat:
            ThermostatCardView(card: card, store: store)

        case .mediaControl, .mushroomMediaPlayer:
            MediaControlCardView(card: card, store: store)

        case .weatherForecast, .hourlyWeather, .weatherChart:
            WeatherForecastCardView(card: card, store: store)

        case .picture, .pictureEntity, .pictureGlance, .weatherRadar:
            CameraPreviewCardView(card: card, store: store)

        case .sensor, .historyGraph, .statisticsGraph, .miniGraph:
            SensorChartCardView(card: card, store: store)

        case .energyUsageGraph:
            EnergyUsageCardView(card: card, store: store)

        case .gauge:
            GaugeCardView(card: card, store: store)

        case .area, .roomSummary:
            AreaSummaryCardView(card: card, store: store)

        case .mushroomChips:
            MushroomChipsCardView(card: card, store: store)

        case .mushroomTemplate:
            MushroomTemplateCardView(card: card, store: store)

        case .alarmPanel, .logbook, .todoList, .horizonCard, .meteoAlarm:
            StatusAndListCardView(card: card, store: store)

        case .grid, .horizontalStack, .verticalStack, .conditional:
            StackCardView(card: card, store: store)

        case .markdown:
            MarkdownCardView(card: card, store: store)

        case .custom, .unknown:
            FallbackCardView(card: card, store: store)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LovelaceCardRouterView(
            card: LovelaceCardConfig(json: ["type": .string("heading"), "heading": .string("Living Room")], idPrefix: "p"),
            store: AppStore()
        )
    }
}
