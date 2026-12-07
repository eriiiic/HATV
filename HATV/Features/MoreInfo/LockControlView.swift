import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Lock More-Info panel with confirmation before unlocking.
struct LockControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let rawState = entity.state.lowercased()
        let isLocked = rawState == "locked"
        let isJammed = rawState == "jammed"
        let isTransitioning = rawState == "locking" || rawState == "unlocking" || rawState == "opening"
        let supportsOpenLatch = ((entity.attributes["supported_features"]?.intValue ?? 0) & 1) != 0

        let statusTitle: String = switch rawState {
        case "locked": "Door is Locked"
        case "unlocked": "Door is Unlocked"
        case "jammed": "Lock Jammed — Check Mechanism"
        case "locking": "Locking…"
        case "unlocking": "Unlocking…"
        case "open", "opening": "Latch Open"
        default: entity.isUnavailable ? "Lock Unavailable" : entity.formattedState
        }

        HACardSurface(tint: isJammed ? .haError : nil, cornerRadius: 14, padding: 18) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(statusTitle)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(isJammed ? Color.haError : Color.primary)
                    Text("Security actions require confirmation on Apple TV.")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                }

                Spacer()

                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        if supportsOpenLatch && !entity.isUnavailable {
                            Button {
                                store.requestConfirmation(
                                    title: "Open Latch on \(entity.friendlyName)?",
                                    message: "This unlatches the door immediately.",
                                    confirmTitle: "Open Latch",
                                    isDestructive: true
                                ) {
                                    await store.callService(domain: "lock", service: "open", entityIDs: [entity.entityID])
                                }
                            } label: {
                                Label("Open Latch", systemImage: "door.left.hand.open")
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(tint: .haWarning, minHeight: 64))
                            .disabled(isTransitioning)
                        }

                        if isLocked {
                            Button {
                                store.requestConfirmation(
                                    title: "Unlock \(entity.friendlyName)?",
                                    message: "Confirm unlocking \(entity.friendlyName) from Apple TV.",
                                    confirmTitle: "Unlock",
                                    isDestructive: true
                                ) {
                                    await store.callService(domain: "lock", service: "unlock", entityIDs: [entity.entityID])
                                }
                            } label: {
                                Label("Unlock", systemImage: "lock.open.fill")
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haWarning, minHeight: 68))
                            .disabled(isTransitioning || entity.isUnavailable)
                        } else {
                            Button {
                                Task {
                                    await store.callService(domain: "lock", service: "lock", entityIDs: [entity.entityID])
                                }
                            } label: {
                                Label("Lock", systemImage: "lock.fill")
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haSuccess, minHeight: 68))
                            .disabled(isTransitioning || entity.isUnavailable)
                        }
                    }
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
