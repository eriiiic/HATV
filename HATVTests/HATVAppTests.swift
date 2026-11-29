import Foundation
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
}
