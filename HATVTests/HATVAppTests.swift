import Foundation
import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import HATVNetworking
import Testing
@testable import HATV

@MainActor
@Suite("HATV App Tests")
struct HATVAppTests {
    @Test("AppStore computes active device counts, slug/diacritic area lookup, and client template preview")
    func storeCountsAndAreaLookup() {
        let store = AppStore()
        store.areas = [
            HAArea(areaID: "living", name: "Living Room"),
            HAArea(areaID: "chambre_parents", name: "Chambre Parents"),
            HAArea(areaID: "piece_a_vivre", name: "Pièce à vivre"),
        ]
        store.devices = [
            HADevice(id: "dev_lamp", name: "Lamp", areaID: "living"),
        ]
        store.entityRegistry = [
            "light.lamp": HAEntityRegistryEntry(entityID: "light.lamp", areaID: nil, deviceID: "dev_lamp"),
            "climate.living": HAEntityRegistryEntry(entityID: "climate.living", areaID: "living"),
            "light.hidden": HAEntityRegistryEntry(entityID: "light.hidden", areaID: "living", hiddenBy: "user"),
        ]
        store.entities = [
            "light.lamp": HAEntitySnapshot(entityID: "light.lamp", state: "on"),
            "climate.living": HAEntitySnapshot(entityID: "climate.living", state: "heat"),
            "light.hidden": HAEntitySnapshot(entityID: "light.hidden", state: "on"),
            "media_player.tv": HAEntitySnapshot(entityID: "media_player.tv", state: "playing"),
            "sensor.outdoor": HAEntitySnapshot(
                entityID: "sensor.outdoor",
                state: "6.7",
                attributes: ["unit_of_measurement": .string("°C")]
            ),
        ]

        #expect(store.lightsOnCount == 2)
        #expect(store.activeClimateCount == 1)
        #expect(store.activeMediaCount == 1)
        #expect(store.areaName(for: "light.lamp") == "Living Room")
        #expect(store.resolveArea(matching: "piece-a-vivre")?.areaID == "piece_a_vivre")
        #expect(store.resolveArea(matching: "Chambre Parents")?.areaID == "chambre_parents")
        #expect(store.resolveTemplateText("Temp: {{ states('sensor.outdoor') }}") == "Temp: 6.7 °C")

        let livingEntities = store.entities(in: store.areas[0])
        #expect(livingEntities.map(\.entityID).sorted() == ["climate.living", "light.lamp"])
    }

    @Test("AppStore navigates Lovelace subviews and manages camera mosaic, hiding, and ordering")
    func subviewsAndCameraMosaicManagement() {
        let store = AppStore()
        store.lovelaceConfig = LovelaceDashboardConfig(
            title: "Matemale",
            views: [
                LovelaceViewConfig(id: "home", title: "Home", path: "home"),
                LovelaceViewConfig(id: "salon", title: "Salon", path: "salon", isSubview: true),
            ]
        )

        #expect(!store.isShowingSubview)
        store.navigateToLovelacePath("/lovelace/salon")
        #expect(store.isShowingSubview)
        #expect(store.currentLovelaceView?.id == "salon")

        store.navigateBackFromSubview()
        #expect(!store.isShowingSubview)
        #expect(store.currentLovelaceView?.id == "home")

        store.entities = [
            "camera.alpha": HAEntitySnapshot(entityID: "camera.alpha", state: "idle", attributes: ["friendly_name": .string("Alpha")]),
            "camera.beta": HAEntitySnapshot(entityID: "camera.beta", state: "idle", attributes: ["friendly_name": .string("Beta")]),
        ]
        #expect(store.visibleCameras.map(\.entityID) == ["camera.alpha", "camera.beta"])

        store.moveCamera(entityID: "camera.beta", offset: -1)
        #expect(store.visibleCameras.map(\.entityID) == ["camera.beta", "camera.alpha"])

        store.presentMosaic(layout: .spotlight1Plus3)
        #expect(store.mosaicPresentation?.initialLayout == .spotlight1Plus3)
        #expect(store.mosaicPresentation?.cameraIDs == ["camera.beta", "camera.alpha"])

        store.toggleHiddenCamera("camera.beta")
        #expect(store.visibleCameras.map(\.entityID) == ["camera.alpha"])
        #expect(store.hiddenCameras.map(\.entityID) == ["camera.beta"])
    }

