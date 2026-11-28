import HATVDesignSystem
import HATVLovelace
import SwiftUI

/// Renders a single Home Assistant Lovelace view (either modern `sections` layout or classic card list)
/// into a clean, focus-friendly Apple TV layout.
struct LovelaceViewCanvas: View {
    let viewConfig: LovelaceViewConfig
    @Bindable var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
            if !viewConfig.sections.isEmpty {
                ForEach(viewConfig.sections) { section in
                    let visibleCards = section.cards.filter { $0.isVisible(using: store.entity(for:)) }
                    if !visibleCards.isEmpty {
                        VStack(alignment: .leading, spacing: 20) {
                            if let title = section.title, !title.isEmpty {
                                HATVSectionHeader(title: title)
                            }
                            cardGrid(for: visibleCards)
                        }
                        .focusSection()
                    }
                }
            } else {
                let visibleCards = viewConfig.cards.filter { $0.isVisible(using: store.entity(for:)) }
                cardGrid(for: visibleCards)
                    .focusSection()
            }
        }
    }

    @ViewBuilder
    private func cardGrid(for cards: [LovelaceCardConfig]) -> some View {
        let rows = chunkCardsIntoRows(cards, maxUnitsPerRow: 4)
        VStack(alignment: .leading, spacing: HATVMetrics.gridSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: HATVMetrics.gridSpacing) {
                    ForEach(row) { card in
                        LovelaceCardRouterView(card: card, store: store)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
        }
    }

    private func chunkCardsIntoRows(_ cards: [LovelaceCardConfig], maxUnitsPerRow: Int) -> [[LovelaceCardConfig]] {
        var rows: [[LovelaceCardConfig]] = []
        var currentRow: [LovelaceCardConfig] = []
        var currentUnits = 0

        for card in cards {
            let span = min(card.kind.preferredTVColumnSpan, maxUnitsPerRow)
            if currentUnits + span > maxUnitsPerRow, !currentRow.isEmpty {
                rows.append(currentRow)
                currentRow = []
                currentUnits = 0
            }
            currentRow.append(card)
            currentUnits += span
            if currentUnits >= maxUnitsPerRow {
                rows.append(currentRow)
                currentRow = []
                currentUnits = 0
            }
        }

        if !currentRow.isEmpty {
            rows.append(currentRow)
        }
        return rows
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LovelaceViewCanvas(
            viewConfig: LovelaceViewConfig(id: "preview", title: "Home"),
            store: AppStore()
        )
    }
}
