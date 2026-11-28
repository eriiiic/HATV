import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Manual Home Assistant server connection form for entering local/remote URLs and access tokens.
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
        NavigationStack {
            Form {
                Section("Server Details") {
                    TextField("Server Name", text: $serverName)
                    TextField("Local URL (e.g. http://homeassistant.local:8123)", text: $localURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Remote URL (Optional)", text: $remoteURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Authentication") {
                    SecureField("Long-Lived Access Token", text: $accessToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                if let probeResult {
                    Section("Connection Verified") {
                        Label(
                            "\(probeResult.locationName) · Home Assistant \(probeResult.version)",
                            systemImage: "checkmark.seal.fill"
                        )
                        .foregroundStyle(.haSuccess)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.haError)
                    }
                }

                Section {
                    HStack(spacing: 20) {
                        Button("Test Connection") {
                            Task { await testConnection() }
                        }
                        .buttonStyle(.glass)
                        .disabled(isBusy || localURLString.isEmpty || accessToken.isEmpty)

                        Button(isBusy ? "Connecting…" : "Connect") {
                            Task { await connect() }
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.haPrimary)
                        .disabled(isBusy || localURLString.isEmpty || accessToken.isEmpty)
                    }
                }
            }
            .navigationTitle("Add Home Assistant Server")
            .onAppear {
                if let prefilledServer {
                    serverName = prefilledServer.name
                    localURLString = prefilledServer.baseURL.absoluteString
                }
            }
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
