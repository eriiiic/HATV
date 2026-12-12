import Foundation
import HATVModels
import HATVNetworking
import UIKit

extension AppStore {
    // MARK: - Apple TV as a Home Assistant Device (`mobile_app`)

    static let mobileAppWebhookKeyPrefix = "hatv.mobileapp.webhook."
    private static let mobileAppDeviceIDKey = "hatv.mobileapp.deviceID"

    var isRegisteredAsMobileApp: Bool { mobileAppWebhookID != nil }

    /// Stable per-install ID so re-registering updates the same device in Home Assistant.
    private var mobileAppDeviceID: String {
        if let existing = defaults.string(forKey: Self.mobileAppDeviceIDKey) { return existing }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: Self.mobileAppDeviceIDKey)
        return fresh
    }

    /// Registers this Apple TV with the active server. Automations can then call
    /// `notify.mobile_app_<name>` to show a banner on the TV, and read the TV's sensors.
    func registerAsHomeAssistantDevice() async {
        guard let serverID = activeServer?.id, !isDemoMode else { return }
        isRegisteringMobileApp = true
        defer { isRegisteringMobileApp = false }

        let info = Bundle.main.infoDictionary
        let registration = HAMobileAppRegistration(
            deviceID: mobileAppDeviceID,
            appID: Bundle.main.bundleIdentifier ?? "app.delattre.me.HATV",
            appName: "HATV",
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "1.0",
            deviceName: UIDevice.current.name,
            osVersion: UIDevice.current.systemVersion
        )
        do {
            let webhookID = try await session.registerMobileAppDevice(registration)
            mobileAppWebhookID = webhookID
            defaults.set(webhookID, forKey: Self.mobileAppWebhookKeyPrefix + serverID)
            lastReportedMobileAppSensors = [:]
            for sensor in currentMobileAppSensors() {
                try? await session.sendMobileAppWebhook(webhookID: webhookID, type: "register_sensor", data: sensor.registerPayload)
                lastReportedMobileAppSensors[sensor.uniqueID] = sensor.state
            }
            startMobileAppPushChannelIfRegistered()
        } catch {
            alertMessage = "Couldn't add this Apple TV to Home Assistant: \(error.localizedDescription) Check that the Mobile App integration is enabled (it is by default)."
        }
    }

    /// Forgets the registration on this Apple TV. The device stays in Home Assistant until removed there.
    func forgetHomeAssistantDeviceRegistration() {
        stopMobileAppPushChannel()
        mobileAppWebhookID = nil
        lastReportedMobileAppSensors = [:]
        if let serverID = activeServer?.id {
            defaults.removeObject(forKey: Self.mobileAppWebhookKeyPrefix + serverID)
        }
    }

    func startMobileAppPushChannelIfRegistered() {
        guard mobileAppPushCancel == nil, let webhookID = mobileAppWebhookID else { return }
        mobileAppPushCancel = session.subscribeMobileAppPushChannel(webhookID: webhookID) { [weak self] notification in
            Task { @MainActor in
                self?.showDeviceNotification(notification)
            }
        }
    }

    func stopMobileAppPushChannel() {
        mobileAppPushCancel?()
        mobileAppPushCancel = nil
        activeDeviceNotification = nil
    }

    private func showDeviceNotification(_ notification: HAMobileAppNotification) {
        activeDeviceNotification = notification
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if self?.activeDeviceNotification?.id == notification.id {
                self?.activeDeviceNotification = nil
            }
        }
    }

    // MARK: Sensors

    private func currentMobileAppSensors() -> [HAMobileAppSensor] {
        [
            HAMobileAppSensor(
                uniqueID: "hatv_current_screen",
                name: "Current Screen",
                icon: "mdi:television-guide",
                state: activeOverlay == .ambientDisplay ? "Ambient" : selectedTab.title
            ),
            HAMobileAppSensor(
                uniqueID: "hatv_dashboard",
                name: "Dashboard",
                icon: "mdi:view-dashboard",
                state: selectedDashboard.title
            ),
        ]
    }

    /// Reports changed sensor states, at most every few seconds, so tab hopping doesn't flood Home Assistant.
    func scheduleMobileAppSensorUpdate() {
        guard isRegisteredAsMobileApp, mobileAppSensorTask == nil else { return }
        mobileAppSensorTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self else { return }
            self.mobileAppSensorTask = nil
            guard let webhookID = self.mobileAppWebhookID else { return }
            let changed = self.currentMobileAppSensors().filter { self.lastReportedMobileAppSensors[$0.uniqueID] != $0.state }
            guard !changed.isEmpty else { return }
            do {
                try await self.session.sendMobileAppWebhook(
                    webhookID: webhookID,
                    type: "update_sensor_states",
                    data: changed.map(\.updatePayload)
                )
                for sensor in changed { self.lastReportedMobileAppSensors[sensor.uniqueID] = sensor.state }
            } catch {
                // Not reachable right now; the next change retries with the latest states.
            }
        }
    }
}
