import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Routes every Home Assistant native Lovelace & HACS Mushroom/community `LovelaceCardConfig`
/// to its faithful native SwiftUI view, including per-card `theme:` overrides (`applyThemesOnElement`).
struct LovelaceCardRouterView: View {
    @Environment(\.haTheme) private var parentTheme
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let cardOverrideTheme = card.raw["theme"]?.stringValue.flatMap { store.themesCatalog.theme(named: $0) }
        let effectiveTheme = cardOverrideTheme.map {
            HAThemeConfiguration(
                backgroundPreset: parentTheme.backgroundPreset,
                colorPreset: parentTheme.colorPreset,
                serverTheme: $0,
                textScale: parentTheme.textScale,
                cardGlassOpacityOverride: parentTheme.cardGlassOpacityOverride,
                wallpaperDimming: parentTheme.wallpaperDimming,
                lightCards: parentTheme.lightCards,
                brightWallpaper: parentTheme.brightWallpaper
            )
        } ?? parentTheme

        routedCard
            .environment(\.haTheme, effectiveTheme)
    }

    @ViewBuilder
    private var routedCard: some View {
        switch card.kind {
        case .heading, .mushroomTitle:
            HeadingCardView(card: card, store: store)

        case .buttonCard:
            ButtonCardView(card: card, store: store)

        case .bubbleCard:
            BubbleCardView(card: card, store: store)

        case .washDataHero:
            WashDataHeroCardView(card: card, store: store)

        case .hueLikeLight:
            HueLikeLightCardView(card: card, store: store)

        case .lightningCard:
            LightningCardView(card: card, store: store)

        case .powerFlowPlus:
            PowerFlowCardView(card: card, store: store)

        case .miniMediaPlayer:
            MiniMediaPlayerCardView(card: card, store: store)

        case .vacuumCard:
            VacuumCardView(card: card, store: store)

        case .timerBar:
            TimerBarCardView(card: card, store: store)

        case .autoEntities:
            AutoEntitiesCardView(card: card, store: store)

        case .batteryState:
            BatteryStateCardView(card: card, store: store)

        case .trashCard:
            TrashCardView(card: card, store: store)

        case .sunMoonCard:
            SunMoonCardView(card: card, store: store)

        case .tile, .button, .light, .humidifier,
             .mushroomEntity, .mushroomLight, .mushroomFan, .mushroomCover,
             .mushroomLock, .mushroomAlarmPanel, .mushroomPerson, .mushroomHumidifier,
             .mushroomNumber, .mushroomSelect, .mushroomVacuum, .mushroomUpdate,
             .barCard:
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

        case .weatherForecast, .hourlyWeather, .weatherChart, .clockWeather, .windrose:
            WeatherForecastCardView(card: card, store: store)

        case .weatherRadar:
            WeatherRadarCardView(card: card, store: store)

        case .advancedCamera:
            AdvancedCameraCardView(card: card, store: store)

        case .picture, .pictureEntity, .pictureGlance:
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

        case .grid, .horizontalStack, .verticalStack, .conditional, .stackInCard, .layoutWrapper:
            StackCardView(card: card, store: store)

        case .markdown, .webpage:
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
