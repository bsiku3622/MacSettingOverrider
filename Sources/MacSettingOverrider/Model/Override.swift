import Foundation

/// A preference value, in the four scalar types `defaults(1)` can write.
///
/// Arrays and dictionaries are deliberately out of scope: the overrides worth
/// managing by hand are scalars, and a half-working array editor would mostly
/// be a way to corrupt someone's plist.
enum DefaultsValue: Codable, Equatable, Hashable {
    case bool(Bool)
    case int(Int)
    case float(Double)
    case string(String)

    /// Type flag plus literal, ready to append to a `defaults write` invocation.
    var writeArguments: [String] {
        switch self {
        case .bool(let v):   return ["-bool", v ? "true" : "false"]
        case .int(let v):    return ["-int", String(v)]
        case .float(let v):  return ["-float", String(v)]
        case .string(let v): return ["-string", v]
        }
    }

    var display: String {
        switch self {
        case .bool(let v):   return v ? "true" : "false"
        case .int(let v):    return String(v)
        case .float(let v):  return String(v)
        case .string(let v): return v
        }
    }

    var kind: ValueKind {
        switch self {
        case .bool:   return .bool
        case .int:    return .int
        case .float:  return .float
        case .string: return .string
        }
    }
}

enum ValueKind: String, Codable, CaseIterable, Identifiable {
    case bool, int, float, string
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// Parse raw editor text into a value of this kind. Nil means the text is
    /// not valid for the kind, which the Add form surfaces before writing.
    func parse(_ text: String) -> DefaultsValue? {
        let t = text.trimmingCharacters(in: .whitespaces)
        switch self {
        case .bool:
            switch t.lowercased() {
            case "true", "yes", "1":  return .bool(true)
            case "false", "no", "0":  return .bool(false)
            default: return nil
            }
        case .int:    return Int(t).map(DefaultsValue.int)
        case .float:  return Double(t).map(DefaultsValue.float)
        case .string: return t.isEmpty ? nil : .string(t)
        }
    }
}

/// One managed key on one application's preference domain.
///
/// `isEnabled == false` keeps the row (and its value) in our own store while the
/// key itself is deleted from the target domain, so toggling back on is lossless.
struct Override: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var appName: String
    var bundleID: String
    var key: String
    var value: DefaultsValue
    var isEnabled: Bool = true
    /// Value the global domain held when the override was created, purely
    /// informational — it tells you what the app saw before you intervened.
    var globalValueAtCreation: String?
}
