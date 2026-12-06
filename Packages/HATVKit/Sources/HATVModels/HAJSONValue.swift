#if canImport(Darwin)
import CoreFoundation
#endif
import Foundation

/// A type-safe, Sendable representation of arbitrary JSON payloads returned by Home Assistant.
public enum HAJSONValue: Codable, Equatable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([HAJSONValue])
    case object([String: HAJSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let numberValue = try? container.decode(Double.self) {
            self = .number(numberValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let arrayValue = try? container.decode([HAJSONValue].self) {
            self = .array(arrayValue)
        } else if let objectValue = try? container.decode([String: HAJSONValue].self) {
            self = .object(objectValue)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }

    public init(any value: Any?) {
        switch value {
        case nil, is NSNull:
            self = .null
        case let value as HAJSONValue:
            self = value
        case let value as Bool:
            self = .bool(value)
        case let value as NSNumber:
            #if canImport(Darwin)
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                self = .bool(value.boolValue)
            } else {
                self = .number(value.doubleValue)
            }
            #else
            let objcType = String(cString: value.objCType)
            if objcType == "B" || objcType == "c" {
                self = .bool(value.boolValue)
            } else {
                self = .number(value.doubleValue)
            }
            #endif
        case let value as Int:
            self = .number(Double(value))
        case let value as Double:
            self = .number(value)
        case let value as String:
            self = .string(value)
        case let value as [Any]:
            self = .array(value.map { HAJSONValue(any: $0) })
        case let value as [String: Any]:
            self = .object(value.mapValues { HAJSONValue(any: $0) })
        default:
            self = .string(String(describing: value!))
        }
    }

    public var foundationValue: Any {
        switch self {
        case .string(let value): return value
        case .number(let value): return value
        case .bool(let value): return value
        case .array(let value): return value.map(\.foundationValue)
        case .object(let value): return value.mapValues(\.foundationValue)
        case .null: return NSNull()
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    public var intValue: Int? {
        guard let doubleValue else { return nil }
        return Int(doubleValue.rounded())
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [HAJSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: HAJSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}

public typealias HAJSONObject = [String: HAJSONValue]
