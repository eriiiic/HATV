import Foundation
import HATVModels
import SwiftData
#if canImport(TVServices)
import TVServices
#endif

extension AppStore {
    // MARK: - Deep Links & Top Shelf

    func handleIncomingURL(
        _ url: URL,
        existingProfiles: [ServerProfile] = [],
        modelContext: ModelContext? = nil
    ) {
        #if DEBUG
        if let credentials = DebugLaunchConfig.credentialsFromDebugPairURL(url),
           let context = modelContext ?? self.modelContext {
            Task {
                do {
                    try await addAndConnectServer(
                        credentials: credentials,
                        existingProfiles: existingProfiles,
                        modelContext: context
                    )
                } catch {
                    alertMessage = error.localizedDescription
                }
            }
            return
        }
        #endif

        guard let link = HATVDeepLink(url: url) else { return }
        pendingDeepLink = link
        applyPendingDeepLinkIfNeeded()
    }

    func applyPendingDeepLinkIfNeeded() {
        guard phase == .ready, let link = pendingDeepLink else { return }
        pendingDeepLink = nil

        switch link {
        case .dashboards:
            selectedTab = .dashboards
        case .energy:
            selectedTab = .energy
        case .areas:
            selectedTab = .areas
        case .area(let areaID):
            selectedTab = .areas
            selectedAreaID = areaID
        case .cameras:
            selectedTab = .cameras
        case .camera(let entityID):
            selectedTab = .cameras
            presentCamera(entityID: entityID)
        case .assist:
            selectedTab = .assist
        case .ambient:
            activeOverlay = .ambientDisplay
        case .runScene(let entityID):
            // Any app can open an hatv:// URL, so only run scenes and scripts the user favourited.
            selectedTab = .dashboards
            guard isFavoriteEntity(entityID) else { return }
            // On a cold launch from Top Shelf, states may not have loaded yet, so call the service directly.
            let domain = entityID.hasPrefix("script.") ? "script" : "scene"
            Task { await callService(domain: domain, service: "turn_on", entityIDs: [entityID]) }
        }
    }

    func scheduleTopShelfSync() {
        guard topShelfSyncTask == nil else { return }
        topShelfSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self else { return }
            self.topShelfSyncTask = nil
            self.syncTopShelfSnapshot()
        }
    }

    func syncTopShelfSnapshot() {
        guard let server = activeServer else { return }
        let preferredCameras = favoriteCameras.isEmpty ? Array(visibleCameras.prefix(4)) : Array(favoriteCameras.prefix(4))
        let snapshot = HATVTopShelfSnapshot(
            locationName: instanceConfig?.locationName ?? server.name,
            dashboardTitle: selectedDashboard.title,
            lightsOnCount: lightsOnCount,
            activeClimateCount: activeClimateCount,
            activeMediaCount: activeMediaCount,
            totalCamerasCount: visibleCameras.count,
            favoriteCameras: preferredCameras.map { cam in
                HATVTopShelfCameraItem(
                    entityID: cam.entityID,
                    title: cam.friendlyName,
                    areaName: areaName(for: cam.entityID)
                )
            },
            favoriteScenes: favoriteSceneEntityIDs.prefix(6).map { id in
                HATVTopShelfSceneItem(entityID: id, title: entity(for: id)?.friendlyName ?? id)
            },
            displayStyle: topShelfDisplayStyle,
            thumbnailRevision: topShelfThumbnailRevision
        )
        guard snapshot != lastSyncedTopShelfSnapshot else { return }
        lastSyncedTopShelfSnapshot = snapshot
        HATVTopShelfStore.write(snapshot)
        #if canImport(TVServices)
        TVTopShelfContentProvider.topShelfContentDidChange()
        #endif
    }
}
