import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders container Lovelace cards (`grid`, `horizontal-stack`, `vertical-stack`, `conditional`).
struct StackCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let visibleChildren = card.childCards.filter { $0.isVisible(using: store.entity(for:)) }

        VStack(alignment: .leading, spacing: 16) {
            if let title = card.title, !title.isEmpty {
                HATVSectionHeader(title: title)
            }

            switch card.kind {
            case .horizontalStack:
                HStack(alignment: .top, spacing: HATVMetrics.gridSpacing) {
                    ForEach(visibleChildren) { child in
                        LovelaceCardRouterView(card: child, store: store)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }

            case .grid:
                let colCount = max(1, min(card.columns ?? 3, 4))
                let columns = Array(repeating: GridItem(.flexible(), spacing: HATVMetrics.gridSpacing), count: colCount)
                LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                    ForEach(visibleChildren) { child in
                        LovelaceCardRouterView(card: child, store: store)
                    }
                }

            default:
                VStack(alignment: .leading, spacing: HATVMetrics.gridSpacing) {
                    ForEach(visibleChildren) { child in
                        LovelaceCardRouterView(card: child, store: store)
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        StackCardView(
            card: LovelaceCardConfig(json: ["type": .string("horizontal-stack")], idPrefix: "stack"),
            store: AppStore()
        )
    }
}
