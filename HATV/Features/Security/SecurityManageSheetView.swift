import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Dedicated Apple TV Settings sheet to customize the auto-generated Security Dashboard:
/// toggle & reorder sections, pick featured security cameras, and exclude areas or noisy sensors.
struct SecurityManageSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: AppStore

    private enum ManageTab: String, CaseIterable, Identifiable {
        case sections = "Sections & Order"
        case cameras = "Featured Cameras"
        case areas = "Areas"
        case entities = "Sensors & Locks"

        var id: String { rawValue }
    }

    @State private var selectedTab: ManageTab = .sections

    var body: some View {
        let config = store.securityDashboardConfig

        ZStack {
            Color.black.opacity(0.66)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 26, padding: 0) {
                VStack(spacing: 0) {
                    // Header
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Customize Security Dashboard")
                                .font(HATypography.pageTitle)
                            Text("Toggle sections, reorder layout, choose featured cameras, and filter areas or sensors.")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }

                        Spacer()

                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(HATVGlassIconButtonStyle(size: 60))
                        .accessibilityLabel("Close")
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 20)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                    }

                    // Tab Switcher
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            ForEach(ManageTab.allCases) { tab in
                                Button(tab.rawValue) {
                                    selectedTab = tab
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: selectedTab == tab, tint: .haPrimary, minHeight: 56))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 16)
                    }
                    .focusSection()

                    // Body
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            switch selectedTab {
                            case .sections:
                                sectionsEditor(config: config)
                            case .cameras:
                                camerasEditor(config: config)
                            case .areas:
                                areasEditor(config: config)
                            case .entities:
                                entitiesEditor(config: config)
                            }
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 28)
                    }
                }
            }
            .frame(width: 1120)
            .frame(maxHeight: 920)
        }
        .onExitCommand {
            dismiss()
        }
    }

    // MARK: - 1. Sections & Order

    private func sectionsEditor(config: HATVSecurityDashboardConfig) -> some View {
        let ordered = config.normalizedSectionOrder
        return VStack(spacing: 12) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, kind in
                let isEnabled = !config.disabledSections.contains(kind)
                HStack(spacing: 16) {
                    Image(systemName: kind.symbolName)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(isEnabled ? Color.haPrimary : Color.secondary)
                        .frame(width: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(isEnabled ? Color.white : Color.secondary)
                        Text(kind.subtitle)
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button(isEnabled ? "Shown" : "Hidden") {
                                store.toggleSecuritySection(kind)
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: isEnabled, tint: .haPrimary, minHeight: 54))

                            Button {
                                store.moveSecuritySection(kind, direction: -1)
                            } label: {
                                Image(systemName: "arrow.up")
                            }
                            .buttonStyle(HATVGlassIconButtonStyle(size: 54))
                            .disabled(index == 0)
                            .accessibilityLabel("Move \(kind.title) Up")

                            Button {
                                store.moveSecuritySection(kind, direction: 1)
                            } label: {
                                Image(systemName: "arrow.down")
                            }
                            .buttonStyle(HATVGlassIconButtonStyle(size: 54))
                            .disabled(index == ordered.count - 1)
                            .accessibilityLabel("Move \(kind.title) Down")
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    // MARK: - 2. Featured Cameras

    private func camerasEditor(config: HATVSecurityDashboardConfig) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(config.featuredCameraIDs.isEmpty
                    ? "Auto mode: showing Favorites (or first 4 visible cameras)."
                    : "\(config.featuredCameraIDs.count) featured camera\(config.featuredCameraIDs.count == 1 ? "" : "s") pinned to Security.")
                    .font(HATypography.callout)
                    .foregroundStyle(Color.secondary)
                Spacer()
                if !config.featuredCameraIDs.isEmpty {
                    Button("Reset to Auto") {
                        store.updateSecurityDashboardConfig { $0.featuredCameraIDs = [] }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(minHeight: 50))
                }
            }

            if store.visibleCameras.isEmpty {
                HATVEmptyStateView(symbolName: "video.slash", title: "No Cameras Found", message: "No visible Home Assistant cameras are available.")
            } else {
                ForEach(store.visibleCameras) { cam in
                    let isPicked = config.featuredCameraIDs.contains(cam.entityID)
                    HStack(spacing: 16) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(isPicked ? Color.haPrimary : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cam.friendlyName)
                                .font(HATypography.cardTitle)
                            if let area = store.areaName(for: cam.entityID) {
                                Text(area)
                                    .font(HATypography.caption)
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                        Spacer()
                        Button(isPicked ? "Featured" : "Include") {
                            store.toggleSecurityFeaturedCamera(cam.entityID)
                        }
                        .buttonStyle(HATVGlassControlButtonStyle(isSelected: isPicked, tint: .haPrimary, minHeight: 54))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
    }

    // MARK: - 3. Areas Filter

    private func areasEditor(config: HATVSecurityDashboardConfig) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hide entire rooms from the Security Dashboard if they contain noisy motion or contact sensors.")
                .font(HATypography.callout)
                .foregroundStyle(Color.secondary)

            ForEach(store.areas) { area in
                let isIncluded = !config.excludedAreaIDs.contains(area.areaID)
                HStack(spacing: 16) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isIncluded ? Color.haPrimary : Color.secondary)
                    Text(area.name)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(isIncluded ? Color.white : Color.secondary)
                    Spacer()
                    Button(isIncluded ? "Included" : "Excluded") {
                        store.updateSecurityDashboardConfig { cfg in
                            if cfg.excludedAreaIDs.contains(area.areaID) {
                                cfg.excludedAreaIDs.remove(area.areaID)
                            } else {
                                cfg.excludedAreaIDs.insert(area.areaID)
                            }
                        }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: isIncluded, tint: .haPrimary, minHeight: 54))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    // MARK: - 4. Individual Entities

    private func entitiesEditor(config: HATVSecurityDashboardConfig) -> some View {
        let candidates = store.entities.values
            .filter { snap in
                snap.domain == .alarmControlPanel
                    || snap.domain == .lock
                    || snap.domain == .siren
                    || SecurityDashboardDiscovery.isEntryCover(snap)
                    || SecurityDashboardDiscovery.isLifeSafetySensor(snap)
                    || SecurityDashboardDiscovery.isPerimeterOpening(snap)
                    || SecurityDashboardDiscovery.isMotionOrActivity(snap)
            }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }

        return VStack(alignment: .leading, spacing: 12) {
            Text("Toggle individual auto-discovered sensors, locks, or alarms on or off.")
                .font(HATypography.callout)
                .foregroundStyle(Color.secondary)

            ForEach(candidates) { entity in
                let isIncluded = !config.excludedEntityIDs.contains(entity.entityID)
                HStack(spacing: 16) {
                    Image(systemName: HAIconResolver.symbolName(for: entity))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isIncluded ? Color.haPrimary : Color.secondary)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entity.friendlyName)
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(isIncluded ? Color.white : Color.secondary)
                        Text([store.areaName(for: entity.entityID), entity.formattedState].compactMap { $0 }.joined(separator: " · "))
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    Button(isIncluded ? "Shown" : "Excluded") {
                        store.updateSecurityDashboardConfig { cfg in
                            if cfg.excludedEntityIDs.contains(entity.entityID) {
                                cfg.excludedEntityIDs.remove(entity.entityID)
                            } else {
                                cfg.excludedEntityIDs.insert(entity.entityID)
                            }
                        }
                    }
                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: isIncluded, tint: .haPrimary, minHeight: 52))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}
