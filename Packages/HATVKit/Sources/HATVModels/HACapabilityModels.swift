import Foundation

public struct HAHistoryPoint: Identifiable, Equatable, Hashable, Sendable {
    public let timestamp: Date
    public let value: Double

    public var id: Date { timestamp }

    public init(timestamp: Date, value: Double) {
        self.timestamp = timestamp
        self.value = value
    }
}

public struct HAWeatherForecastEntry: Identifiable, Equatable, Hashable, Sendable {
    public let datetime: Date
    public let condition: String?
    public let temperature: Double?
    public let lowTemperature: Double?
    public let precipitationProbability: Int?

    public var id: Date { datetime }

    public init(
        datetime: Date,
        condition: String? = nil,
        temperature: Double? = nil,
        lowTemperature: Double? = nil,
        precipitationProbability: Int? = nil
    ) {
        self.datetime = datetime
        self.condition = condition
        self.temperature = temperature
        self.lowTemperature = lowTemperature
        self.precipitationProbability = precipitationProbability
    }
}

public struct HAAssistPipeline: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let language: String
    public let isPreferred: Bool

    public init(id: String, name: String, language: String, isPreferred: Bool = false) {
        self.id = id
        self.name = name
        self.language = language
        self.isPreferred = isPreferred
    }
}

public struct HAAssistMessage: Identifiable, Equatable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user
        case assistant
        case error
    }

    public let id: UUID
    public let role: Role
    public let text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), role: Role, text: String, timestamp: Date = .now) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

public struct DiscoveredServer: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let baseURL: URL
    public let version: String?
    public let uuid: String?

    public init(id: String, name: String, baseURL: URL, version: String? = nil, uuid: String? = nil) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.version = version
        self.uuid = uuid
    }
}

public struct PairedCredentials: Equatable, Sendable {
    public let serverName: String
    public let baseURL: URL
    public let remoteURL: URL?
    public let accessToken: String

    public init(serverName: String, baseURL: URL, remoteURL: URL? = nil, accessToken: String) {
        self.serverName = serverName
        self.baseURL = baseURL
        self.remoteURL = remoteURL
        self.accessToken = accessToken
    }
}
