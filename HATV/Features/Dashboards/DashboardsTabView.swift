import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Primary Dashboards tab offering both **HA Faithful Layout** (rendering Lovelace views, sections,
/// masonry columns, badges, and cards just like Home Assistant on iPhone/Android/Web) and
/// **TV Native Layout** (curated Apple TV smart-home overview).
struct DashboardsTabView: View {
    @Bindable var store: AppStore
    @State private var isShowingThemePicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Compact Top Bar
                    HStack(alignment: .center, spacing: 14) {
                        if store.isShowingSubview, store.dashboardRenderStyle != .tvCurated {
                            Button {
                                store.navigateBackFromSubview()
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(headerTitle)
                                .font(HATypography.pageTitle)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                HATVStatusPill(
                                    title: "\(store.lightsOnCount) Lights",
                                    symbolName: "lightbulb.fill",
                                    tint: store.lightsOnCount > 0 ? .haActiveAmber : .secondary
                                )
                                HATVStatusPill(
                                    title: "\(store.activeClimateCount) Climate",
                                    symbolName: "thermometer.medium",
                                    tint: store.activeClimateCount > 0 ? .haClimateHeat : .secondary
                                )
                                HATVStatusPill(
                                    title: "\(store.activeMediaCount) Media",
                                    symbolName: "play.tv.fill",
                                    tint: store.activeMediaCount > 0 ? .haMediaPurple : .secondary
                                )
                            }
                        }

                        Spacer()

                        // Mode Toggle: HA Faithful vs TV Native
                        HStack(spacing: 8) {
                            Button {
                                store.setDashboardRenderStyle(.haFaithful)
                            } label: {
                                Label("HA Lovelace", systemImage: "rectangle.3.group.fill")
                            }
                            .buttonStyle(
                                HAPillButtonStyle(
                                    isSelected: store.dashboardRenderStyle != .tvCurated,
                                    tint: .haPrimary
                                )
                            )

                            Button {
                                store.setDashboardRenderStyle(.tvCurated)
                            } label: {
                                Label("TV Smart Home", systemImage: "appletv.fill")
                            }
                            .buttonStyle(
                                HAPillButtonStyle(
                                    isSelected: store.dashboardRenderStyle == .tvCurated,
                                    tint: .haAccent
                                )
                            )

                            Button {
                                isShowingThemePicker = true
                            } label: {
                                Label(store.backgroundPreset.shortTitle, systemImage: "paintbrush.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }

                        if store.dashboards.count > 1, store.dashboardRenderStyle != .tvCurated {
                            Menu {
                                ForEach(store.dashboards) { dashboard in
                                    Button {
                                        Task { await store.selectDashboard(dashboard) }
                                    } label: {
                                        Label(
                                            dashboard.title,
                                            systemImage: HAIconResolver.symbolName(forRawIcon: dashboard.icon)
                                        )
                                    }
                                }
                            } label: {
                                Label(store.selectedDashboard.title, systemImage: "rectangle.stack.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Primary Lovelace View Tabs (excludes `subview: true` views just like HA!)
                    if store.dashboardRenderStyle != .tvCurated,
                       !store.isShowingSubview,
                       let primaryViews = store.lovelaceConfig?.primaryViews,
                       primaryViews.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(primaryViews, id: \.view.id) { entry in
                                    let isSelected = entry.index == store.selectedViewIndex
                                    let labelText = viewTabLabel(for: entry.view)
                                    Button {
                                        store.selectPrimaryView(index: entry.index)
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(
                                                systemName: HAIconResolver.symbolName(
                                                    forRawIcon: entry.view.icon,
                                                    fallback: "square.grid.2x2"
                                                )
                                            )
                                            .font(.system(size: 14, weight: .semibold))

                                            if !labelText.isEmpty {
                                                Text(labelText)
                                            }
                                        }
                                    }
                                    .buttonStyle(HAPillButtonStyle(isSelected: isSelected, tint: .haPrimary))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .focusSection()
                    }

                    // Active Content
                    if store.dashboardRenderStyle == .tvCurated {
                        TVSmartHomeView(store: store)
                    } else if store.isLoadingDashboard {
                        HStack(spacing: 12) {
                            ProgressView()
                                .tint(.haAccent)
                            Text("Loading Lovelace dashboard…")
                                .font(HATypography.bodyMedium)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 260)
                    } else if let view = store.currentLovelaceView, view.hasContent {
                        LovelaceViewCanvas(viewConfig: view, store: store)
                    } else {
                        TVSmartHomeView(store: store)
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .onExitCommand {
                if store.isShowingSubview {
                    store.navigateBackFromSubview()
                }
            }
            .fullScreenCover(isPresented: $isShowingThemePicker) {
                ThemePickerSheetView(store: store)
            }
        }
    }

    private var headerTitle: String {
        if store.dashboardRenderStyle == .tvCurated {
            return store.instanceConfig?.locationName ?? "Smart Home"
        }
        if store.isShowingSubview, let viewTitle = store.currentLovelaceView?.title, !viewTitle.isEmpty {
            return viewTitle
        }
        return store.selectedDashboard.title
    }

    private func viewTabLabel(for view: LovelaceViewConfig) -> String {
        if !view.title.hasPrefix("View ") {
            return view.title
        }
        if let path = view.path, !path.isEmpty {
            return path.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized
        }
        return view.icon != nil ? "" : view.title
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        DashboardsTabView(store: AppStore())
    }
}