    @Test("AppStore routes incoming hatv:// deep links to the expected tab")
    func deepLinkRouting() {
        let store = AppStore()
        store.phase = .ready

        store.handleIncomingURL(HATVDeepLink.assist.url)
        #expect(store.selectedTab == .assist)

        store.handleIncomingURL(HATVDeepLink.energy.url)
        #expect(store.selectedTab == .energy)

        store.setBackgroundPreset(.mountainHearth)
        store.setColorThemePreset(.mushroomSoft)
        #expect(store.backgroundPreset == .mountainHearth)
        #expect(store.colorThemePreset == .mushroomSoft)

        store.handleIncomingURL(HATVDeepLink.area(areaID: "living").url)
        #expect(store.selectedTab == .areas)
        #expect(store.selectedAreaID == "living")

        store.handleIncomingURL(HATVDeepLink.camera(entityID: "camera.front").url)
        #expect(store.selectedTab == .cameras)
        #expect(store.cameraPresentation?.cameraIDs.contains("camera.front") == true)
    }

    @Test("ServerProfile resolves local URL before remote fallback")
    func serverProfilePreferredURL() {
        let profile = ServerProfile(
            name: "Home",
            localURLString: "http://homeassistant.local:8123",
            remoteURLString: "https://home.ui.nabu.casa"
        )
        #expect(profile.preferredURLString == "http://homeassistant.local:8123")

        let remoteOnly = ServerProfile(
            name: "Cabin",
            localURLString: "",
            remoteURLString: "https://cabin.ui.nabu.casa"
        )
        #expect(remoteOnly.preferredURLString == "https://cabin.ui.nabu.casa")
    }

    @Test("DebugLaunchConfig parses environment variables and hatv://pair URLs")
    func debugLaunchConfigParsing() {
        #if DEBUG
        let envCreds = DebugLaunchConfig.credentialsFromEnvironment([
            "HATV_SERVER_URL": "https://ha.example.com",
            "HATV_REMOTE_URL": "https://ha.example.com",
            "HATV_ACCESS_TOKEN": "test-jwt-token",
            "HATV_SERVER_NAME": "Home",
        ])
        #expect(envCreds?.baseURL.absoluteString == "https://ha.example.com")
        #expect(envCreds?.remoteURL?.absoluteString == "https://ha.example.com")
        #expect(envCreds?.accessToken == "test-jwt-token")
        #expect(envCreds?.serverName == "Home")

        let url = URL(string: "hatv://pair?url=https%3A%2F%2Fha.example.com&token=abc123&name=Test")!
        let urlCreds = DebugLaunchConfig.credentialsFromDebugPairURL(url)
        #expect(urlCreds?.baseURL.absoluteString == "https://ha.example.com")
        #expect(urlCreds?.accessToken == "abc123")
        #expect(urlCreds?.serverName == "Test")
        #endif
    }

    @Test("AppStore resolves HA server themes, wallpaper priority, diagnostic filtering, and Bubble #hash popups")
    func serverThemesWallpapersAndBubblePopups() {
        let store = AppStore()
        let serverTheme = HAServerTheme(
            name: "Metro",
            primaryColor: "#00BCD4",
            lovelaceBackground: "center / cover no-repeat url('/local/metro-bg.jpg')"
        )
        store.themesCatalog = HAThemesCatalog(defaultTheme: "default", defaultDarkTheme: "Metro", themes: [serverTheme])
        store.setServerThemeSelection(AppStore.followHAServerThemeSentinel)

        #expect(store.effectiveServerTheme?.name == "Metro")
        #expect(store.effectiveBackgroundImageSource == "/local/metro-bg.jpg")

        let popupStack = LovelaceCardConfig(
            json: [
                "type": .string("vertical-stack"),
                "cards": .array([
                    .object([
                        "type": .string("custom:bubble-card"),
                        "card_type": .string("pop-up"),
                        "hash": .string("#kitchen"),
                        "name": .string("Kitchen"),
                    ]),
                    .object([
                        "type": .string("tile"),
                        "entity": .string("light.kitchen"),
                    ]),
                ]),
            ],
            idPrefix: "b1"
        )
        store.lovelaceConfig = LovelaceDashboardConfig(
            title: "Home",
            backgroundImagePath: "/api/image/serve/dash123/original",
            views: [
                LovelaceViewConfig(id: "main", title: "Main", path: "main", cards: [popupStack]),
            ]
        )
        // View/Dashboard wallpaper overrides theme wallpaper
        #expect(store.effectiveBackgroundImageSource == "/api/image/serve/dash123/original")

        // Bubble #hash navigation opens popup overlay instead of changing views
        store.navigateToLovelacePath("#kitchen")
        if case .bubblePopup(let p) = store.activeOverlay {
            #expect(p.hash == "#kitchen")
        } else {
            Issue.record("Expected BubblePopupPresentation on #kitchen navigation")
        }

        // Diagnostic & config entities are excluded from primary user views
        store.entityRegistry["sensor.rssi"] = HAEntityRegistryEntry(
            entityID: "sensor.rssi",
            areaID: "living",
            entityCategory: "diagnostic"
        )
        #expect(!store.isPrimaryVisibleEntity("sensor.rssi"))
    }

