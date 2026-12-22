import Foundation

/// A type-safe, lossless representation of any JSON value.
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            self = .double(doubleValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let arrayValue = try? container.decode([JSONValue].self) {
            self = .array(arrayValue)
        } else if let objectValue = try? container.decode([String: JSONValue].self) {
            self = .object(objectValue)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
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

    // MARK: - Typed Getters & Setters

    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    public var stringValue: String? {
        get {
            if case .string(let value) = self { return value }
            return nil
        }
        set {
            self = newValue.map(JSONValue.string) ?? .null
        }
    }

    public var intValue: Int? {
        get {
            switch self {
            case .int(let value):
                return value
            case .double(let value) where value.isFinite:
                return Int(value)
            default:
                return nil
            }
        }
        set {
            self = newValue.map(JSONValue.int) ?? .null
        }
    }

    public var int64Value: Int64? {
        get {
            switch self {
            case .int(let value):
                return Int64(value)
            case .double(let value) where value.isFinite:
                return Int64(value)
            default:
                return nil
            }
        }
        set {
            self = newValue.map { JSONValue.int(Int($0)) } ?? .null
        }
    }

    public var doubleValue: Double? {
        get {
            switch self {
            case .double(let value):
                return value
            case .int(let value):
                return Double(value)
            default:
                return nil
            }
        }
        set {
            self = newValue.map(JSONValue.double) ?? .null
        }
    }

    public var boolValue: Bool? {
        get {
            if case .bool(let value) = self { return value }
            return nil
        }
        set {
            self = newValue.map(JSONValue.bool) ?? .null
        }
    }

    public var arrayValue: [JSONValue]? {
        get {
            if case .array(let value) = self { return value }
            return nil
        }
        set {
            self = newValue.map(JSONValue.array) ?? .null
        }
    }

    public var objectValue: [String: JSONValue]? {
        get {
            if case .object(let value) = self { return value }
            return nil
        }
        set {
            self = newValue.map(JSONValue.object) ?? .null
        }
    }

    // MARK: - Subscripts

    public subscript(key: String) -> JSONValue? {
        get {
            guard case .object(let dictionary) = self else { return nil }
            return dictionary[key]
        }
        set {
            switch self {
            case .object(var dictionary):
                dictionary[key] = newValue
                self = .object(dictionary)
            case .null:
                if let newValue {
                    self = .object([key: newValue])
                }
            default:
                break
            }
        }
    }

    public subscript(index: Int) -> JSONValue? {
        get {
            guard case .array(let array) = self, array.indices.contains(index) else { return nil }
            return array[index]
        }
        set {
            guard case .array(var array) = self, array.indices.contains(index) else { return }
            if let newValue {
                array[index] = newValue
            } else {
                array.remove(at: index)
            }
            self = .array(array)
        }
    }

    // MARK: - Codable Conversion Helpers

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try JSONEncoder().encode(self)
        return try JSONDecoder().decode(type, from: data)
    }

    public static func from<T: Encodable>(_ value: T) throws -> JSONValue {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }
}

// MARK: - ExpressibleBy Conformances

extension JSONValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension JSONValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

extension JSONValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self = .double(value)
    }
}

extension JSONValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension JSONValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: JSONValue...) {
        self = .array(elements)
    }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

extension JSONValue: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) {
        self = .null
    }
}
