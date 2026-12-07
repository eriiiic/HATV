import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// tvOS 26 onboarding flow combining Bonjour local server discovery, iPhone QR handoff pairing,
/// and manual URL/token setup.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var store: AppStore
    let existingProfiles: [ServerProfile]
    var onClose: (() -> Void)? = nil

    @State private var discovery = BonjourDiscoveryService()
    @State private var pairingServer = LocalPairingServer()
    @State private var selectedDiscoveredServer: DiscoveredServer?
    @State private var isShowingManualSheet = false
    @State private var isConnecting = false
    @State private var pairingError: String?

    var body: some View {
        HStack(alignment: .top, spacing: 48) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 16) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(Color.haAccent)
                        .symbolRenderingMode(.hierarchical)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Home Assistant")
                            .font(HATypography.pageTitle)
                        Text("for Apple TV")
                            .font(HATypography.sectionSubtitle)
                            .foregroundStyle(Color.secondary)
                    }
                }

                Text("Control Lovelace dashboards, rooms, live multi-camera mosaics, and Assist from your living room.")
                    .font(HATypography.body)
                    .foregroundStyle(Color.secondary)
                    .frame(maxWidth: 640, alignment: .leading)

                if let pairingError {
                    Label(pairingError, systemImage: "exclamationmark.triangle.fill")
                        .font(HATypography.captionBold)
                        .foregroundStyle(Color.haError)
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text("Discovered on Your Network")
                            .font(HATypography.sectionTitle)
                        if discovery.isSearching {
                            ProgressView()
                                .scaleEffect(0.75)
                        }
                    }

                    if discovery.discoveredServers.isEmpty {
                        HACardSurface {
                            HStack(spacing: 14) {
                                Image(systemName: "bonjour")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(Color.haAccent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Searching for Home Assistant…")
                                        .font(HATypography.cardTitle)
                                    Text("Make sure Apple TV and Home Assistant are on the same network, or use Manual Setup.")
                                        .font(HATypography.caption)
                                        .foregroundStyle(Color.secondary)
                                }
                                Spacer()
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(discovery.discoveredServers) { server in
                                Button {
                                    selectedDiscoveredServer = server
                                    pairingServer.updatePrefilledServerURL(server.baseURL)
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: "server.rack")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundStyle(Color.haAccent)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(server.name)
                                                .font(HATypography.cardTitle)
                                            Text(server.baseURL.absoluteString)
                                                .font(HATypography.caption)
                                                .foregroundStyle(Color.secondary)
                                        }

                                        Spacer()

                                        if let version = server.version {
                                            HATVStatusPill(title: "HA \(version)", symbolName: "checkmark.circle.fill", tint: .haSuccess)
                                        }

                                        if selectedDiscoveredServer?.id == server.id {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundStyle(Color.haAccent)
                                        }
                                    }
                                    .padding(16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haAccent))
                            }
                        }
                    }
                }

                Spacer()

                HStack(spacing: 12) {
                    Button {
                        isShowingManualSheet = true
                    } label: {
                        Label("Manual Setup", systemImage: "keyboard")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                    Button {
                        discovery.start()
                    } label: {
                        Label("Rescan Network", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    if onClose == nil {
                        Button {
                            store.enterDemoMode()
                        } label: {
                            Label("Try Sample Home", systemImage: "sparkles")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haAccent))
                    }

                    if let onClose {
                        Button(action: onClose) {
                            Label("Close", systemImage: "xmark")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PairingQRCardView(
                pairingServer: pairingServer,
                selectedServer: selectedDiscoveredServer,
                isConnecting: isConnecting
            )
            .frame(width: 540)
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
        .fullScreenCover(isPresented: $isShowingManualSheet) {
            ManualConnectionSheet(
                store: store,
                existingProfiles: existingProfiles,
                prefilledServer: selectedDiscoveredServer
            )
            .preferredColorScheme(.dark)
        }
    }

    private func connectWithCredentials(_ credentials: PairedCredentials) async {
        isConnecting = true
        pairingError = nil
        defer { isConnecting = false }
        do {
            try await store.addAndConnectServer(
                credentials: credentials,
                existingProfiles: existingProfiles,
                modelContext: modelContext
            )
            pairingServer.stop()
        } catch {
            pairingError = error.localizedDescription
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
