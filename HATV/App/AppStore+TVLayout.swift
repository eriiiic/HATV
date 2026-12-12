import Foundation
import HATVModels

extension AppStore {
    // MARK: - TV Layout Arrangement (rooms & scenes, set from the Siri Remote)

    enum TVLayoutList {
        case areas
        case scenes
    }

    /// Applies the saved order: known IDs first in the saved order, new ones after in their natural order.
    func tvLayoutOrdered<Item>(_ items: [Item], list: TVLayoutList, id: (Item) -> String) -> [Item] {
        let order = list == .areas ? tvLayoutAreaOrder : tvLayoutSceneOrder
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return items
            .filter { !tvLayoutHiddenIDs.contains(id($0)) }
            .enumerated()
            .sorted { lhs, rhs in
                let l = rank[id(lhs.element)] ?? (order.count + lhs.offset)
                let r = rank[id(rhs.element)] ?? (order.count + rhs.offset)
                return l < r
            }
            .map(\.element)
    }

    /// Moves an item one place earlier (-1) or later (+1) within what the TV Layout currently shows.
    func moveInTVLayout(_ itemID: String, visibleIDs: [String], list: TVLayoutList, by offset: Int) {
        var ids = visibleIDs
        guard let index = ids.firstIndex(of: itemID) else { return }
        let target = index + offset
        guard ids.indices.contains(target) else { return }
        ids.swapAt(index, target)
        switch list {
        case .areas: tvLayoutAreaOrder = ids
        case .scenes: tvLayoutSceneOrder = ids
        }
        persistTVLayout()
    }

    func hideInTVLayout(_ itemID: String) {
        tvLayoutHiddenIDs.insert(itemID)
        persistTVLayout()
    }

    func showAllHiddenInTVLayout() {
        tvLayoutHiddenIDs.removeAll()
        persistTVLayout()
    }

    private func persistTVLayout() {
        guard let serverID = activeServer?.id else { return }
        defaults.set(tvLayoutAreaOrder, forKey: "hatv.tvlayout.areaOrder.\(serverID)")
        defaults.set(tvLayoutSceneOrder, forKey: "hatv.tvlayout.sceneOrder.\(serverID)")
        defaults.set(Array(tvLayoutHiddenIDs).sorted(), forKey: "hatv.tvlayout.hidden.\(serverID)")
    }
}