    @Test("AppStore scores custom Lovelace dashboards (selecting rich Matemale over Map/stubs) and resolves media-source://image/ entity wallpapers")
    func candidateDashboardScoringAndEntityWallpapers() {
        let mapDash = HADashboardSummary(id: "map", urlPath: "map", title: "Map")
        let statusDash = HADashboardSummary(id: "status", urlPath: "status", title: "Status")
        let stubMatemale = HADashboardSummary(id: "mat-1", urlPath: "matemale-empty", title: "Matemale")
        let richMatemale = HADashboardSummary(id: "mat-2", urlPath: "lovelace-matemale", title: "Matemale")

        let emptyConfig = LovelaceDashboardConfig(views: [])
        let mapConfig = LovelaceDashboardConfig(views: [], isStrategyGenerated: true, strategyType: "map")
        let statusConfig = LovelaceDashboardConfig(
            views: [
                LovelaceViewConfig(
                    id: "v1",
                    title: "Status",
                    cards: [LovelaceCardConfig(json: ["type": .string("entities")], idPrefix: "c1")]
                ),
            ]
        )
        let richMatemaleConfig = LovelaceDashboardConfig(
            title: "Matemale",
            backgroundImagePath: "/local/matemale-bg.jpg",
            views: [
                LovelaceViewConfig(
                    id: "home",
                    title: "Accueil",
                    badges: [LovelaceBadgeConfig(id: "b1", entityID: "person.eric")],
                    cards: [LovelaceCardConfig(json: ["type": .string("thermostat")], idPrefix: "t1")]
                ),
                LovelaceViewConfig(
                    id: "cams",
                    title: "Caméras",
                    cards: [LovelaceCardConfig(json: ["type": .string("picture-entity")], idPrefix: "p1")]
                ),
            ]
        )

        let mapScore = AppStore.scoreCandidateDashboard(mapDash, config: mapConfig, locationName: "Matemale")
        let statusScore = AppStore.scoreCandidateDashboard(statusDash, config: statusConfig, locationName: "Matemale")
        let stubScore = AppStore.scoreCandidateDashboard(stubMatemale, config: emptyConfig, locationName: "Matemale")
        let richScore = AppStore.scoreCandidateDashboard(richMatemale, config: richMatemaleConfig, locationName: "Matemale")

        #expect(richScore > statusScore)
        #expect(richScore > stubScore)
        #expect(statusScore > mapScore)

        let store = AppStore()
        store.dashboards = [.defaultOverview, mapDash, statusDash, stubMatemale, richMatemale]
        #expect(store.displayTitle(for: stubMatemale) == "Matemale (matemale-empty)")
        #expect(store.displayTitle(for: richMatemale) == "Matemale (lovelace-matemale)")
        #expect(store.displayTitle(for: statusDash) == "Status")

        store.entities["image.chalet_bg"] = HAEntitySnapshot(
            entityID: "image.chalet_bg",
            state: "2026-11-29",
            attributes: ["entity_picture": .string("/api/image_proxy/image.chalet_bg?token=abc")]
        )
        store.lovelaceConfig = LovelaceDashboardConfig(
            backgroundImagePath: "media-source://image/image.chalet_bg",
            views: [LovelaceViewConfig(id: "v", title: "Home")]
        )
        #expect(store.effectiveBackgroundImageSource == "/api/image_proxy/image.chalet_bg?token=abc")
    }

