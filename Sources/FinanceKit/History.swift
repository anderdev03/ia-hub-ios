import Foundation

public enum HistoryRange: String, CaseIterable, Identifiable, Sendable {
    case today
    case week
    case month
    case threeMonths
    case year
    case all
    case custom

    public var id: String { rawValue }

    public static let presets: [HistoryRange] = [.today, .week, .month, .threeMonths, .year, .all]

    public var label: String {
        switch self {
        case .today: return "Hoy"
        case .week: return "7d"
        case .month: return "Mes"
        case .threeMonths: return "3m"
        case .year: return "Año"
        case .all: return "Todo"
        case .custom: return "Fechas"
        }
    }

    var homeRange: HomeRange? {
        switch self {
        case .today: return .today
        case .week: return .week
        case .month: return .month
        case .threeMonths: return .threeMonths
        case .year: return .year
        case .all: return .all
        case .custom: return nil
        }
    }
}

public enum HistorySort: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case highest
    case lowest

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .newest: return "Más recientes"
        case .oldest: return "Más antiguos"
        case .highest: return "Mayor importe"
        case .lowest: return "Menor importe"
        }
    }

    var query: (by: String, order: String) {
        switch self {
        case .newest: return ("date", "desc")
        case .oldest: return ("date", "asc")
        case .highest: return ("amount", "desc")
        case .lowest: return ("amount", "asc")
        }
    }
}

public struct HistoryTypeOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
}

public struct HistoryFilters: Equatable, Sendable {
    public var range: HistoryRange = .month
    public var customFrom: Day?
    public var customTo: Day?
    public var type = ""
    public var accountId = ""
    public var categoryId = ""
    public var amountMin = ""
    public var amountMax = ""
    public var sort: HistorySort = .newest
    public var search = ""

    public init() {}

    public static let typeOptions: [HistoryTypeOption] = [
        HistoryTypeOption(id: "", label: "Todos"),
        HistoryTypeOption(id: "expense", label: "Gasto"),
        HistoryTypeOption(id: "income", label: "Ingreso"),
        HistoryTypeOption(id: "transfer", label: "Transfer."),
        HistoryTypeOption(id: "adjustment", label: "Ajuste"),
    ]

    public func apiFilter(today: Day) -> TransactionFilter {
        var from: String?
        var to: String?
        if range == .custom {
            from = customFrom?.key
            to = customTo?.key
        } else if let home = range.homeRange {
            let bounds = home.bounds(today: today)
            from = bounds.from?.key
            to = bounds.to?.key
        }
        let order = sort.query
        return TransactionFilter(
            from: from,
            to: to,
            accountId: accountId.isEmpty ? nil : accountId,
            type: type.isEmpty ? nil : type,
            categoryId: categoryId.isEmpty ? nil : categoryId,
            search: search.isEmpty ? nil : search,
            amountMin: amountMin.isEmpty ? nil : amountMin.replacingOccurrences(of: ",", with: "."),
            amountMax: amountMax.isEmpty ? nil : amountMax.replacingOccurrences(of: ",", with: "."),
            sortBy: order.by,
            sortOrder: order.order
        )
    }

    public var activeFilterCount: Int {
        var count = 0
        if !type.isEmpty { count += 1 }
        if !accountId.isEmpty { count += 1 }
        if !categoryId.isEmpty { count += 1 }
        if !amountMin.isEmpty || !amountMax.isEmpty { count += 1 }
        if sort != .newest { count += 1 }
        return count
    }

    public mutating func clearFilters() {
        type = ""
        accountId = ""
        categoryId = ""
        amountMin = ""
        amountMax = ""
        sort = .newest
    }
}
