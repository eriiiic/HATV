import Foundation
import HATVModels

extension AppStore {
    // MARK: - Favorite Entities & Scenes

    static let favoriteEntitiesKeyPrefix = "hatv.favorites.entities."

    func isFavoriteEntity(_ entityID: String) -> Bool {
        favoriteEntityIDs.contains(entityID)
    }

    /// Adds or removes an entity from the Favorites row, keeping the order the user added them in.
    func toggleFavoriteEntity(_ entityID: String) {
        if let index = favoriteEntityIDs.firstIndex(of: entityID) {
            favoriteEntityIDs.remove(at: index)
        } else {
            favoriteEntityIDs.append(entityID)
        }
        persistFavoriteEntities()
    }

    func moveFavoriteEntity(_ entityID: String, by offset: Int) {
        guard let index = favoriteEntityIDs.firstIndex(of: entityID) else { return }
        let target = index + offset
        guard favoriteEntityIDs.indices.contains(target) else { return }
        favoriteEntityIDs.swapAt(index, target)
        persistFavoriteEntities()
    }

    /// Favourite scenes and scripts, in the user's order, for Top Shelf actions.
    var favoriteSceneEntityIDs: [String] {
        favoriteEntityIDs.filter { id in
            id.hasPrefix("scene.") || id.hasPrefix("script.")
        }
    }

    private func persistFavoriteEntities() {
        if let serverID = activeServer?.id {
            defaults.set(favoriteEntityIDs, forKey: Self.favoriteEntitiesKeyPrefix + serverID)
        }
        scheduleTopShelfSync()
    }
}
