import Foundation

public struct RecurringPayment: Decodable, Equatable, Sendable {
    public let id: String
    public let accountId: String
    public let amount: Double
    public let date: String
    public let note: String?

    public init(id: String, accountId: String, amount: Double, date: String, note: String? = nil) {
        self.id = id
        self.accountId = accountId
        self.amount = amount
        self.date = date
        self.note = note
    }
}

public struct RecurringItem: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let recurrence: String
    public let accountId: String
    public let accountName: String?
    public let type: String
    public let amount: Double
    public let estimated: Bool
    public let sortOrder: Double?
    public let note: String?
    public let categoryId: String?
    public let categoryName: String?
    public let day: Int
    public let dueDate: String
    public let propertyId: String?
    public let propertyPhase: String?
    public let payment: RecurringPayment?

    public init(
        id: String,
        recurrence: String = "monthly",
        accountId: String,
        accountName: String? = nil,
        type: String = "expense",
        amount: Double,
        estimated: Bool = false,
        sortOrder: Double? = nil,
        note: String? = nil,
        categoryId: String? = nil,
        categoryName: String? = nil,
        day: Int,
        dueDate: String,
        propertyId: String? = nil,
        propertyPhase: String? = nil,
        payment: RecurringPayment? = nil
    ) {
        self.id = id
        self.recurrence = recurrence
        self.accountId = accountId
        self.accountName = accountName
        self.type = type
        self.amount = amount
        self.estimated = estimated
        self.sortOrder = sortOrder
        self.note = note
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.day = day
        self.dueDate = dueDate
        self.propertyId = propertyId
        self.propertyPhase = propertyPhase
        self.payment = payment
    }

    enum CodingKeys: String, CodingKey {
        case id, recurrence, accountId, accountName, type, amount, estimated, sortOrder, note
        case categoryId, categoryName, day, dueDate, propertyId, propertyPhase, payment
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        recurrence = try c.decodeIfPresent(String.self, forKey: .recurrence) ?? "monthly"
        accountId = try c.decode(String.self, forKey: .accountId)
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "expense"
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        estimated = try c.decodeIfPresent(Bool.self, forKey: .estimated) ?? false
        sortOrder = try c.decodeIfPresent(Double.self, forKey: .sortOrder)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId)
        categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName)
        day = try c.decodeIfPresent(Int.self, forKey: .day) ?? 1
        dueDate = try c.decodeIfPresent(String.self, forKey: .dueDate) ?? ""
        propertyId = try c.decodeIfPresent(String.self, forKey: .propertyId)
        propertyPhase = try c.decodeIfPresent(String.self, forKey: .propertyPhase)
        payment = try c.decodeIfPresent(RecurringPayment.self, forKey: .payment)
    }

    public var isPaid: Bool { payment != nil }
    public var isIncome: Bool { type == "income" }
    public var shownAmount: Double { payment?.amount ?? amount }

    public var title: String {
        if let note, !note.isEmpty { return note }
        if let categoryName, !categoryName.isEmpty { return categoryName }
        return "Recurrente"
    }
}

public struct RecurringResponse: Decodable, Equatable, Sendable {
    public let month: String
    public let items: [RecurringItem]

    public init(month: String, items: [RecurringItem]) {
        self.month = month
        self.items = items
    }
}

public struct RecurrenceOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let months: Int
    public let short: String
    public let long: String
    public let chip: String
}

public enum Recurrence {
    public static let all: [RecurrenceOption] = [
        RecurrenceOption(id: "monthly", months: 1, short: "cada mes", long: "Cada mes", chip: "Mes"),
        RecurrenceOption(id: "bimonthly", months: 2, short: "cada 2 meses", long: "Cada 2 meses", chip: "2 meses"),
        RecurrenceOption(id: "quarterly", months: 3, short: "trimestral", long: "Cada trimestre", chip: "Trimestre"),
        RecurrenceOption(id: "semiannual", months: 6, short: "cada 6 meses", long: "Cada 6 meses", chip: "Semestre"),
        RecurrenceOption(id: "yearly", months: 12, short: "anual", long: "Cada año", chip: "Año"),
    ]

