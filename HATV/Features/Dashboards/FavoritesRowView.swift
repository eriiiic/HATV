import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// One-click row of the user's favourite entities and scenes, shown above the dashboard.
/// Press runs the entity's primary action (toggle, run scene or script); long-press opens
/// a menu to reorder, open More Info, or remove it.
struct FavoritesRowView: View {
    @Bindable var store: AppStore
    @Environment(\.dashboardEntryFocus) private var entryFocus

    var body: some View {
        if !store.favoriteEntityIDs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Favorites")
                    .font(HATypography.sectionTitle)
                    .foregroundStyle(Color.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(store.favoriteEntityIDs, id: \.self) { entityID in
                            FavoriteEntityButton(entityID: entityID, store: store)
                                .modifier(OptionalFocusedModifier(
                                    binding: entityID == store.favoriteEntityIDs.first ? entryFocus : nil
                                ))
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                }
                .scrollClipDisabled()
            }
            .focusSection()
        }
    }
}

private struct FavoriteEntityButton: View {
    let entityID: String
    let store: AppStore

    var body: some View {
        // Reads only this entity, so a state change elsewhere doesn't re-render the row.
        let entity = store.entity(for: entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .secondary
        let isActive = entity?.isActive == true

        Button {
            guard let entity else { return }
            Task { await store.performPrimaryAction(for: entity) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: entity.map(HAIconResolver.symbolName(for:)) ?? "questionmark.circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isActive ? accent : Color.secondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entity?.friendlyName ?? entityID)
                        .font(HATypography.tilePrimary)
                        .lineLimit(1)
                    Text(entity.map(stateLine(for:)) ?? "Unavailable")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(minWidth: 220, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        .disabled(entity == nil)
        .accessibilityLabel(entity?.friendlyName ?? entityID)
        .accessibilityValue(entity.map(stateLine(for:)) ?? "Unavailable")
        .contextMenu {
            Button {
                store.moreInfoPresentation = .init(entityID: entityID)
            } label: {
                Label("More Info", systemImage: "info.circle")
            }
            Button {
                store.moveFavoriteEntity(entityID, by: -1)
            } label: {
                Label("Move Left", systemImage: "arrow.left")
            }
            Button {
                store.moveFavoriteEntity(entityID, by: 1)
            } label: {
                Label("Move Right", systemImage: "arrow.right")
            }
            Button(role: .destructive) {
                store.toggleFavoriteEntity(entityID)
            } label: {
                Label("Remove from Favorites", systemImage: "star.slash")
            }
        }
    }

    /// Scenes and scripts have no useful on/off state, so they say what pressing does.
    private func stateLine(for entity: HAEntitySnapshot) -> String {
        switch entity.domain {
        case .scene, .script, .button, .inputButton:
            return "Run"
        default:
            return entity.formattedState
        }
    }
}

/// Context-menu button that adds or removes an entity from Favorites. Drop it into any card's `.contextMenu`.
struct FavoriteToggleMenuButton: View {
    let entityID: String
    let store: AppStore

    var body: some View {
        let isFavorite = store.isFavoriteEntity(entityID)
        Button {
            store.toggleFavoriteEntity(entityID)
        } label: {
            Label(
                isFavorite ? "Remove from Favorites" : "Add to Favorites",
                systemImage: isFavorite ? "star.slash" : "star"
            )
        }
    }
}
