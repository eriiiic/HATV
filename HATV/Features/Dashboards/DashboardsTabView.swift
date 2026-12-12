import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Primary Dashboards tab matching the official Home Assistant iPhone & Android Companion apps (`hui-root`):
/// - **HA Lovelace (Default)**: Sleek single-row Home Assistant toolbar with Lovelace view tabs, centered wrapping
///   badges (`hui-view-badges`), sections/masonry/panel/sidebar layouts, server themes, and authenticated wallpapers.
/// - **TV View (Optional)**: Curated Apple TV smart-home summary when explicitly toggled.
struct DashboardsTabView: View {
    @Environment(\.haTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ServerProfile.createdAt) private var serverProfiles: [ServerProfile]
    @Bindable var store: AppStore
    @FocusState private var dashboardEntryFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Color.clear
                            .frame(height: 0)
                            .id("dashboard-scroll-top")

                        // The top bar shares the first row with the system tab pill ("‹ Dashboards"),
                        // starting just right of it, instead of taking a row of its own below it.
                        Group {
                            if store.dashboardRenderStyle == .tvCurated {
                                tvCuratedTopBar
                            } else {
                                haLovelaceTopBar
                            }
                        }
                        .padding(.leading, Self.systemTabPillReserve)
                        // Swiping down from the top bar did not reach the cards on a real dashboard.
                        // Move focus explicitly to the first favourite or view badge below.
                        .onMoveCommand { direction in
                            if direction == .down {
                                dashboardEntryFocused = true
                            }
                        }