    public static func option(_ key: String) -> RecurrenceOption {
        all.first { $0.id == key } ?? all[0]
    }

    public static func order(_ key: String) -> Int {
        all.firstIndex { $0.id == key } ?? 9
    }
}

public enum DueTone: Equatable, Sendable {
    case paid
    case today
    case soon
    case upcoming
    case overdue
}

public struct DueInfo: Equatable, Sendable {
    public let label: String
    public let tone: DueTone
    public let days: Int
}

public enum RecurringDue {
    public static func info(_ item: RecurringItem, today: Day) -> DueInfo {
        if item.payment != nil { return DueInfo(label: "Pagado", tone: .paid, days: 0) }
        guard let due = Day(key: item.dueDate) else { return DueInfo(label: "", tone: .upcoming, days: 0) }
        let days = due.ordinal - today.ordinal
        if days == 0 { return DueInfo(label: "Hoy", tone: .today, days: 0) }
        if days > 0 {
            return DueInfo(
                label: days == 1 ? "Mañana" : "En \(days) días",
                tone: days <= 3 ? .soon : .upcoming,
                days: days
            )
        }
        let overdue = -days
        return DueInfo(
            label: overdue == 1 ? "Vencido ayer" : "Vencido hace \(overdue) días",
            tone: .overdue,
            days: days
        )
    }

    public static func isDue(_ item: RecurringItem, inMonth month: String) -> Bool {
        !month.isEmpty && String(item.dueDate.prefix(7)) == month
    }

    public static func nextDate(_ item: RecurringItem, today: Day) -> Day? {
        guard let due = Day(key: item.dueDate) else { return nil }
        if item.payment == nil { return due >= today ? due : nil }
        let interval = Recurrence.option(item.recurrence).months
        var next = due.addingMonths(interval)
        while next < today { next = next.addingMonths(interval) }
        return next
    }

    public static func nextDate(across items: [RecurringItem], today: Day) -> Day? {
        var earliest: Day?
        for item in items {
            guard let next = nextDate(item, today: today) else { continue }
            if earliest == nil || next < earliest! { earliest = next }
        }
        return earliest
    }

    public static func nextLabel(_ date: Day?, today: Day) -> String {
        guard let date else { return "" }
        let days = date.ordinal - today.ordinal
        if days == 0 { return "hoy" }
        if days == 1 { return "mañana" }
        let base = "\(date.day) \(Day.shortMonthNames[date.month - 1])"
        return date.year == today.year ? base : "\(base) \(date.year)"
    }
}

public struct RecurringSummary: Equatable, Sendable {
    public let pending: [RecurringItem]
    public let paid: [RecurringItem]
    public let later: [RecurringItem]
    public let totalExpense: Double
    public let totalIncome: Double
    public let pendingExpense: Double
    public let pendingIncome: Double
    public let nextDue: Day?

    public init(items: [RecurringItem], month: String, today: Day) {
        let order: (RecurringItem, RecurringItem) -> Bool = { a, b in
            if a.dueDate != b.dueDate { return a.dueDate < b.dueDate }
            return a.day < b.day
        }
        let monthItems = items.filter { RecurringDue.isDue($0, inMonth: month) }
        pending = monthItems.filter { $0.payment == nil }.sorted(by: order)
        paid = items.filter { $0.payment != nil }
        later = items.filter { $0.payment == nil && !RecurringDue.isDue($0, inMonth: month) }.sorted(by: order)
        totalExpense = monthItems.filter { $0.type == "expense" }.reduce(0) { $0 + $1.shownAmount }
        totalIncome = monthItems.filter { $0.type == "income" }.reduce(0) { $0 + $1.shownAmount }
        pendingExpense = pending.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
        pendingIncome = pending.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
        nextDue = RecurringDue.nextDate(across: items, today: today)
    }

