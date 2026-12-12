import Foundation
import HATVModels

extension AppStore {
    // MARK: - Main Menu Visibility

    static let showAmbientTabDefaultsKey = "hatv.menu.showAmbientTab"

    /// Energy is listed only when Home Assistant has an Energy dashboard or energy / power sensors,
    /// so homes without energy monitoring don't get a tab that can only show an empty state.
    var showsEnergyTab: Bool {
        hasEnergySensors || !(energyPrefs?.allStatisticIDs.isEmpty ?? true)
    }

    /// Ambient normally starts from the idle timer or the Options menu. Wall-display setups can pin it
    /// to the main menu from Settings › Ambient & Top Shelf.
    func setShowsAmbientTab(_ shown: Bool) {
        showsAmbientTab = shown
        UserDefaults.standard.set(shown, forKey: Self.showAmbientTabDefaultsKey)
        if !shown, selectedTab == .ambient {
            selectedTab = .dashboards
        }
    }
}
