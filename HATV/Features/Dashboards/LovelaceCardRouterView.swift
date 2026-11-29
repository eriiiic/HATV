import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Routes every Home Assistant native Lovelace & HACS Mushroom/community `LovelaceCardConfig`
/// to its faithful native SwiftUI view.
struct LovelaceCardRouterView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        switch card.kind {
        case .heading, .mushroomTitle:
            HeadingCardView(card: card, store: store)

        case .tile, .button, .light, .humidifier,
             .mushroomEntity, .mushroomLight, .mushroomFan, .mushroomCover,
             .mushroomLock, .mushroomAlarmPanel, .mushroomPerson, .mushroomHumidifier,
             .mushroomNumber, .mushroomSelect, .mushroomVacuum, .mushroomUpdate,
             .buttonCard, .bubbleCard, .barCard:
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

        case .sensor, .historyGraph, .statisticsGraph, .miniGraph, .apexCharts:
            SensorChartCardView(card: card, store: store)

        case .energyDistribution, .energyUsageGraph, .energySolarGraph, .energyGasGraph,
             .energyWaterGraph, .energyDevicesGraph, .energySourcesTable, .energyGauge, .energyDateSelection:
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

        case .map, .calendar, .plantStatus, .emptyState:
            MapAndCalendarCardView(card: card, store: store)

        case .grid, .horizontalStack, .verticalStack, .conditional, .stackInCard:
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
