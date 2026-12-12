import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Curated Apple TV-native Smart Home dashboard proposing cards automatically from Home Assistant state:
/// Hero Weather & Active Media, Live Camera Previews + Mosaic launcher, Direct Climate & Thermostat Dials,
/// Quick Scenes, Active Controls, and Rooms.
struct TVSmartHomeView: View {
    @Bindable var store: AppStore

    private let tileColumns = [
        GridItem(.adaptive(minimum: 280, maximum: 380), spacing: 14),
    ]

    private let climateColumns = [
        GridItem(.adaptive(minimum: 380, maximum: 500), spacing: 16),
    ]

    var body: some View {
        let alphabeticalScenes = store.entities.values
            .filter { ($0.domain == .scene || $0.domain == .script) && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        let scenes = Array(store.tvLayoutOrdered(alphabeticalScenes, list: .scenes, id: { $0.entityID }).prefix(12))
        let sceneIDs = scenes.map(\.entityID)
        let rooms = store.tvLayoutOrdered(store.areas, list: .areas, id: { $0.areaID })
        let roomIDs = rooms.map(\.areaID)
        let climates = store.entities.values
            .filter { $0.domain == .climate && !$0.isUnavailable && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        let activeDevices = store.entities.values
            .filter { [.light, .cover, .lock, .fan, .switch].contains($0.domain) && $0.isActive && store.isPrimaryVisibleEntity($0.entityID) }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        let weatherEntity = store.entities.values.first { $0.domain == .weather && store.isPrimaryVisibleEntity($0.entityID) }
            ?? store.entities.values.first { $0.domain == .weather }
        let playingMedia = store.entities.values.first { $0.domain == .mediaPlayer && $0.isActive && store.isPrimaryVisibleEntity($0.entityID) }

        VStack(alignment: .leading, spacing: 26) {
            // 1. Hero Summary Row (Weather + Now Playing)
            if weatherEntity != nil || playingMedia != nil {
                HStack(alignment: .top, spacing: 16) {
                    if let weather = weatherEntity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: weather.entityID)
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: HAIconResolver.weatherSymbolName(for: weather.state))
                                    .font(.system(size: 38, weight: .semibold))
                                    .symbolRenderingMode(.multicolor)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(weather.friendlyName)
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(.secondary)
                                    Text(weather.formattedState)
                                        .font(HATypography.entityValue)
                                    if let cond = weather.secondaryStatus {
                                        Text(cond)
                                            .font(HATypography.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity, minHeight: 112)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
                    }

                    if let media = playingMedia {
                        Button {
                            store.moreInfoPresentation = .init(entityID: media.entityID)
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: "play.tv.fill")
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(.haMediaPurple)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(media.friendlyName)
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(.secondary)
                                    Text(media.mediaTitle ?? media.formattedState)
                                        .font(HATypography.cardTitle)
                                        .lineLimit(1)
                                    if let artist = media.mediaArtist ?? media.appName {
                                        Text(artist)
                                            .font(HATypography.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity, minHeight: 112)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haMediaPurple))
                    }
                }
                .focusSection()
            }

            // 2. Live Cameras Strip + Mosaic Launcher
            if !store.visibleCameras.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HATVSectionHeader(
                            title: "Live Cameras",
                            subtitle: "\(store.visibleCameras.count)",
                            symbolName: "video.fill",
                            onWallpaper: true
                        )
                        Spacer()
                        Button {
                            store.presentMosaic()
                        } label: {
                            Label("Open Mosaic", systemImage: store.preferredMosaicLayout.symbolName)
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(store.visibleCameras.prefix(6)) { cam in
                                Button {
                                    store.presentCamera(entityID: cam.entityID)
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        LiveCameraSnapshotView(
                                            entityID: cam.entityID,
                                            store: store,
                                            refreshInterval: 5.0
                                        )
                                        .frame(width: 340, height: 192)
                                        .clipped()

                                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)

                                        Text(cam.friendlyName)
                                            .font(HATypography.tilePrimary)
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                            .padding(12)
                                    }
                                    .frame(width: 340, height: 192)
                                    .clipped()
                                }
                                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .focusSection()
            }