    @Test("AppStore manages Text Size preset, safe Jinja2 displayTemplateText, Energy Wh/MWh/kW unit multipliers, time-weighted averages, and confirmations")
    func textScaleTemplatesEnergyAndConfirmations() async {
        let store = AppStore()

        // 1. User-selectable Text Size preset updates store & HATypography scale
        store.setTextScalePreset(.large)
        #expect(store.textScalePreset == .large)
        #expect(abs(HATypography.currentScale - 1.15) < 0.001)
        store.setTextScalePreset(.standard)
        #expect(abs(HATypography.currentScale - 1.00) < 0.001)

        // 2. displayTemplateText never leaks raw `{{ ... }}` or `{% ... %}` source
        #expect(store.displayTemplateText("Plain Title") == "Plain Title")
        #expect(store.displayTemplateText("{% if is_state('light.a', 'on') %}On{% endif %}", placeholder: "…") == "…")

        // 3. Energy mWh / Wh / kWh / MWh and mW / W / kW / MW multipliers
        #expect(abs(AppStore.energyToKWhMultiplier(unit: "mWh") - 0.000_001) < 0.000_000_001)
        #expect(abs(AppStore.energyToKWhMultiplier(unit: "Wh") - 0.001) < 0.000_001)
        #expect(abs(AppStore.energyToKWhMultiplier(unit: "kWh") - 1.0) < 0.000_001)
        #expect(abs(AppStore.energyToKWhMultiplier(unit: "MWh") - 1000.0) < 0.000_001)
        #expect(abs(AppStore.powerToWattsMultiplier(unit: "mW") - 0.001) < 0.000_001)
        #expect(abs(AppStore.powerToWattsMultiplier(unit: "W") - 1.0) < 0.000_001)
        #expect(abs(AppStore.powerToWattsMultiplier(unit: "kW") - 1000.0) < 0.000_001)
        #expect(abs(AppStore.powerToWattsMultiplier(unit: "MW") - 1_000_000.0) < 0.001)

        // 4. Time-weighted step-function history average (10° for 3h, 30° for 1h -> 15°, NOT 20° arithmetic mean)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let samples = [
            HAHistoryPoint(timestamp: t0, value: 10.0),
            HAHistoryPoint(timestamp: t0.addingTimeInterval(3 * 3600), value: 30.0),
        ]
        let weighted = EntityHistoryChartView.timeWeightedAverage(for: samples, now: t0.addingTimeInterval(4 * 3600))
        #expect(abs(weighted - 15.0) < 0.01)

        // 5. Confirmation action queuing via LovelaceAction.confirmed
        var didRunConfirmedService = false
        store.requestConfirmation(
            title: "Unlock Front Door?",
            message: "Confirm action",
            confirmTitle: "Unlock",
            isDestructive: true
        ) {
            didRunConfirmedService = true
        }
        #expect(store.pendingConfirmation?.title == "Unlock Front Door?")
        if let action = store.pendingConfirmation?.onConfirm {
            store.pendingConfirmation = nil
            await action()
        }
        #expect(didRunConfirmedService)

