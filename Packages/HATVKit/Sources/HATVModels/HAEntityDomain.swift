import Foundation

/// Known Home Assistant entity domains, with an `.unknown` fallback per HA iOS conventions.
public enum HAEntityDomain: Hashable, Codable, Sendable {
    case alarmControlPanel
    case automation
    case binarySensor
    case button
    case calendar
    case camera
    case climate
    case counter
    case cover
    case date
    case deviceTracker
    case event
    case fan
    case humidifier
    case image
    case inputBoolean
    case inputButton
    case inputNumber
    case inputSelect
    case lawnMower
    case light
    case lock
    case mediaPlayer
    case number
    case person
    case plant
    case remote
    case scene
    case script
    case select
    case sensor
    case siren
    case sun
    case `switch`
    case text
    case time
    case timer
    case todo
    case update
    case vacuum
    case valve
    case waterHeater
    case weather
    case zone
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue.lowercased() {
        case "alarm_control_panel": self = .alarmControlPanel
        case "automation": self = .automation
        case "binary_sensor": self = .binarySensor
        case "button": self = .button
        case "calendar": self = .calendar
        case "camera": self = .camera
        case "climate": self = .climate
        case "counter": self = .counter
        case "cover": self = .cover
        case "date": self = .date
        case "device_tracker": self = .deviceTracker
        case "event": self = .event
        case "fan": self = .fan
        case "humidifier": self = .humidifier
        case "image": self = .image
        case "input_boolean": self = .inputBoolean
        case "input_button": self = .inputButton
        case "input_number": self = .inputNumber
        case "input_select": self = .inputSelect
        case "lawn_mower": self = .lawnMower
        case "light": self = .light
        case "lock": self = .lock
        case "media_player": self = .mediaPlayer
        case "number": self = .number
        case "person": self = .person
        case "plant": self = .plant
        case "remote": self = .remote
        case "scene": self = .scene
        case "script": self = .script
        case "select": self = .select
        case "sensor": self = .sensor
        case "siren": self = .siren
        case "sun": self = .sun
        case "switch": self = .switch
        case "text", "input_text": self = .text
        case "time", "input_datetime": self = .time
        case "timer": self = .timer
        case "todo": self = .todo
        case "update": self = .update
        case "vacuum": self = .vacuum
        case "valve": self = .valve
        case "water_heater": self = .waterHeater
        case "weather": self = .weather
        case "zone": self = .zone
        default: self = .unknown(rawValue.lowercased())
        }
    }

    public var rawValue: String {
        switch self {
        case .alarmControlPanel: return "alarm_control_panel"
        case .automation: return "automation"
        case .binarySensor: return "binary_sensor"
        case .button: return "button"
        case .calendar: return "calendar"
        case .camera: return "camera"
        case .climate: return "climate"
        case .counter: return "counter"
        case .cover: return "cover"
        case .date: return "date"
        case .deviceTracker: return "device_tracker"
        case .event: return "event"
        case .fan: return "fan"
        case .humidifier: return "humidifier"
        case .image: return "image"
        case .inputBoolean: return "input_boolean"
        case .inputButton: return "input_button"
        case .inputNumber: return "input_number"
        case .inputSelect: return "input_select"
        case .lawnMower: return "lawn_mower"
        case .light: return "light"
        case .lock: return "lock"
        case .mediaPlayer: return "media_player"
        case .number: return "number"
        case .person: return "person"
        case .plant: return "plant"
        case .remote: return "remote"
        case .scene: return "scene"
        case .script: return "script"
        case .select: return "select"
        case .sensor: return "sensor"
        case .siren: return "siren"
        case .sun: return "sun"
        case .switch: return "switch"
        case .text: return "text"
        case .time: return "time"
        case .timer: return "timer"
        case .todo: return "todo"
        case .update: return "update"
        case .vacuum: return "vacuum"
        case .valve: return "valve"
        case .waterHeater: return "water_heater"
        case .weather: return "weather"
        case .zone: return "zone"
        case .unknown(let value): return value
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var displayGroupTitle: String {
        switch self {
        case .light: return "Lights"
        case .climate, .waterHeater, .humidifier: return "Climate"
        case .mediaPlayer, .remote: return "Media"
        case .camera, .image: return "Cameras"
        case .cover, .valve: return "Covers & Valves"
        case .lock, .alarmControlPanel, .siren: return "Security"
        case .switch, .inputBoolean, .fan: return "Switches & Fans"
        case .scene, .script, .button, .inputButton: return "Scenes & Actions"
        case .weather: return "Weather"
        case .sensor, .binarySensor, .plant, .event: return "Sensors"
        case .person, .deviceTracker: return "People"
        case .vacuum, .lawnMower: return "Vacuums & Mowers"
        case .automation: return "Automations"
        case .calendar, .todo, .timer, .date, .time: return "Schedule"
        case .number, .inputNumber, .select, .inputSelect, .counter, .text: return "Controls"
        case .sun, .update, .zone, .unknown: return "Other"
        }
    }

    public var isToggleable: Bool {
        switch self {
        case .light, .switch, .fan, .inputBoolean, .humidifier, .automation, .remote, .vacuum, .waterHeater, .siren:
            return true
        default:
            return false
        }
    }

    public var isActionable: Bool {
        switch self {
        case .light, .switch, .fan, .inputBoolean, .scene, .script, .button, .inputButton,
             .cover, .valve, .lock, .siren, .mediaPlayer, .climate, .alarmControlPanel, .vacuum, .lawnMower, .camera:
            return true
        default:
            return false
        }
    }
}
