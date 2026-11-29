import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Full-screen centered Home Assistant manual connection dialog for entering local/remote URLs and access tokens.
struct ManualConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var store: AppStore
    let existingProfiles: [ServerProfile]
    let prefilledServer: DiscoveredServer?

    @State private var serverName = "Home Assistant"
    @State private var localURLString = ""
    @State private var remoteURLString = ""
    @State private var accessToken = ""
    @State private var probeResult: HAInstanceConfig?
    @State private var errorMessage: String?
    @State private var isBusy = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 28) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Add Home Assistant Server")
                                .font(HATypography.dialogTitle)
                            Text("Enter your Home Assistant URL and Long-Lived Access Token.")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Server Name", text: $serverName)
                            .font(HATypography.body)
                        TextField("Local URL (e.g. https://ha.example.com or http://homeassistant.local:8123)", text: $localURLString)
                            .font(HATypography.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Remote URL (Optional)", text: $remoteURLString)
                            .font(HATypography.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField("Long-Lived Access Token", text: $accessToken)
                            .font(HATypography.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if let probeResult {
                        Label(
                            "\(probeResult.locationName) · Home Assistant \(probeResult.version)",
                            systemImage: "checkmark.seal.fill"
                        )
                        .font(HATypography.callout)
                        .foregroundStyle(.haSuccess)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(HATypography.caption)
                            .foregroundStyle(.haError)
                    }

                    HStack(spacing: 12) {
                        Button("Test Connection") {
                            Task { await testConnection() }
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .disabled(isBusy || localURLString.isEmpty || accessToken.isEmpty)

                        Button(isBusy ? "Connecting…" : "Connect") {
                            Task { await connect() }
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        .disabled(isBusy || localURLString.isEmpty || accessToken.isEmpty)

                        Spacer()
                    }
                }
            }
            .frame(maxWidth: 880)
            .padding(40)
        }
        .onAppear {
            if let prefilledServer {
                serverName = prefilledServer.name
                localURLString = prefilledServer.baseURL.absoluteString
            }
        }
        .onExitCommand {
            dismiss()
        }
    }

    private func testConnection() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            probeResult = try await store.probeServer(
                urlString: localURLString,
                token: accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if let name = probeResult?.locationName, !name.isEmpty, serverName == "Home Assistant" {
                serverName = name
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func connect() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        guard let baseURL = HAURLNormalizer.normalize(localURLString) else {
            errorMessage = "Please enter a valid Home Assistant URL."
            return
        }

        let remoteURL = remoteURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : HAURLNormalizer.normalize(remoteURLString)

        let credentials = PairedCredentials(
            serverName: serverName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Home Assistant" : serverName,
            baseURL: baseURL,
            remoteURL: remoteURL,
            accessToken: accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        do {
            try await store.addAndConnectServer(
                credentials: credentials,
                existingProfiles: existingProfiles,
                modelContext: modelContext
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ManualConnectionSheet(
        store: AppStore(),
        existingProfiles: [],
        prefilledServer: nil
    )
    .modelContainer(for: ServerProfile.self, inMemory: true)
}
