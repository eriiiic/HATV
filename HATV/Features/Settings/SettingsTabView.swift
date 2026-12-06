import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Multi-server Settings, Theme/Background customization, & Diagnostics tab modeled after Home Assistant iOS Settings.
struct SettingsTabView: View {
    @Environment(\.haTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Bindable var store: AppStore
    let serverProfiles: [ServerProfile]

    @State private var isAddingServerManually = false
    @State private var isPairingViaQR = false
    @State private var editingProfile: ServerProfile?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Settings")
                                .font(HATypography.pageTitle)
                            Text("Home Assistant servers, appearance themes, text size, dashboard layout mode, and diagnostics")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Button {
                            isPairingViaQR = true
                        } label: {
                            Label("Pair via iPhone QR", systemImage: "qrcode")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Button {
                            isAddingServerManually = true
                        } label: {
                            Label("Add Server", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    }
                    .padding(.top, 8)
                    .focusSection()

                    // Connection Diagnostics Card
                    HACardSurface(tint: store.connectionStatus.isConnected ? .haSuccess : .haWarning) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Label("Connection Health", systemImage: "antenna.radiowaves.left.and.right")
                                    .font(HATypography.cardTitle)
                                Spacer()
                                HATVStatusPill(
                                    title: store.connectionStatus.label,
                                    symbolName: store.connectionStatus.isConnected ? "checkmark.circle.fill" : "exclamationmark.circle.fill",
                                    tint: store.connectionStatus.isConnected ? .haSuccess : .haWarning
                                )
                            }

                            HStack(spacing: 26) {
                                diagnosticMetric(title: "HATV Build", value: appVersionLabel)
                                diagnosticMetric(title: "Home Assistant", value: store.instanceConfig?.version ?? "—")
                                diagnosticMetric(title: "Entities", value: "\(store.entities.count)")
                                diagnosticMetric(title: "Areas", value: "\(store.areas.count)")
                                diagnosticMetric(title: "Cameras", value: "\(store.allCameras.count)")
                                diagnosticMetric(title: "HA Themes", value: "\(store.themesCatalog.themes.count)")
                                Spacer()
                                Button {
                                    Task { await store.reloadMetadataAndClearCaches() }
                                } label: {
                                    Label("Reload Dashboards & Caches", systemImage: "arrow.triangle.2.circlepath")
                                }
                                .buttonStyle(HAPillButtonStyle())

                                Button {
                                    store.reconnect()
                                } label: {
                                    Label("Reconnect", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(HAPillButtonStyle())
                            }
                        }
                    }
                    .focusSection()

                    // Dashboard & Appearance Preferences
                    HACardSurface {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 20) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Dashboard Rendering Style")
                                        .font(HATypography.cardTitle)
                                    Text("HA Lovelace reproduces your Home Assistant layout faithfully; TV Smart Home shows curated room & control summaries.")
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                Spacer()
                                Button("HA Lovelace") {
                                    store.setDashboardRenderStyle(.haFaithful)
                                }
                                .buttonStyle(
                                    HAPillButtonStyle(
                                        isSelected: store.dashboardRenderStyle != .tvCurated,
                                        tint: .haPrimary
                                    )
                                )
                                Button("TV Smart Home") {
                                    store.setDashboardRenderStyle(.tvCurated)
                                }
                                .buttonStyle(
                                    HAPillButtonStyle(
                                        isSelected: store.dashboardRenderStyle == .tvCurated,
                                        tint: .haPrimary
                                    )
                                )
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack(spacing: 20) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Text Size")
                                        .font(HATypography.cardTitle)
                                    Text("Calibrated for 10-foot Apple TV viewing (\(store.textScalePreset.title)).")
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                Spacer()
                                HStack(spacing: 10) {
                                    ForEach(HATVTextScalePreset.allCases, id: \.self) { preset in
                                        Button(preset.shortTitle) {
                                            store.setTextScalePreset(preset)
                                        }
                                        .buttonStyle(
                                            HAPillButtonStyle(
                                                isSelected: store.textScalePreset == preset,
                                                tint: .haPrimary
                                            )
                                        )
                                    }
                                }
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack(spacing: 20) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Background & Color Theme")
                                        .font(HATypography.cardTitle)
                                    let activeThemeSummary = store.effectiveServerTheme.map { "HA Theme: \($0.name)" } ?? store.colorThemePreset.title
                                    let wallpaperSuffix = store.effectiveBackgroundImageSource != nil ? " · HA Wallpaper Active" : ""
                                    Text("\(store.backgroundPreset.title) · \(activeThemeSummary)\(wallpaperSuffix)")
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                Spacer()
                                Button {
                                    store.activeOverlay = .themePicker
                                } label: {
                                    Label("Customize Theme & Background", systemImage: "paintbrush.fill")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: true))
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack(spacing: 20) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Advanced Setup & Diagnostics")
                                        .font(HATypography.cardTitle)
                                    Text("Global pinned wallpaper, card glass opacity, camera streaming tuning, and live theme diagnostics.")
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                Spacer()
                                Button {
                                    store.activeOverlay = .advancedSetup
                                } label: {
                                    Label("Open Advanced Setup", systemImage: "slider.horizontal.3")
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                            }
                        }
                    }
                    .focusSection()

                    // Saved Servers List
                    VStack(alignment: .leading, spacing: 14) {
                        HATVSectionHeader(
                            title: "Home Assistant Servers",
                            subtitle: "\(serverProfiles.count)",
                            symbolName: "server.rack"
                        )

                        ForEach(serverProfiles) { profile in
                            let isCurrent = store.activeServer?.id == profile.id
                            HACardSurface(tint: isCurrent ? .haAccent : nil) {
                                HStack(spacing: 14) {
                                    Image(systemName: isCurrent ? "checkmark.circle.fill" : "server.rack")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(isCurrent ? Color.haAccent : Color.secondary)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(profile.name)
                                            .font(HATypography.cardTitle)
                                        Text(profile.localURLString)
                                            .font(HATypography.caption)
                                            .foregroundStyle(Color.secondary)
                                        if let remote = profile.remoteURLString, !remote.isEmpty {
                                            Text("Remote: \(remote)")
                                                .font(HATypography.overline)
                                                .foregroundStyle(Color.secondary)
                                        }
                                    }

                                    Spacer()

                                    if !isCurrent {
                                        Button("Switch") {
                                            Task {
                                                await store.activateServer(
                                                    profile,
                                                    in: serverProfiles,
                                                    modelContext: modelContext
                                                )
                                            }
                                        }
                                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                                    }

                                    Button {
                                        editingProfile = profile
                                    } label: {
                                        Label("Edit / Token", systemImage: "key.fill")
                                    }
                                    .buttonStyle(HAPillButtonStyle())

                                    Button(role: .destructive) {
                                        store.requestConfirmation(
                                            title: "Remove \(profile.name)?",
                                            message: "This deletes the saved Home Assistant server profile, stored Keychain token, and local preferences on this Apple TV.",
                                            confirmTitle: "Remove Server",
                                            isDestructive: true
                                        ) {
                                            await store.removeServer(
                                                profile,
                                                remainingProfiles: serverProfiles,
                                                modelContext: modelContext
                                            )
                                        }
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                    .buttonStyle(HAPillButtonStyle(tint: .haError))
                                }
                            }
                        }
                    }
                    .focusSection()

                    // About Section
                    HACardSurface {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("HATV · Home Assistant Companion for Apple TV")
                                    .font(HATypography.cardTitle)
                                Text("Powered by official home-assistant/HAKit, SwiftUI, SwiftData, and Home Assistant Design System.")
                                    .font(HATypography.caption)
                                    .foregroundStyle(Color.secondary)
                            }
                            Spacer()
                        }
                    }
                    .haFocusableReadingSurface()
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .background {
                HATVAppBackgroundView(store: store)
            }
            .fullScreenCover(isPresented: $isAddingServerManually) {
                ManualConnectionSheet(
                    store: store,
                    existingProfiles: serverProfiles,
                    prefilledServer: nil
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
            .fullScreenCover(item: $editingProfile) { profile in
                ManualConnectionSheet(
                    store: store,
                    existingProfiles: serverProfiles,
                    prefilledServer: nil,
                    editingProfile: profile
                )
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
            }
            .fullScreenCover(isPresented: $isPairingViaQR) {
                ZStack {
                    HATVAmbientBackground()
                    OnboardingView(
                        store: store,
                        existingProfiles: serverProfiles,
                        onClose: { isPairingViaQR = false }
                    )
                }
                .preferredColorScheme(.dark)
                .environment(\.haTheme, theme)
                .onExitCommand {
                    isPairingViaQR = false
                }
                .onChange(of: serverProfiles.count) { oldCount, newCount in
                    if newCount > oldCount {
                        isPairingViaQR = false
                    }
                }
            }
        }
    }

    private var appVersionLabel: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.3"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(short) (\(build))"
    }

    private func diagnosticMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(HATypography.overline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(HATypography.callout.monospacedDigit())
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        SettingsTabView(store: AppStore(), serverProfiles: [])
    }
    .modelContainer(for: ServerProfile.self, inMemory: true)
}
