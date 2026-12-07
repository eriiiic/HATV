import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Quick Entity Search & Domain Filter modal inspired by `home-assistant/iOS` 2026 Quick Search
/// and `home-assistant/android` Device Controls — search by friendly name, `entity_id`, or **Area name**,
/// filter by domain (`All`, `Lights`, `Climate`, `Covers`, `Media`, `Cameras`, `Security`, `Actions`, `Sensors`),
/// and tap to toggle or long-press / press Info to open `MoreInfoSheetView`.
struct QuickEntitySearchSheetView: View {
    enum CategoryFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case lights = "Lights"
        case climate = "Climate"
        case covers = "Covers"
        case media = "Media"
        case cameras = "Cameras"
        case security = "Security"
        case actions = "Actions"
        case sensors = "Sensors"

        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    var isEmbeddedInTab: Bool = false

    @State private var query: String = ""
    @State private var selectedCategory: CategoryFilter = .all
    @FocusState private var isSearchFocused: Bool

    private let gridColumns = [
        GridItem(.adaptive(minimum: 290, maximum: 360), spacing: 12),
    ]

    private var filteredEntities: [HAEntitySnapshot] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.entities.values
            .filter { entity in
                if let entry = store.entityRegistry[entity.entityID], entry.disabledBy != nil {
                    return false
                }
                if !matchesCategory(entity) {
                    return false
                }
                guard !trimmed.isEmpty else { return true }
                let areaName = store.areaName(for: entity.entityID) ?? ""
                return entity.friendlyName.localizedCaseInsensitiveContains(trimmed)
                    || entity.entityID.localizedCaseInsensitiveContains(trimmed)
                    || areaName.localizedCaseInsensitiveContains(trimmed)
            }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive {
                    return lhs.isActive && !rhs.isActive
                }
                return lhs.friendlyName.localizedCaseInsensitiveCompare(rhs.friendlyName) == .orderedAscending
            }
    }

    var body: some View {
        let results = Array(filteredEntities.prefix(60))

        ZStack {
            if isEmbeddedInTab {
                HATVAppBackgroundView(store: store)
            } else {
                Color.black.opacity(0.82)
                    .ignoresSafeArea()
            }

            HACardSurface(cornerRadius: 22, padding: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.haPrimary)
                            .accessibilityHidden(true)

                        TextField("Search by name, entity_id, or room…", text: $query)
                            .font(HATypography.bodyMedium)
                            .focused($isSearchFocused)
                            .accessibilityLabel("Search entities by name, entity ID, or room")

                        if !query.isEmpty {
                            Button("Clear") {
                                query = ""
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(minHeight: 54))
                            .accessibilityLabel("Clear search query")
                        }

                        if !isEmbeddedInTab {
                            Button {
                                store.activeOverlay = nil
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(HATVGlassIconButtonStyle(size: 58))
                            .accessibilityLabel("Close Quick Search")
                        }
                    }
                    .focusSection()

                    ScrollView(.horizontal, showsIndicators: false) {
                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                ForEach(CategoryFilter.allCases) { cat in
                                    Button(cat.rawValue) {
                                        selectedCategory = cat
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: selectedCategory == cat, tint: .haAccent, minHeight: 54))
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .focusSection()

                    ScrollView {
                        if results.isEmpty {
                            HATVEmptyStateView(
                                symbolName: "magnifyingglass",
                                title: "No Matching Entities",
                                message: "Try a different room name, device name, or domain filter."
                            )
                        } else {
                            LazyVGrid(columns: gridColumns, spacing: 12) {
                                ForEach(results) { entity in
                                    let area = store.areaName(for: entity.entityID)
                                    let subtitle = [area, entity.formattedState].compactMap { $0 }.joined(separator: " · ")
                                    HATVEntityTile(
                                        entity: entity,
                                        customSubtitle: subtitle,
                                        onTap: {
                                            let id = entity.entityID
                                            if [.sensor, .binarySensor, .weather, .climate, .mediaPlayer, .alarmControlPanel].contains(entity.domain) {
                                                store.moreInfoPresentation = .init(entityID: id)
                                            } else if entity.domain == .camera {
                                                store.presentCamera(entityID: id)
                                            } else {
                                                Task { await store.performPrimaryAction(for: entity) }
                                            }
                                        },
                                        onLongPress: {
                                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                                        }
                                    )
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .focusSection()
                }
            }
            .frame(maxWidth: isEmbeddedInTab ? .infinity : 1200, maxHeight: isEmbeddedInTab ? .infinity : 840)
            .padding(.horizontal, isEmbeddedInTab ? HATVMetrics.screenHorizontalPadding : 0)
            .padding(.vertical, isEmbeddedInTab ? HATVMetrics.screenVerticalPadding : 0)
        }
        .task {
            if !isEmbeddedInTab {
                isSearchFocused = true
            }
        }
        .modifier(ConditionalOverlayExitModifier(isEnabled: !isEmbeddedInTab) {
            store.activeOverlay = nil
        })
    }

    private func matchesCategory(_ entity: HAEntitySnapshot) -> Bool {
        switch selectedCategory {
        case .all:
            if let entry = store.entityRegistry[entity.entityID], query.isEmpty, !entry.isPrimaryUserEntity {
                return false
            }
            return true
        case .lights:
            return entity.domain == .light || entity.domain == .switch
        case .climate:
            return entity.domain == .climate || entity.domain == .fan || entity.domain == .humidifier || entity.domain == .waterHeater
        case .covers:
            return entity.domain == .cover
        case .media:
            return entity.domain == .mediaPlayer || entity.domain == .remote
        case .cameras:
            return entity.domain == .camera
        case .security:
            return entity.domain == .lock || entity.domain == .alarmControlPanel
        case .actions:
            return [.scene, .script, .button, .inputButton, .automation].contains(entity.domain)
        case .sensors:
            return [.sensor, .binarySensor, .weather].contains(entity.domain)
        }
    }
}

#Preview {
    QuickEntitySearchSheetView(store: AppStore())
}

private struct ConditionalOverlayExitModifier: ViewModifier {
    let isEnabled: Bool
    let onExit: () -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.onExitCommand(perform: onExit)
        } else {
            content
        }
    }
}
