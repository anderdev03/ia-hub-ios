import Foundation

public enum ReadsField<Value: Sendable>: Sendable {
    case omit
    case clear
    case set(Value)

    var jsonValue: Any? {
        switch self {
        case .omit: return nil
        case .clear: return NSNull()
        case .set(let value): return value
        }
    }
}

public struct ReadsMetaItem: Decodable, Equatable, Sendable {
    public let document: String
    public let rating: Int?
    public let startedAt: String?
    public let finishedAt: String?
    public let editedAt: String
    public let updatedAt: String
}

public struct ReadsMetaPage: Decodable, Equatable, Sendable {
    public let items: [ReadsMetaItem]
    public let serverTime: String?
}

public struct ReadsMetaPut: Decodable, Equatable, Sendable {
    public let applied: Bool
    public let item: ReadsMetaItem
}

public enum ReadsMetaDates {
    public static func string(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    public static func parse(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    public static func latest(_ items: [ReadsMetaItem], current: String?) -> String? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        func parse(_ text: String) -> Date? { formatter.date(from: text) ?? plain.date(from: text) }
        var best = current
        var bestDate = current.flatMap(parse)
        for item in items {
            guard let date = parse(item.updatedAt) else { continue }
            if bestDate == nil || date > bestDate! {
                best = item.updatedAt
                bestDate = date
            }
        }
        return best
    }
}
