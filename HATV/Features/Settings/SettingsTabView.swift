import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Multi-server Settings & Diagnostics tab modeled after Home Assistant iOS Settings.
struct SettingsTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var store: AppStore
    let serverProfiles: [ServerProfile]

    @State private var isAddingServer = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                    HStack {
                        Text("Settings")
                            .font(.largeTitle.weight(.bold))
                        Spacer()
                        Button {
                            isAddingServer = true
                        } label: {
                            Label("Add Server", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.haPrimary)
                    }
                    .focusSection()

                    // Connection Diagnostics Card
                    HATVGlassPanel(tint: store.connectionStatus.isConnected ? .haSuccess : .haWarning) {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack {
                                Label("Connection Health", systemImage: "antenna.radiowaves.left.and.right")
                                    .font(.title3.weight(.bold))
                                Spacer()
                                HATVStatusPill(
                                    title: store.connectionStatus.label,
                                    symbolName: store.connectionStatus.isConnected ? "checkmark.circle.fill" : "exclamationmark.circle.fill",
                                    tint: store.connectionStatus.isConnected ? .haSuccess : .haWarning
                                )
                            }

                            HStack(spacing: 40) {
                                diagnosticMetric(title: "Home Assistant", value: store.instanceConfig?.version ?? "—")
                                diagnosticMetric(title: "Time Zone", value: store.instanceConfig?.timeZone ?? "—")
                                diagnosticMetric(title: "Entities", value: "\(store.entities.count)")
                                diagnosticMetric(title: "Areas", value: "\(store.areas.count)")
                                diagnosticMetric(title: "Cameras", value: "\(store.allCameras.count)")
                                Spacer()
                                Button {
                                    store.reconnect()
                                } label: {
                                    Label("Reconnect", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                    .focusSection()

                    // Saved Servers List
                    VStack(alignment: .leading, spacing: 20) {
                        HATVSectionHeader(
                            title: "Home Assistant Servers",
                            subtitle: "\(serverProfiles.count)",
                            symbolName: "server.rack"
                        )

                        ForEach(serverProfiles) { profile in
                            let isCurrent = store.activeServer?.id == profile.id
                            HATVGlassPanel(tint: isCurrent ? .haAccent : nil) {
                                HStack(spacing: 20) {
                                    Image(systemName: isCurrent ? "checkmark.circle.fill" : "server.rack")
                                        .font(.title2)
                                        .foregroundStyle(isCurrent ? .haAccent : .secondary)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(profile.name)
                                            .font(.headline.weight(.bold))
                                        Text(profile.localURLString)
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                        if let remote = profile.remoteURLString, !remote.isEmpty {
                                            Text("Remote: \(remote)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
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
                                        .buttonStyle(.glassProminent)
                                        .tint(.haPrimary)
                                    }

                                    Button(role: .destructive) {
                                        Task {
                                            await store.removeServer(
                                                profile,
                                                remainingProfiles: serverProfiles,
                                                modelContext: modelContext
                                            )
                                        }
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                    .buttonStyle(.glass)
                                }
                            }
                        }
                    }
                    .focusSection()

                    // About Section
                    HATVGlassPanel {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("HATV · Home Assistant Companion for Apple TV")
                                    .font(.headline)
                                Text("Powered by official home-assistant/HAKit, SwiftUI, SwiftData, and tvOS 26 Liquid Glass.")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
                .padding(.vertical, HATVMetrics.screenVerticalPadding)
            }
            .sheet(isPresented: $isAddingServer) {
                ManualConnectionSheet(
                    store: store,
                    existingProfiles: serverProfiles,
                    prefilledServer: nil
                )
            }
        }
    }

    private func diagnosticMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.bold))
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