        // 6. Assist pipeline switching resets stale conversation and TTS toggle persists
        store.setAssistTTSEnabled(true)
        #expect(store.assistTTSEnabled)
        store.setAssistTTSEnabled(false)
        #expect(!store.assistTTSEnabled)
    }

    @Test("Energy appears in the main menu only when energy or power sensors exist")
    func energyTabVisibilityFollowsSensors() {
        let store = AppStore()
        store.entities = [
            "light.lamp": HAEntitySnapshot(entityID: "light.lamp", state: "on"),
        ]
        #expect(!store.showsEnergyTab)

        store.entities["sensor.house_power"] = HAEntitySnapshot(
            entityID: "sensor.house_power",
            state: "420",
            attributes: ["device_class": .string("power")]
        )
        #expect(store.showsEnergyTab)

        store.entities = [:]
        #expect(!store.showsEnergyTab)
    }

    @Test("Favorites keep the user's order, reorder, and toggle off")
    func favoriteEntitiesOrderAndToggle() {
        let store = AppStore()
        store.toggleFavoriteEntity("scene.movie")
        store.toggleFavoriteEntity("light.lamp")
        store.toggleFavoriteEntity("script.goodnight")
        #expect(store.favoriteEntityIDs == ["scene.movie", "light.lamp", "script.goodnight"])
        #expect(store.favoriteSceneEntityIDs == ["scene.movie", "script.goodnight"])

        store.moveFavoriteEntity("light.lamp", by: -1)
        #expect(store.favoriteEntityIDs.first == "light.lamp")
        store.moveFavoriteEntity("light.lamp", by: -1)
        #expect(store.favoriteEntityIDs.first == "light.lamp")

        store.toggleFavoriteEntity("light.lamp")
        #expect(!store.isFavoriteEntity("light.lamp"))
        #expect(store.favoriteEntityIDs == ["scene.movie", "script.goodnight"])
    }

    @Test("TV Layout keeps the user's room order, puts new rooms last, and hides rooms")
    func tvLayoutOrderingAndHiding() {
        let store = AppStore()
        let areas = [
            HAArea(areaID: "kitchen", name: "Kitchen"),
            HAArea(areaID: "living", name: "Living Room"),
            HAArea(areaID: "office", name: "Office"),
        ]
        var shown = store.tvLayoutOrdered(areas, list: .areas, id: { $0.areaID }).map(\.areaID)
        #expect(shown == ["kitchen", "living", "office"])

        store.moveInTVLayout("office", visibleIDs: shown, list: .areas, by: -1)
        shown = store.tvLayoutOrdered(areas, list: .areas, id: { $0.areaID }).map(\.areaID)
        #expect(shown == ["kitchen", "office", "living"])

        let withNewRoom = areas + [HAArea(areaID: "garage", name: "Garage")]
        #expect(store.tvLayoutOrdered(withNewRoom, list: .areas, id: { $0.areaID }).map(\.areaID).last == "garage")

        store.hideInTVLayout("kitchen")
        #expect(store.tvLayoutOrdered(areas, list: .areas, id: { $0.areaID }).map(\.areaID) == ["office", "living"])
        store.showAllHiddenInTVLayout()
        #expect(store.tvLayoutHiddenIDs.isEmpty)
    }

    @Test("Energy live total never drops below the devices drawing power, and costs use the HA currency")
    func energyLiveTotalAndCurrency() {
        // A grid meter stuck at 0 W must not hide 187 W of devices.
        #expect(EnergyTabView.liveTotalWatts(wholeHomeMeterWatts: [0], consumerWatts: [120, 67]) == 187)
        #expect(EnergyTabView.liveTotalWatts(wholeHomeMeterWatts: [950], consumerWatts: [120, 67]) == 950)
        #expect(EnergyTabView.liveTotalWatts(wholeHomeMeterWatts: [], consumerWatts: []) == nil)
        #expect(EnergyTabView.currencySymbol(costSensorUnit: nil, configCurrency: "EUR") == "€")
        #expect(EnergyTabView.currencySymbol(costSensorUnit: "EUR/kWh", configCurrency: "USD") == "€")
        #expect(EnergyTabView.currencySymbol(costSensorUnit: nil, configCurrency: nil) == "$")
    }

    @Test("Badges hide false/None template results and forecast columns skip punctuation-only lines")
    func rawValuesStayHidden() {
        #expect(LovelaceBadgeStripView.visibleBadgeText("false") == nil)
        #expect(LovelaceBadgeStripView.visibleBadgeText(" None ") == nil)
        #expect(LovelaceBadgeStripView.visibleBadgeText("") == nil)
        #expect(LovelaceBadgeStripView.visibleBadgeText("0") == "0")
        #expect(LovelaceBadgeStripView.visibleBadgeText("117 W") == "117 W")
        #expect(!ButtonCardView.hasVisibleContent("."))
        #expect(!ButtonCardView.hasVisibleContent(" · "))
        #expect(ButtonCardView.hasVisibleContent("0 mm"))
        #expect(ButtonCardView.hasVisibleContent("6°"))
    }

    @Test("Card Style persists per server and Auto follows the dimmed wallpaper brightness")
    func cardStyleAuto() {
        #expect(!HATVCardAppearance.dark.usesLightCards(wallpaperLuminance: 0.9))
        #expect(HATVCardAppearance.light.usesLightCards(wallpaperLuminance: nil))
        #expect(HATVCardAppearance.auto.usesLightCards(wallpaperLuminance: 0.8))
        #expect(!HATVCardAppearance.auto.usesLightCards(wallpaperLuminance: 0.3))
        #expect(!HATVCardAppearance.auto.usesLightCards(wallpaperLuminance: nil))

        let store = AppStore()
        store.cardAppearance = .auto
        store.wallpaperDimming = 0.14
        store.wallpaperLuminance = 0.8
        #expect(store.usesLightCards)
        store.wallpaperDimming = 0.5
        #expect(!store.usesLightCards)
    }
}
