import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Primary Home / Dashboards tab displaying the user's Home Assistant Lovelace dashboards
/// natively with tvOS 26 Liquid Glass controls, plus an automatic Smart Overview fallback.
struct DashboardsTabView: View {
    @Bindable var store: AppStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    // Header bar with live status pills and dashboard switcher
                    HStack(alignment: .center, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.selectedDashboard.title)
                                .font(.largeTitle.weight(.bold))

                            HStack(spacing: 12) {
                                HATVStatusPill(
                                    title: "\(store.lightsOnCount) Lights On",
                                    symbolName: "lightbulb.fill",
                                    tint: store.lightsOnCount > 0 ? .haActiveAmber : .secondary
                                )
                                HATVStatusPill(
                                    title: "\(store.activeClimateCount) Climate",
                                    symbolName: "thermometer.medium",
                                    tint: store.activeClimateCount > 0 ? .haClimateHeat : .secondary
                                )
                                HATVStatusPill(
                                    title: "\(store.activeMediaCount) Media",
                                    symbolName: "play.tv.fill",
                                    tint: store.activeMediaCount > 0 ? .haMediaPurple : .secondary
                                )
                            }
                        }

                        Spacer()

                        if store.dashboards.count > 1 {
                            Menu {
                                ForEach(store.dashboards) { dashboard in
                                    Button {
                                        Task { await store.selectDashboard(dashboard) }
                                    } label: {
                                        Label(
                                            dashboard.title,
                                            systemImage: HAIconResolver.symbolName(forRawIcon: dashboard.icon)
                                        )
                                    }
                                }
                            } label: {
                                Label("Switch Dashboard", systemImage: "rectangle.stack.fill")
                            }
                            .buttonStyle(.glass)
                        }
                    }
                    .focusSection()

                    // Lovelace View switcher pills
                    if let views = store.lovelaceConfig?.views, views.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 16) {
                                HStack(spacing: 16) {
                                    ForEach(Array(views.enumerated()), id: \.element.id) { index, view in
                                        let isSelected = index == store.selectedViewIndex
                                        Button {
                                            store.selectedViewIndex = index
                                        } label: {
                                            Label(
                                                view.title,
                                                systemImage: HAIconResolver.symbolName(
                                                    forRawIcon: view.icon,
                                                    fallback: "square.grid.2x2"
                                                )
                                            )
                                        }
                                        .buttonStyle(.glass)
                                        .tint(isSelected ? .haPrimary : .clear)
                                    }
                                }
                                .padding(.vertical, 6)
                            }
                        }
                        .focusSection()
                    }

                    // Active Lovelace view or Smart Overview fallback
                    if store.isLoadingDashboard {
                        HStack(spacing: 16) {
                            ProgressView()
                                .tint(.haAccent)
                            Text("Loading dashboard…")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 300)
                    } else if let view = store.currentLovelaceView, view.hasContent {
                        LovelaceViewCanvas(viewConfig: view, store: store)
                    } else {
                        SmartOverviewFallbackView(store: store)
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
        }
    }
}

/// Auto-generated native overview shown when a dashboard uses Home Assistant's default strategy
/// (no custom Lovelace YAML views configured yet).
private struct SmartOverviewFallbackView: View {
    @Bindable var store: AppStore

    private let columns = [
        GridItem(.adaptive(minimum: 320, maximum: 420), spacing: HATVMetrics.gridSpacing),
    ]

    var body: some View {
        let favoriteDomains: [HAEntityDomain] = [.light, .climate, .mediaPlayer, .switch, .scene, .cover, .lock]
        let grouped = favoriteDomains.compactMap { domain -> (HAEntityDomain, [HAEntitySnapshot])? in
            let matches = store.entities.values
                .filter { $0.domain == domain }
                .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
            guard !matches.isEmpty else { return nil }
            return (domain, Array(matches.prefix(12)))
        }

        if grouped.isEmpty {
            HATVEmptyStateView(
                symbolName: "square.grid.2x2",
                title: "No Entities Yet",
                message: "Once Home Assistant finishes syncing your states, your rooms, lights, climate, and media controls will appear here."
            )
        } else {
            VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                ForEach(grouped, id: \.0) { domain, items in
                    VStack(alignment: .leading, spacing: 20) {
                        HATVSectionHeader(
                            title: domain.displayGroupTitle,
                            subtitle: "\(items.count)",
                            symbolName: HAIconResolver.domainSymbolName(domain: domain, isActive: true)
                        )

                        LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                            ForEach(items) { entity in
                                HATVEntityTile(
                                    entity: entity,
                                    onTap: {
                                        Task { await store.performPrimaryAction(for: entity) }
                                    },
                                    onLongPress: {
                                        store.moreInfoPresentation = .init(entityID: entity.entityID)
                                    }
                                )
                            }
                        }
                        .focusSection()
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        DashboardsTabView(store: AppStore())
    }
}