    public var hasTotals: Bool { totalExpense > 0 || totalIncome > 0 }
}

public struct RecurringGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let items: [RecurringItem]
}

public enum RecurringGrouping {
    public static func byCadence(_ items: [RecurringItem]) -> [RecurringGroup] {
        var buckets: [String: [RecurringItem]] = [:]
        for item in items { buckets[item.recurrence.isEmpty ? "monthly" : item.recurrence, default: []].append(item) }
        return buckets.keys
            .sorted { (Recurrence.order($0), $0) < (Recurrence.order($1), $1) }
            .map { key in
                RecurringGroup(id: key, title: Recurrence.option(key).long, items: sorted(buckets[key] ?? []))
            }
    }

    public static func sorted(_ items: [RecurringItem]) -> [RecurringItem] {
        items.sorted { a, b in
            let ap = a.payment == nil ? 0 : 1
            let bp = b.payment == nil ? 0 : 1
            if ap != bp { return ap < bp }
            let ao = a.sortOrder ?? 1e9
            let bo = b.sortOrder ?? 1e9
            if ao != bo { return ao < bo }
            if a.day != b.day { return a.day < b.day }
            return (a.note ?? "") < (b.note ?? "")
        }
    }
}

public enum RecurringGroupMode: String, CaseIterable, Sendable {
    case cadence
    case category

    public var label: String { self == .cadence ? "Cadencia" : "Categoría" }
    public var toggled: RecurringGroupMode { self == .cadence ? .category : .cadence }
}

public struct RecurringSubgroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let items: [RecurringItem]
}

public struct RecurringOuterGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let groups: [RecurringSubgroup]
}

extension RecurringGrouping {
    public static func twoLevel(_ items: [RecurringItem], mode: RecurringGroupMode) -> [RecurringOuterGroup] {
        var outer: [String: [String: [RecurringItem]]] = [:]
        for item in items {
            let cadence = item.recurrence.isEmpty ? "monthly" : item.recurrence
            let category = (item.categoryName?.isEmpty == false ? item.categoryName : nil) ?? "Sin categoría"
            let outerKey = mode == .cadence ? cadence : category
            let innerKey = mode == .cadence ? category : cadence
            outer[outerKey, default: [:]][innerKey, default: []].append(item)
        }
        func title(_ key: String, isCadence: Bool) -> String { isCadence ? Recurrence.option(key).long : key }
        func order(_ a: String, _ b: String) -> Bool {
            let oa = Recurrence.order(a), ob = Recurrence.order(b)
            return oa != ob ? oa < ob : a < b
        }
        return outer.keys.sorted(by: order).map { outerKey in
            let inner = outer[outerKey] ?? [:]
            return RecurringOuterGroup(
                id: outerKey,
                title: title(outerKey, isCadence: mode == .cadence),
                groups: inner.keys.sorted(by: order).map { innerKey in
                    RecurringSubgroup(
                        id: innerKey,
                        title: title(innerKey, isCadence: mode == .category),
                        items: sorted(inner[innerKey] ?? [])
                    )
                }
            )
        }
    }

    public static func byDueDay(_ items: [RecurringItem]) -> [String: [RecurringItem]] {
        var result: [String: [RecurringItem]] = [:]
        for item in items {
            let key = String(item.dueDate.prefix(10))
            if !key.isEmpty { result[key, default: []].append(item) }
        }
        return result.mapValues { sorted($0) }
    }
}

public enum CalendarGrid {
    public static func cells(year: Int, month: Int) -> [Day?] {
        let first = Day(year: year, month: month, day: 1)
        let offset = first.weekdayMondayFirst
        let days = Day.daysInMonth(year: year, month: month)
        let total = ((offset + days + 6) / 7) * 7
        return (0..<total).map { index in
            let day = index - offset + 1
            return (1...days).contains(day) ? Day(year: year, month: month, day: day) : nil
        }
    }
}
