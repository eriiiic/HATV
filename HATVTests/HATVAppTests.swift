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
    @Test("AppStore computes active device counts and area membership accurately")
    func storeCountsAndAreaLookup() {
        let store = AppStore()
        store.areas = [
            HAArea(areaID: "living", name: "Living Room"),
            HAArea(areaID: "kitchen", name: "Kitchen"),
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
        ]

        #expect(store.lightsOnCount == 2)
        #expect(store.activeClimateCount == 1)
        #expect(store.activeMediaCount == 1)
        #expect(store.areaName(for: "light.lamp") == "Living Room")

        let livingEntities = store.entities(in: store.areas[0])
        #expect(livingEntities.map(\.entityID).sorted() == ["climate.living", "light.lamp"])
    }

    @Test("AppStore routes incoming hatv:// deep links to the expected tab")
    func deepLinkRouting() {
        let store = AppStore()
        store.phase = .ready

        store.handleIncomingURL(HATVDeepLink.assist.url)
        #expect(store.selectedTab == .assist)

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