            // 3. Direct Thermostats & Climate Control on Main Dashboard
            if !climates.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HATVSectionHeader(
                        title: "Thermostats & Climate",
                        subtitle: "\(climates.count)",
                        symbolName: "thermometer.medium",
                        onWallpaper: true
                    )
                    LazyVGrid(columns: climateColumns, spacing: 16) {
                        ForEach(climates.prefix(8)) { climate in
                            ThermostatCardView.forEntity(climate, store: store)
                        }
                    }
                }
                .focusSection()
            }

            // 4. Quick Scenes & Automations
            if !scenes.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HATVSectionHeader(title: "Scenes & Actions", subtitle: "\(scenes.count)", symbolName: "sparkles", onWallpaper: true)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(scenes) { scene in
                                Button {
                                    Task { await store.performPrimaryAction(for: scene) }
                                } label: {
                                    Label(scene.friendlyName, systemImage: HAIconResolver.symbolName(for: scene))
                                }
                                .buttonStyle(HAPillButtonStyle(tint: .haMediaPurple))
                                .contextMenu {
                                    FavoriteToggleMenuButton(entityID: scene.entityID, store: store)
                                    arrangeButtons(id: scene.entityID, visibleIDs: sceneIDs, list: .scenes, axisIsHorizontal: true)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .focusSection()
            }

            // 5. Currently Active Devices
            if !activeDevices.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HATVSectionHeader(title: "Active Right Now", subtitle: "\(activeDevices.count)", symbolName: "bolt.fill", onWallpaper: true)
                    LazyVGrid(columns: tileColumns, spacing: 12) {
                        ForEach(activeDevices.prefix(16)) { entity in
                            HATVEntityTile(
                                entity: entity,
                                onTap: { Task { await store.performPrimaryAction(for: entity) } },
                                onLongPress: { store.moreInfoPresentation = .init(entityID: entity.entityID) }
                            )
                        }
                    }
                }
                .focusSection()
            }

            // 6. Rooms Grid
            if !rooms.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HATVSectionHeader(title: "Rooms", subtitle: "\(rooms.count)", symbolName: "house.fill", onWallpaper: true)
                    LazyVGrid(columns: tileColumns, spacing: 12) {
                        ForEach(rooms) { area in
                            Button {
                                store.selectedAreaID = area.areaID
                                store.selectedTab = .areas
                            } label: {
                                RoomTileView(area: area, entities: store.entities(in: area))
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
                            .contextMenu {
                                arrangeButtons(id: area.areaID, visibleIDs: roomIDs, list: .areas, axisIsHorizontal: false)
                            }
                        }
                    }
                }
                .focusSection()
            } else if store.areas.isEmpty && activeDevices.isEmpty && climates.isEmpty {
                allDomainsFallback
            }

            // Long-press a room or scene to move or hide it; this brings hidden ones back.
            if !store.tvLayoutHiddenIDs.isEmpty {
                Button {
                    store.showAllHiddenInTVLayout()
                } label: {
                    Label("Show \(store.tvLayoutHiddenIDs.count) Hidden Rooms and Scenes", systemImage: "eye")
                }
                .buttonStyle(HAPillButtonStyle())
                .focusSection()
            }
        }
    }

    @ViewBuilder
    private func arrangeButtons(id: String, visibleIDs: [String], list: AppStore.TVLayoutList, axisIsHorizontal: Bool) -> some View {
        Button {
            store.moveInTVLayout(id, visibleIDs: visibleIDs, list: list, by: -1)
        } label: {
            Label(axisIsHorizontal ? "Move Left" : "Move Earlier", systemImage: axisIsHorizontal ? "arrow.left" : "arrow.up")
        }
        Button {
            store.moveInTVLayout(id, visibleIDs: visibleIDs, list: list, by: 1)
        } label: {
            Label(axisIsHorizontal ? "Move Right" : "Move Later", systemImage: axisIsHorizontal ? "arrow.right" : "arrow.down")
        }
        Button(role: .destructive) {
            store.hideInTVLayout(id)
        } label: {
            Label("Hide from TV Layout", systemImage: "eye.slash")
        }
    }

    private var allDomainsFallback: some View {
        let domains: [HAEntityDomain] = [.light, .mediaPlayer, .switch, .cover, .sensor]
        let grouped = domains.compactMap { domain -> (HAEntityDomain, [HAEntitySnapshot])? in
            let items = store.entities.values
                .filter { $0.domain == domain }
                .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
            guard !items.isEmpty else { return nil }
            return (domain, Array(items.prefix(12)))
        }

        return VStack(alignment: .leading, spacing: 22) {
            ForEach(grouped, id: \.0) { domain, items in
                VStack(alignment: .leading, spacing: 12) {
                    HATVSectionHeader(
                        title: domain.displayGroupTitle,
                        subtitle: "\(items.count)",
                        symbolName: HAIconResolver.domainSymbolName(domain: domain, isActive: true),
                        onWallpaper: true
                    )
                    LazyVGrid(columns: tileColumns, spacing: 12) {
                        ForEach(items) { entity in
                            HATVEntityTile(
                                entity: entity,
                                onTap: { Task { await store.performPrimaryAction(for: entity) } },
                                onLongPress: { store.moreInfoPresentation = .init(entityID: entity.entityID) }
                            )
                        }
                    }
                }
                .focusSection()
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        TVSmartHomeView(store: AppStore())
    }
}