                        VStack(alignment: .leading, spacing: 18) {
                            if !store.isShowingSubview {
                                FavoritesRowView(store: store)
                            }

                            activeDashboardBody
                        }
                        .focusSection()
                        .environment(\.dashboardEntryFocus, $dashboardEntryFocused)
                    }
                    .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                    .padding(.top, Self.topRowInset)
                    .padding(.bottom, 24)
                }
                .ignoresSafeArea(.container, edges: .top)
                .onChange(of: store.activeViewIndex) { _, _ in
                    scrollProxy.scrollTo("dashboard-scroll-top", anchor: .top)
                }
                .onChange(of: store.selectedDashboard.id) { _, _ in
                    scrollProxy.scrollTo("dashboard-scroll-top", anchor: .top)
                }
            }
            .background {
                HATVAppBackgroundView(store: store)
            }
            .modifier(SubviewBackExitModifier(isEnabled: store.isShowingSubview) {
                store.navigateBackFromSubview()
            })
        }
    }

    /// Width kept free on the left of the first row for the system tab pill (measured on Apple TV 4K at 1080p:
    /// the pill ends ~300pt from the screen edge; content starts at 80pt safe area + 60pt padding).
    static let systemTabPillReserve: CGFloat = 180
    /// Top inset that centres the 58pt top bar on the system tab pill (measured on device: pill centre y≈80).
    static let topRowInset: CGFloat = 33

    // MARK: - 1. Authentic Home Assistant `hui-root` Top App Bar

    @ViewBuilder
    private var haLovelaceTopBar: some View {
        HStack(alignment: .center, spacing: 12) {
            if store.isShowingSubview {
                Button {
                    store.navigateBackFromSubview()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: theme.primaryAccent))

                Text(store.currentLovelaceView?.title ?? store.displayTitle(for: store.selectedDashboard))
                    .font(HATypography.sectionTitle)
                    .lineLimit(1)
            } else if let primaryViews = store.lovelaceConfig?.primaryViews, primaryViews.count > 1 {
                // Dashboard first, then its views: the current dashboard name stays visible.
                dashboardSwitcherOrTitle(prominent: false)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(primaryViews, id: \.view.id) { entry in
                            let isSelected = entry.index == store.selectedViewIndex
                            let labelText = viewTabLabel(for: entry.view)
                            let accessibleTabName = labelText.isEmpty ? entry.view.title : labelText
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
                                    .font(.system(size: 15, weight: .semibold))

                                    if !labelText.isEmpty {
                                        Text(labelText)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: theme.primaryAccent))
                            .accessibilityLabel(accessibleTabName)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else {
                dashboardSwitcherOrTitle(prominent: true)
            }

            Spacer(minLength: 10)

            HStack(spacing: 10) {
                if store.isDemoMode {
                    Button {
                        store.exitDemoMode()
                    } label: {
                        Label("Sample Home · Connect", systemImage: "sparkles")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                } else if !store.connectionStatus.isConnected {
                    TimelineView(.periodic(from: .now, by: 5)) { context in
                        let ageSuffix: String = {
                            guard let updated = store.lastEntitiesUpdatedAt else { return "" }
                            let secs = max(0, Int(context.date.timeIntervalSince(updated)))
                            if secs < 60 { return " · \(secs)s ago" }
                            return " · \(secs / 60)m ago"
                        }()
                        HATVStatusPill(
                            title: "\(store.connectionStatus.label)\(ageSuffix)",
                            symbolName: "arrow.triangle.2.circlepath",
                            tint: .haWarning
                        )
                    }
                }

                if store.securityViewOnlyMode {
                    HATVStatusPill(
                        title: "View-Only",
                        symbolName: "eye.fill",
                        tint: .haWarning
                    )
                }

                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        let unreadNotifs = store.activeNotifications.count
                        if unreadNotifs > 0 {
                            Button {
                                store.activeOverlay = .notifications
                            } label: {
                                Label("\(unreadNotifs)", systemImage: "bell.badge.fill")
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: true, tint: .haActiveAmber, minHeight: 58))
                            .accessibilityLabel("\(unreadNotifs) Active Notifications")
                        }

                        Menu {
                            if unreadNotifs == 0 {
                                Button {
                                    store.activeOverlay = .notifications
                                } label: {
                                    Label("Notifications", systemImage: "bell")
                                }
                            }

                            Button {
                                store.activeOverlay = .ambientDisplay
                            } label: {
                                Label("Start Ambient Display", systemImage: "moon.stars.fill")
                            }

                            Button {
                                store.setDashboardRenderStyle(.tvCurated)
                            } label: {
                                Label("Use TV Layout", systemImage: "appletv.fill")
                            }

                            Button {
                                Task { await store.reloadMetadataAndClearCaches() }
                            } label: {
                                Label("Reload Dashboards", systemImage: "arrow.triangle.2.circlepath")
                            }

                            if serverProfiles.count > 1, !store.isDemoMode {
                                Section("Switch Home") {
                                    ForEach(serverProfiles) { profile in
                                        let isCurrent = profile.id == store.activeServer?.id
                                        Button {
                                            guard !isCurrent else { return }
                                            Task {
                                                await store.activateServer(profile, in: serverProfiles, modelContext: modelContext)
                                            }
                                        } label: {
                                            Label(profile.name, systemImage: isCurrent ? "checkmark.circle.fill" : "house")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .buttonStyle(HATVGlassIconButtonStyle(size: 58))
                        .accessibilityLabel("Dashboard Options")
                    }
                }
            }
        }
        .padding(.top, 4)
        .focusSection()
        .onPlayPauseCommand {
            store.triggerPlayPauseShortcut()
        }
    }

    // MARK: - 2. Optional Apple TV Curated Top Bar

    @ViewBuilder
    private var tvCuratedTopBar: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.instanceConfig?.locationName ?? "Smart Home")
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

            HStack(spacing: 8) {
                Button {
                    store.activeOverlay = .quickSearch
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(HAPillButtonStyle())
                .accessibilityLabel("Quick Entity Search")

                Button {
                    store.setDashboardRenderStyle(.haFaithful)
                } label: {
                    Label("Use HA Layout", systemImage: "rectangle.3.group.fill")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: theme.primaryAccent))
            }
        }
        .padding(.top, 4)
        .focusSection()
    }

    // MARK: - 3. Active Dashboard Body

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
            haGeneratedStatesOverview
        }
    }

    /// Synthesizes built-in Home Assistant `src/panels/lovelace/strategies` (`areas`, `map`, `energy`, `home`, `original-states`)
    /// just like the official Home Assistant iOS & Android apps!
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
            haGeneratedStatesOverview
        }
    }

    /// Faithful Home Assistant `generate-lovelace-config.ts` (`original-states` / `home`) fallback when a user manually selects
    /// an unconfigured Overview: renders top `hui-view-badges` (`person.*`, `weather.*`, `sun.sun`, `alarm_control_panel.*`,
    /// active `update.*`) + multi-column Lovelace `EntitiesCardView` cards per Area & Domain!
    @ViewBuilder
    private var haGeneratedStatesOverview: some View {
        let customDashboards = store.dashboards.filter { $0.normalizedURLPath != nil }
        let autoBadges = synthesizedOverviewBadges
        let syntheticCards = synthesizedOverviewCards
        let columns = LovelaceLayoutEngine.distributeMasonryColumns(cards: syntheticCards, columnCount: 3)

        VStack(alignment: .leading, spacing: 18) {
            if !customDashboards.isEmpty {
                HACardSurface(padding: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.stack.fill")
                            .foregroundStyle(theme.primaryAccent)
                        Text("Switch to custom Lovelace dashboard:")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                        Spacer()
                        ForEach(customDashboards.prefix(5)) { dash in
                            Button(store.displayTitle(for: dash)) {
                                Task { await store.selectDashboard(dash, persistSelection: true) }
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: theme.primaryAccent))
                        }
                    }
                }
                .focusSection()
            }

            if !autoBadges.isEmpty {
                LovelaceBadgeStripView(badges: autoBadges, store: store, alignment: .center)
                    .focusSection()
            }

            if !syntheticCards.isEmpty {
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
    }

    private var synthesizedOverviewBadges: [LovelaceBadgeConfig] {
        var list: [LovelaceBadgeConfig] = []
        let persons = store.entities.values
            .filter { $0.domain == .person && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        for p in persons {
            list.append(
                LovelaceBadgeConfig(
                    id: "auto-badge-\(p.entityID)",
                    entityID: p.entityID,
                    showName: true,
                    showState: true,
                    showIcon: true,
                    showEntityPicture: true
                )
            )
        }

        let weathers = store.entities.values
            .filter { $0.domain == .weather && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        for w in weathers.prefix(2) {
            list.append(
                LovelaceBadgeConfig(
                    id: "auto-badge-\(w.entityID)",
                    entityID: w.entityID,
                    showName: true,
                    showState: true,
                    showIcon: true
                )
            )
        }

        if let sun = store.entities["sun.sun"] {
            list.append(
                LovelaceBadgeConfig(
                    id: "auto-badge-\(sun.entityID)",
                    entityID: sun.entityID,
                    showName: false,
                    showState: true,
                    showIcon: true
                )
            )
        }

        let updates = store.entities.values
            .filter { $0.domain == .update && $0.isActive }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        for u in updates.prefix(4) {
            list.append(
                LovelaceBadgeConfig(
                    id: "auto-badge-\(u.entityID)",
                    entityID: u.entityID,
                    showName: true,
                    showState: true,
                    showIcon: true
                )
            )
        }
        return list
    }

    private var synthesizedOverviewCards: [LovelaceCardConfig] {
        var cards: [LovelaceCardConfig] = []

        if let weather = store.entities.values.first(where: { $0.domain == .weather && store.isPrimaryVisibleEntity($0.entityID) }) {
            cards.append(
                LovelaceCardConfig(
                    json: ["type": .string("weather-forecast"), "entity": .string(weather.entityID), "show_forecast": .bool(true)],
                    idPrefix: "auto-weather"
                )
            )
        }

        for cam in store.visibleCameras.prefix(6) {
            cards.append(
                LovelaceCardConfig(
                    json: ["type": .string("picture-entity"), "entity": .string(cam.entityID)],
                    idPrefix: "auto-cam-\(cam.entityID)"
                )
            )
        }

        let climates = store.entities.values
            .filter { $0.domain == .climate && !$0.isUnavailable && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        for climate in climates {
            cards.append(
                LovelaceCardConfig(
                    json: ["type": .string("thermostat"), "entity": .string(climate.entityID)],
                    idPrefix: "auto-clim-\(climate.entityID)"
                )
            )
        }

        for area in store.areas {
            let areaEntities = store.entities(in: area)
                .filter { ![.camera, .climate, .weather].contains($0.domain) }
                .prefix(10)
            guard !areaEntities.isEmpty else { continue }
            cards.append(
                LovelaceCardConfig(
                    json: [
                        "type": .string("entities"),
                        "title": .string(area.name),
                        "entities": .array(areaEntities.map { .string($0.entityID) }),
                    ],
                    idPrefix: "auto-area-\(area.areaID)"
                )
            )
        }
        return cards
    }

    /// Current dashboard name. With more than one dashboard it doubles as the switcher, so the name
    /// and the way to change it are the same control.
    @ViewBuilder
    private func dashboardSwitcherOrTitle(prominent: Bool) -> some View {
        let currentTitle = store.displayTitle(for: store.selectedDashboard)
        if store.dashboards.count > 1 {
            Menu {
                ForEach(store.dashboards) { dashboard in
                    Button {
                        store.setDashboardRenderStyle(.haFaithful)
                        Task { await store.selectDashboard(dashboard, persistSelection: true) }
                    } label: {
                        Label(
                            store.displayTitle(for: dashboard),
                            systemImage: dashboard.id == store.selectedDashboard.id
                                ? "checkmark.circle.fill"
                                : HAIconResolver.symbolName(forRawIcon: dashboard.icon)
                        )
                    }
                }
            } label: {
                Label(currentTitle, systemImage: "rectangle.stack.fill")
                    .lineLimit(1)
            }
            .buttonStyle(HATVGlassControlButtonStyle(isSelected: true, tint: theme.primaryAccent, minHeight: 58))
            .accessibilityLabel("Dashboard: \(currentTitle). Switch dashboard")
        } else {
            HStack(spacing: 10) {
                Image(systemName: HAIconResolver.symbolName(forRawIcon: store.selectedDashboard.icon, fallback: "house.fill"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(theme.primaryAccent)
                    .accessibilityHidden(true)
                Text(currentTitle)
                    .font(prominent ? HATypography.pageTitle : HATypography.sectionTitle)
                    .lineLimit(1)
            }
        }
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

/// Attaches `.onExitCommand` ONLY when `isEnabled == true` so primary Lovelace views allow the Siri Remote
/// Back/Menu (`<`) button to return focus to the `.sidebarAdaptable` TabView and exit to the tvOS Home Screen.
private struct SubviewBackExitModifier: ViewModifier {
    let isEnabled: Bool
    let onBack: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.onExitCommand(perform: onBack)
        } else {
            content
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        DashboardsTabView(store: AppStore())
    }
    .modelContainer(for: ServerProfile.self, inMemory: true)
}
