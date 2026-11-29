import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Primary Dashboards tab offering both **HA Faithful Layout** (rendering Lovelace views, sections,
/// masonry columns, built-in HA strategies, badges, and cards just like Home Assistant on iPhone/Android/Web)
/// and **TV Native Layout** (curated Apple TV smart-home overview), plus Quick Entity Search & Theme Picker.
struct DashboardsTabView: View {
    @Bindable var store: AppStore
    @State private var isShowingThemePicker = false
    @State private var isShowingQuickSearch = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Compact Top Bar
                    HStack(alignment: .center, spacing: 14) {
                        if store.isShowingSubview, store.dashboardRenderStyle != .tvCurated {
                            Button {
                                store.navigateBackFromSubview()
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(headerTitle)
                                .font(HATypography.pageTitle)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                HATVStatusPill(
                                    title: "\(store.lightsOnCount) Lights",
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

                        // Mode Toggle + Quick Search + Theme Picker
                        HStack(spacing: 8) {
                            Button {
                                isShowingQuickSearch = true
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                            .buttonStyle(HAPillButtonStyle())

                            Button {
                                store.setDashboardRenderStyle(.haFaithful)
                            } label: {
                                Label("HA Lovelace", systemImage: "rectangle.3.group.fill")
                            }
                            .buttonStyle(
                                HAPillButtonStyle(
                                    isSelected: store.dashboardRenderStyle != .tvCurated,
                                    tint: .haPrimary
                                )
                            )

                            Button {
                                store.setDashboardRenderStyle(.tvCurated)
                            } label: {
                                Label("TV Smart Home", systemImage: "appletv.fill")
                            }
                            .buttonStyle(
                                HAPillButtonStyle(
                                    isSelected: store.dashboardRenderStyle == .tvCurated,
                                    tint: .haAccent
                                )
                            )

                            Button {
                                isShowingThemePicker = true
                            } label: {
                                Label(themeButtonLabel, systemImage: "paintbrush.fill")
                                    .lineLimit(1)
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }

                        if store.dashboards.count > 1 {
                            Menu {
                                ForEach(store.dashboards) { dashboard in
                                    Button {
                                        store.setDashboardRenderStyle(.haFaithful)
                                        Task { await store.selectDashboard(dashboard) }
                                    } label: {
                                        Label(
                                            dashboard.title,
                                            systemImage: HAIconResolver.symbolName(forRawIcon: dashboard.icon)
                                        )
                                    }
                                }
                            } label: {
                                Label(store.selectedDashboard.title, systemImage: "rectangle.stack.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Primary Lovelace View Tabs (excludes `subview: true` views just like HA!)
                    if store.dashboardRenderStyle != .tvCurated,
                       !store.isShowingSubview,
                       let primaryViews = store.lovelaceConfig?.primaryViews,
                       primaryViews.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(primaryViews, id: \.view.id) { entry in
                                    let isSelected = entry.index == store.selectedViewIndex
                                    let labelText = viewTabLabel(for: entry.view)
                                    Button {
                                        store.selectPrimaryView(index: entry.index)
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(
                                                systemName: HAIconResolver.symbolName(
                                                    forRawIcon: entry.view.icon,
                                                    fallback: "square.grid.2x2"
                                                )
                                            )
                                            .font(.system(size: 14, weight: .semibold))

                                            if !labelText.isEmpty {
                                                Text(labelText)
                                            }
                                        }
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: .haPrimary))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .focusSection()
                    }

                    // Active Content
                    activeDashboardBody
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .onExitCommand {
                if store.isShowingSubview {
                    store.navigateBackFromSubview()
                }
            }
            .fullScreenCover(isPresented: $isShowingThemePicker) {
                ThemePickerSheetView(store: store)
            }
            .fullScreenCover(isPresented: $isShowingQuickSearch) {
                QuickEntitySearchSheetView(store: store)
            }
        }
    }

    @ViewBuilder
    private var activeDashboardBody: some View {
        if store.dashboardRenderStyle == .tvCurated {
            TVSmartHomeView(store: store)
        } else if store.isLoadingDashboard {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(.haAccent)
                Text("Loading Lovelace dashboard…")
                    .font(HATypography.bodyMedium)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 260)
        } else if let view = store.currentLovelaceView {
            if view.hasContent {
                LovelaceViewCanvas(viewConfig: view, store: store)
            } else if view.isStrategyGenerated {
                strategyGeneratedCanvas(strategyType: view.strategyType ?? store.lovelaceConfig?.strategyType, viewTitle: view.title)
            } else {
                HATVEmptyStateView(
                    symbolName: "rectangle.3.group",
                    title: view.title,
                    message: "This Lovelace view currently has no cards configured."
                )
            }
        } else if store.lovelaceConfig?.isStrategyGenerated == true {
            strategyGeneratedCanvas(strategyType: store.lovelaceConfig?.strategyType, viewTitle: store.selectedDashboard.title)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                let customDashboards = store.dashboards.filter { $0.normalizedURLPath != nil }
                if !customDashboards.isEmpty {
                    HACardSurface(padding: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "rectangle.3.group.fill")
                                .foregroundStyle(Color.haPrimary)
                            Text("'\(store.selectedDashboard.title)' is Home Assistant's auto-generated overview. Pick a custom Lovelace dashboard:")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                            Spacer()
                            ForEach(customDashboards.prefix(4)) { dash in
                                Button(dash.title) {
                                    Task { await store.selectDashboard(dash) }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                            }
                        }
                    }
                    .focusSection()
                }
                TVSmartHomeView(store: store)
            }
        }
    }

    /// Synthesizes built-in Home Assistant `src/panels/lovelace/strategies` (`areas`, `map`, `energy`, `home`, `original-states`)!
    @ViewBuilder
    private func strategyGeneratedCanvas(strategyType: String?, viewTitle: String) -> some View {
        let lower = strategyType?.lowercased() ?? ""
        if lower.contains("map") {
            MapAndCalendarCardView(
                card: LovelaceCardConfig(json: ["type": .string("map"), "title": .string(viewTitle)], idPrefix: "strat-map"),
                store: store
            )
        } else if lower.contains("area") {
            let columns = [GridItem(.adaptive(minimum: 340, maximum: 460), spacing: 14)]
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(store.areas) { area in
                    AreaSummaryCardView(
                        card: LovelaceCardConfig(
                            json: ["type": .string("area"), "area": .string(area.areaID)],
                            idPrefix: "strat-area-\(area.areaID)"
                        ),
                        store: store
                    )
                }
            }
        } else if lower.contains("energy") {
            VStack(spacing: 14) {
                EnergyUsageCardView(
                    card: LovelaceCardConfig(json: ["type": .string("energy-distribution")], idPrefix: "strat-ed"),
                    store: store
                )
                EnergyUsageCardView(
                    card: LovelaceCardConfig(json: ["type": .string("energy-usage-graph")], idPrefix: "strat-eu"),
                    store: store
                )
            }
        } else {
            TVSmartHomeView(store: store)
        }
    }

    private var themeButtonLabel: String {
        if store.backgroundPreset == .haDefault, let serverTheme = store.effectiveServerTheme {
            return serverTheme.name
        }
        return store.backgroundPreset.shortTitle
    }

    private var headerTitle: String {
        if store.dashboardRenderStyle == .tvCurated {
            return store.instanceConfig?.locationName ?? "Smart Home"
        }
        if store.isShowingSubview, let viewTitle = store.currentLovelaceView?.title, !viewTitle.isEmpty {
            return viewTitle
        }
        return store.selectedDashboard.title
    }

    private func viewTabLabel(for view: LovelaceViewConfig) -> String {
        if !view.title.hasPrefix("View ") {
            return view.title
        }
        if let path = view.path, !path.isEmpty {
            return path.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized
        }
        return view.icon != nil ? "" : view.title
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        DashboardsTabView(store: AppStore())
    }
}
