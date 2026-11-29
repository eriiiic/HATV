import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Lock More-Info panel with confirmation before unlocking.
struct LockControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore
    @State private var confirmUnlock = false

    var body: some View {
        let isLocked = entity.state.lowercased() == "locked"

        HACardSurface(cornerRadius: 14, padding: 18) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isLocked ? "Door is Locked" : "Door is Unlocked")
                        .font(HATypography.cardTitle)
                    Text("Confirm before unlocking from Apple TV.")
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isLocked {
                    Button {
                        confirmUnlock = true
                    } label: {
                        Label("Unlock", systemImage: "lock.open.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haWarning))
                    .confirmationDialog(
                        "Unlock \(entity.friendlyName)?",
                        isPresented: $confirmUnlock,
                        titleVisibility: .visible
                    ) {
                        Button("Unlock", role: .destructive) {
                            Task {
                                await store.callService(domain: "lock", service: "unlock", entityIDs: [entity.entityID])
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    }
                } else {
                    Button {
                        Task {
                            await store.callService(domain: "lock", service: "lock", entityIDs: [entity.entityID])
                        }
                    } label: {
                        Label("Lock", systemImage: "lock.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haSuccess))
                }
            }
        }
        .focusSection()
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LockControlView(entity: HAEntitySnapshot(entityID: "lock.front_door", state: "locked"), store: AppStore())
            .padding(32)
    }
}
