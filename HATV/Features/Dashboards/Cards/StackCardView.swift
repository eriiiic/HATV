import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders container Lovelace cards (`grid`, `horizontal-stack`, `vertical-stack`, `conditional`, `state-switch`,
/// `custom:stack-in-card`, `custom:vertical-stack-in-card`, `custom:mod-card`, and `custom:layout-card`).
struct StackCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var resolvedChildren: [LovelaceCardConfig] {
        if !card.stateSwitchCards.isEmpty {
            let selectorEntity = card.entityID.flatMap(store.entity(for:))
            let stateKey = selectorEntity?.state ?? ""
            let matched = card.stateSwitchCards[stateKey]
                ?? card.stateSwitchCards[stateKey.lowercased()]
                ?? card.raw["default"]?.stringValue.flatMap { card.stateSwitchCards[$0] }
                ?? card.stateSwitchCards["default"]
            if let matched, matched.isVisible(using: store.entity(for:)) {
                return [matched]
            }
            return []
        }
        return card.childCards.filter { $0.isVisible(using: store.entity(for:)) }
    }

    var body: some View {
        let visibleChildren = resolvedChildren

        if !visibleChildren.isEmpty {
            let content = VStack(alignment: .leading, spacing: 12) {
                if let title = card.title, !title.isEmpty {
                    HATVSectionHeader(title: store.resolveTemplateText(title) ?? title)
                }

                switch stackOrientation {
                case .horizontal:
                    HStack(alignment: .top, spacing: HATVMetrics.gridSpacing) {
                        ForEach(visibleChildren) { child in
                            LovelaceCardRouterView(card: child, store: store)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }

                case .grid:
                    let colCount = max(1, min(card.columns ?? 3, 4))
                    let columns = Array(
                        repeating: GridItem(.flexible(), spacing: HATVMetrics.gridSpacing, alignment: .top),
                        count: colCount
                    )
                    LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                        ForEach(visibleChildren) { child in
                            LovelaceCardRouterView(card: child, store: store)
                        }
                    }

                case .vertical:
                    VStack(alignment: .leading, spacing: HATVMetrics.gridSpacing) {
                        ForEach(visibleChildren) { child in
                            LovelaceCardRouterView(card: child, store: store)
                        }
                    }
                }
            }

            if card.kind == .stackInCard {
                HACardSurface(padding: 12) {
                    content
                }
            } else {
                content
            }
        }
    }

    private enum Orientation {
        case horizontal
        case vertical
        case grid
    }

    private var stackOrientation: Orientation {
        if card.kind == .horizontalStack {
            return .horizontal
        }
        if card.kind == .grid {
            return .grid
        }
        if card.kind == .stackInCard, card.raw["mode"]?.stringValue?.lowercased() == "horizontal" {
            return .horizontal
        }
        if card.kind == .layoutWrapper {
            let layoutType = card.raw["layout_type"]?.stringValue?.lowercased() ?? ""
            if layoutType.contains("horizontal") {
                return .horizontal
            }
            if layoutType.contains("grid") || layoutType.contains("masonry") || card.childCards.count > 1 {
                return .grid
            }
        }
        return .vertical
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
