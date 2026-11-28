import HATVDesignSystem
import HATVModels
import SwiftUI

/// tvOS Lock control panel with explicit confirmation before unlocking.
struct LockControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore
    @State private var confirmUnlock = false

    var body: some View {
        let isLocked = entity.state.lowercased() == "locked"

        HATVGlassPanel(tint: isLocked ? .haSuccess : .haWarning) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isLocked ? "Locked" : "Unlocked")
                        .font(.title3.weight(.bold))
                    Text("Confirm before unlocking doors from Apple TV.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isLocked {
                    Button {
                        confirmUnlock = true
                    } label: {
                        Label("Unlock", systemImage: "lock.open.fill")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.haWarning)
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
                    .buttonStyle(.glassProminent)
                    .tint(.haSuccess)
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
            .padding(40)
    }
}
