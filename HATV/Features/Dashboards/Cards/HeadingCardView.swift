import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `heading` section cards.
struct HeadingCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        HATVSectionHeader(
            title: card.title ?? "Section",
            subtitle: card.subtitle,
            symbolName: card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
        )
        .padding(.top, 8)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        HeadingCardView(
            card: LovelaceCardConfig(json: ["type": .string("heading"), "heading": .string("Downstairs")], idPrefix: "h"),
            store: AppStore()
        )
    }
}
