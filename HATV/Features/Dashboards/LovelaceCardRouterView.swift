import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Routes each `LovelaceCardConfig` to its dedicated native tvOS card component.
struct LovelaceCardRouterView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        switch card.kind {
        case .heading:
            HeadingCardView(card: card, store: store)
        case .tile, .button, .light:
            TileCardView(card: card, store: store)
        case .entities:
            EntitiesCardView(card: card, store: store)
        case .glance:
            GlanceCardView(card: card, store: store)
        case .thermostat:
            ThermostatCardView(card: card, store: store)
        case .mediaControl:
            MediaControlCardView(card: card, store: store)
        case .weatherForecast:
            WeatherForecastCardView(card: card, store: store)
        case .pictureEntity, .pictureGlance:
            CameraPreviewCardView(card: card, store: store)
        case .sensor:
            SensorChartCardView(card: card, store: store)
        case .gauge:
            GaugeCardView(card: card, store: store)
        case .area:
            AreaSummaryCardView(card: card, store: store)
        case .grid, .horizontalStack, .verticalStack, .conditional:
            StackCardView(card: card, store: store)
        case .markdown:
            MarkdownCardView(card: card)
        case .alarmPanel, .logbook, .custom, .unknown:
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
