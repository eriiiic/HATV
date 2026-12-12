import Foundation

/// Payload for `POST /api/mobile_app/registrations`, describing this Apple TV to Home Assistant.
public struct HAMobileAppRegistration: Sendable, Equatable {
    public let deviceID: String
    public let appID: String
    public let appName: String
    public let appVersion: String
    public let deviceName: String
    public let osVersion: String

    public init(deviceID: String, appID: String, appName: String, appVersion: String, deviceName: String, osVersion: String) {
        self.deviceID = deviceID
        self.appID = appID
        self.appName = appName
        self.appVersion = appVersion
        self.deviceName = deviceName
        self.osVersion = osVersion
    }

    public var payload: [String: Any] {
        [
            "device_id": deviceID,
            "app_id": appID,
            "app_name": appName,
            "app_version": appVersion,
            "device_name": deviceName,
            "manufacturer": "Apple",
            "model": "Apple TV",
            "os_name": "tvOS",
            "os_version": osVersion,
            "supports_encryption": false,
            // Asks Home Assistant to deliver notify.mobile_app_* over the WebSocket push channel.
            "app_data": ["push_websocket_channel": true],
        ]
    }
}

/// A notification sent from Home Assistant (`notify.mobile_app_<device>`) to this Apple TV.
public struct HAMobileAppNotification: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let title: String?
    public let message: String

    public init(id: UUID = UUID(), title: String?, message: String) {
        self.id = id
        self.title = title
        self.message = message
    }
}

/// A sensor this Apple TV reports to Home Assistant through the mobile_app webhook.
public struct HAMobileAppSensor: Sendable, Equatable {
    public let uniqueID: String
    public let name: String
    public let icon: String
    public let state: String

    public init(uniqueID: String, name: String, icon: String, state: String) {
        self.uniqueID = uniqueID
        self.name = name
        self.icon = icon
        self.state = state
    }

    public var registerPayload: [String: Any] {
        ["unique_id": uniqueID, "name": name, "icon": icon, "state": state, "type": "sensor"]
    }

    public var updatePayload: [String: Any] {
        ["unique_id": uniqueID, "icon": icon, "state": state, "type": "sensor"]
    }
}
