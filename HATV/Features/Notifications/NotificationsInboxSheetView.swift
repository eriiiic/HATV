import HATVDesignSystem
import HATVModels
import SwiftUI

/// Home Assistant Notifications Inbox (`persistent_notification.*`) for Apple TV,
/// allowing users to read and dismiss HA alerts directly from the living room.
struct NotificationsInboxSheetView: View {
    @Bindable var store: AppStore

    var body: some View {
        let notifications = store.activeNotifications

        ZStack {
            Color.black.opacity(0.80)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 28) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(notifications.isEmpty ? Color.secondary : Color.haActiveAmber)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Notifications")
                                .font(HATypography.dialogTitle)
                            Text(notifications.isEmpty ? "All caught up" : "\(notifications.count) active Home Assistant alert\(notifications.count == 1 ? "" : "s")")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }

                        Spacer()

                        if !notifications.isEmpty {
                            Button {
                                Task { await store.dismissAllNotifications() }
                            } label: {
                                Label("Dismiss All", systemImage: "checkmark.circle.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(tint: .haWarning))
                        }

                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Label("Close", systemImage: "xmark")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    }
                    .focusSection()

                    if notifications.isEmpty {
                        HATVEmptyStateView(
                            symbolName: "bell.slash.fill",
                            title: "No Active Notifications",
                            message: "Persistent notifications from Home Assistant automations and integrations will appear here."
                        )
                    } else {
                        ScrollView {
                            VStack(spacing: 12) {
                                ForEach(notifications) { item in
                                    HACardSurface(cornerRadius: 16, padding: 18) {
                                        HStack(alignment: .top, spacing: 16) {
                                            VStack(alignment: .leading, spacing: 6) {
                                                HStack(spacing: 10) {
                                                    Text(item.title)
                                                        .font(HATypography.cardTitle)
                                                        .foregroundStyle(Color.primary)
                                                    if let created = item.createdAt {
                                                        Text(created, style: .relative)
                                                            .font(HATypography.overline)
                                                            .foregroundStyle(Color.secondary)
                                                    }
                                                }

                                                Text(item.message)
                                                    .font(HATypography.body)
                                                    .foregroundStyle(Color.secondary)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }

                                            Spacer(minLength: 12)

                                            Button {
                                                Task { await store.dismissNotification(notificationID: item.notificationID) }
                                            } label: {
                                                Label("Dismiss", systemImage: "xmark.circle")
                                            }
                                            .buttonStyle(HAPillButtonStyle(tint: .haError))
                                        }
                                    }
                                }
                            }
                        }
                        .focusSection()
                    }
                }
            }
            .frame(width: 1060, height: 760)
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }
}
