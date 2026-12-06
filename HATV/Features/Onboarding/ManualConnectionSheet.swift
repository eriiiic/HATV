import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftData
import SwiftUI

/// Full-screen centered Home Assistant manual connection dialog for adding or editing local/remote URLs and access tokens.
struct ManualConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var store: AppStore
    let existingProfiles: [ServerProfile]
    let prefilledServer: DiscoveredServer?
    var editingProfile: ServerProfile? = nil

    @State private var serverName = "Home Assistant"
    @State private var localURLString = ""
    @State private var remoteURLString = ""
    @State private var accessToken = ""
    @State private var probeResult: HAInstanceConfig?
    @State private var errorMessage: String?
    @State private var isBusy = false

    private var isEditing: Bool { editingProfile != nil }

    private var canSubmit: Bool {
        let hasURL = !localURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasToken = isEditing || !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return !isBusy && hasURL && hasToken
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 28) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isEditing ? "Edit Home Assistant Server" : "Add Home Assistant Server")
                                .font(HATypography.dialogTitle)
                            Text(
                                isEditing
                                    ? "Update URLs or paste a new Long-Lived Access Token (leave token blank to keep existing)."
                                    : "Enter your Home Assistant URL and Long-Lived Access Token."
                            )
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("Close")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Server Name", text: $serverName)
                            .font(HATypography.body)
                        TextField("Local URL (e.g. https://ha.example.com or http://homeassistant.local:8123)", text: $localURLString)
                            .font(HATypography.body)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Remote URL (Optional)", text: $remoteURLString)
                            .font(HATypography.body)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField(
                            isEditing ? "New Long-Lived Access Token (Optional)" : "Long-Lived Access Token",
                            text: $accessToken
                        )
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
                        .foregroundStyle(Color.haSuccess)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.haError)
                    }

                    HStack(spacing: 12) {
                        if !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("Test Connection") {
                                Task { await testConnection() }
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .disabled(!canSubmit)
                        }

                        Button(isBusy ? "Saving…" : (isEditing ? "Save Changes" : "Connect")) {
                            Task { await connect() }
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        .disabled(!canSubmit)

                        Spacer()
                    }
                }
            }
            .frame(maxWidth: 880)
            .padding(40)
        }
        .onAppear {
            if let editingProfile {
                serverName = editingProfile.name
                localURLString = editingProfile.localURLString
                remoteURLString = editingProfile.remoteURLString ?? ""
            } else if let prefilledServer {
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
            errorMessage = "Please enter a valid Home Assistant Local URL."
            return
        }

        let trimmedRemote = remoteURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        let remoteURL: URL?
        if trimmedRemote.isEmpty {
            remoteURL = nil
        } else if let parsedRemote = HAURLNormalizer.normalize(trimmedRemote) {
            remoteURL = parsedRemote
        } else {
            errorMessage = "Remote URL is invalid. Leave it blank or enter a valid http/https URL."
            return
        }

        let cleanName = serverName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Home Assistant"
            : serverName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if let editingProfile {
                try await store.updateServerCredentials(
                    profile: editingProfile,
                    name: cleanName,
                    localURL: baseURL,
                    remoteURL: remoteURL,
                    newToken: trimmedToken.isEmpty ? nil : trimmedToken,
                    allProfiles: existingProfiles,
                    modelContext: modelContext
                )
            } else {
                let credentials = PairedCredentials(
                    serverName: cleanName,
                    baseURL: baseURL,
                    remoteURL: remoteURL,
                    accessToken: trimmedToken
                )
                try await store.addAndConnectServer(
                    credentials: credentials,
                    existingProfiles: existingProfiles,
                    modelContext: modelContext
                )
            }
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
