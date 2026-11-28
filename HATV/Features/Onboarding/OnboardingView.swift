import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// tvOS 26 onboarding flow combining Bonjour local server discovery, iPhone QR handoff pairing,
/// and manual URL/token fallback.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var store: AppStore
    let existingProfiles: [ServerProfile]

    @State private var discovery = BonjourDiscoveryService()
    @State private var pairingServer = LocalPairingServer()
    @State private var selectedDiscoveredServer: DiscoveredServer?
    @State private var isShowingManualSheet = false
    @State private var isConnecting = false

    var body: some View {
        HStack(alignment: .top, spacing: 56) {
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 18) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(.haAccent)
                        .symbolRenderingMode(.hierarchical)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Home Assistant")
                            .font(.largeTitle.weight(.bold))
                        Text("for Apple TV")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Control dashboards, rooms, live cameras, and Assist from your living room.")
                    .font(.headline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 640, alignment: .leading)

                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Text("Discovered on Your Network")
                            .font(.title3.weight(.bold))
                        if discovery.isSearching {
                            ProgressView()
                                .scaleEffect(0.75)
                        }
                    }

                    if discovery.discoveredServers.isEmpty {
                        HATVGlassPanel {
                            HStack(spacing: 16) {
                                Image(systemName: "bonjour")
                                    .font(.title2)
                                    .foregroundStyle(.haAccent)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Searching for Home Assistant…")
                                        .font(.headline)
                                    Text("Make sure Apple TV and Home Assistant are on the same network, or use Manual Setup.")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    } else {
                        VStack(spacing: 14) {
                            ForEach(discovery.discoveredServers) { server in
                                Button {
                                    selectedDiscoveredServer = server
                                    pairingServer.start(prefilledServerURL: server.baseURL)
                                } label: {
                                    HStack(spacing: 16) {
                                        Image(systemName: "server.rack")
                                            .font(.title2)
                                            .foregroundStyle(.haAccent)

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(server.name)
                                                .font(.headline.weight(.semibold))
                                            Text(server.baseURL.absoluteString)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        if let version = server.version {
                                            HATVStatusPill(title: "HA \(version)", symbolName: "checkmark.circle.fill", tint: .haSuccess)
                                        }

                                        if selectedDiscoveredServer?.id == server.id {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.haAccent)
                                        }
                                    }
                                    .padding(20)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.card)
                            }
                        }
                    }
                }

                Spacer()

                HStack(spacing: 20) {
                    Button {
                        isShowingManualSheet = true
                    } label: {
                        Label("Manual Setup", systemImage: "keyboard")
                    }
                    .buttonStyle(.glass)

                    Button {
                        discovery.start()
                    } label: {
                        Label("Rescan Network", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PairingQRCardView(
                pairingServer: pairingServer,
                selectedServer: selectedDiscoveredServer,
                isConnecting: isConnecting
            )
            .frame(width: 580)
        }
        .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
        .padding(.vertical, HATVMetrics.screenVerticalPadding)
        .onAppear {
            discovery.start()
            pairingServer.onCredentialsReceived = { credentials in
                Task {
                    await connectWithCredentials(credentials)
                }
            }
            pairingServer.start(prefilledServerURL: selectedDiscoveredServer?.baseURL)
        }
        .onDisappear {
            discovery.stop()
            pairingServer.stop()
        }
        .sheet(isPresented: $isShowingManualSheet) {
            ManualConnectionSheet(
                store: store,
                existingProfiles: existingProfiles,
                prefilledServer: selectedDiscoveredServer
            )
        }
    }

    private func connectWithCredentials(_ credentials: PairedCredentials) async {
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await store.addAndConnectServer(
                credentials: credentials,
                existingProfiles: existingProfiles,
                modelContext: modelContext
            )
            pairingServer.stop()
        } catch {
            store.alertMessage = error.localizedDescription
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        OnboardingView(store: AppStore(), existingProfiles: [])
    }
    .modelContainer(for: ServerProfile.self, inMemory: true)
}
