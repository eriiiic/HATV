import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders a Home Assistant Lovelace view faithfully using HA's exact view layout engines:
/// - `sections` (`hui-sections-view` + 12-column `hui-grid-section`)
/// - `masonry` (`hui-masonry-view` height-balanced multi-column layout)
/// - `panel` (`hui-panel-view` full-bleed single card)
/// - `sidebar` (`hui-sidebar-view` 70% main + 30% sidebar)
struct LovelaceViewCanvas: View {
    let viewConfig: LovelaceViewConfig
    @Bindable var store: AppStore
    @Environment(\.dashboardEntryFocus) private var entryFocus

    /// The favourites row sits above the canvas on main views and owns the entry point when shown.
    private var favoritesTakeEntryFocus: Bool {
        !store.isShowingSubview && !store.favoriteEntityIDs.isEmpty
    }

    /// Without favourites or view badges, the first card of the first section takes focus from the top bar.
    private var firstCardTakesEntryFocus: Bool {
        !favoritesTakeEntryFocus && viewConfig.badges.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let headerCard = viewConfig.headerCard, headerCard.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) {
                LovelaceCardRouterView(card: headerCard, store: store)
            }

            if !viewConfig.badges.isEmpty {
                // With no favourites row above, the first view badge is where Down from the top bar lands.
                LovelaceBadgeStripView(
                    badges: viewConfig.badges,
                    store: store,
                    entryFocus: favoritesTakeEntryFocus ? nil : entryFocus,
                    singleRow: true
                )
                .focusSection()
            }

            switch viewConfig.layoutKind {
            case .sections:
                sectionsCanvas
            case .panel:
                panelCanvas
            case .sidebar:
                sidebarCanvas
            case .masonry:
                masonryCanvas
            }
        }
    }

    // MARK: - 1. Home Assistant `sections` Layout (`hui-sections-view` + 12-col `hui-grid-section`)

    @ViewBuilder
    private var sectionsCanvas: some View {
        let visibleSections = viewConfig.sections.filter { section in
            section.isVisible(using: store.entity(for:))
                && (section.cards.contains(where: { $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) })
                    || section.badges.contains(where: { $0.isVisible(using: store.entity(for:)) }))
        }
        let effectiveMaxColumns = store.currentDashboardColumnOverride ?? viewConfig.maxColumns
        let sectionRows = LovelaceLayoutEngine.packSectionRows(
            sections: visibleSections,
            maxColumns: effectiveMaxColumns
        )

        let firstCardID = firstCardTakesEntryFocus
            ? sectionRows.first?.first?.section.cards.first(where: {
                $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID)
            })?.id
            : nil

        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(sectionRows.enumerated()), id: \.offset) { _, row in
                sectionRowView(row: row, totalColumns: effectiveMaxColumns, entryCardID: firstCardID)
            }
        }
    }

    private func sectionRowView(row: [LovelaceLayoutEngine.SectionRowItem], totalColumns: Int, entryCardID: String?) -> some View {
        HASectionRowLayout(totalColumns: max(1, totalColumns), spacing: 20) {
            ForEach(row) { item in
                sectionContainer(section: item.section, entryCardID: entryCardID)
                    .haSectionColumnSpan(item.span)
            }
        }
    }

    @ViewBuilder
    private func sectionContainer(section: LovelaceSectionConfig, entryCardID: String?) -> some View {
        let visibleCards = section.cards.filter { $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) }
        let cardRows = LovelaceLayoutEngine.packSectionCardRows(cards: visibleCards)

        let inner = VStack(alignment: .leading, spacing: HATVMetrics.gridSpacing) {
            if let title = section.title, !title.isEmpty {
                HATVSectionHeader(title: title, onWallpaper: !section.hasBackground)
            }
            if !section.badges.isEmpty {
                LovelaceBadgeStripView(badges: section.badges, store: store, alignment: .leading)
            }

            ForEach(Array(cardRows.enumerated()), id: \.offset) { _, cardRow in
                HStack(alignment: .top, spacing: HATVMetrics.gridSpacing) {
                    ForEach(cardRow) { entry in
                        LovelaceCardRouterView(card: entry.card, store: store)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .modifier(OptionalFocusedModifier(binding: entry.card.id == entryCardID ? entryFocus : nil))
                    }
                    // If a single 6-col card sits alone in a 12-col row, preserve its half-section width like HA
                    let rowCols = cardRow.reduce(0) { $0 + $1.columns }
                    if rowCols <= 6, cardRow.count == 1 {
                        Spacer(minLength: 0)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .focusSection()

        if section.hasBackground {
            HACardSurface(cornerRadius: 18, padding: 16) {
                inner
            }
        } else {
            inner
        }
    }

    // MARK: - 2. Home Assistant `masonry` Layout (`hui-masonry-view`)

    @ViewBuilder
    private var masonryCanvas: some View {
        let visibleCards = viewConfig.cards.filter { $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) }
        let effectiveMaxColumns = store.currentDashboardColumnOverride ?? viewConfig.maxColumns
        let columnCount = max(1, min(effectiveMaxColumns, max(1, visibleCards.count)))
        let columns = LovelaceLayoutEngine.distributeMasonryColumns(cards: visibleCards, columnCount: columnCount)

        if visibleCards.isEmpty {
            HATVEmptyStateView(
                symbolName: "eye.slash",
                title: viewConfig.title,
                message: "No cards match the current visibility conditions."
            )
        } else {
            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(columns.enumerated()), id: \.offset) { _, colCards in
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(colCards) { card in
                            LovelaceCardRouterView(card: card, store: store)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .focusSection()
                }
            }
        }
    }

    // MARK: - 3. Home Assistant `panel` Layout (`hui-panel-view`)

    @ViewBuilder
    private var panelCanvas: some View {
        let visibleCards = viewConfig.cards.filter { $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) }
        if let first = visibleCards.first {
            LovelaceCardRouterView(card: first, store: store)
                .frame(maxWidth: .infinity)
                .focusSection()
        }
    }

    // MARK: - 4. Home Assistant `sidebar` Layout (`hui-sidebar-view`)

    @ViewBuilder
    private var sidebarCanvas: some View {
        let visibleCards = viewConfig.cards.filter { $0.isVisible(using: store.entity(for:), currentUserID: store.currentUserID) }
        let mainCards = visibleCards.filter { !$0.isSidebarCard }
        let sideCards = visibleCards.filter(\.isSidebarCard)

        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(mainCards) { card in
                    LovelaceCardRouterView(card: card, store: store)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .focusSection()

            if !sideCards.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(sideCards) { card in
                        LovelaceCardRouterView(card: card, store: store)
                    }
                }
                .frame(width: 440, alignment: .topLeading)
                .focusSection()
            }
        }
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
