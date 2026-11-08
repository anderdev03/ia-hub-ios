import Foundation

public enum CategoryKind: String, CaseIterable, Identifiable, Sendable {
    case expense
    case income
    case transfer

    public var id: String { rawValue }

    public var sectionTitle: String {
        switch self {
        case .expense: return "Gastos"
        case .income: return "Ingresos"
        case .transfer: return "Movimientos"
        }
    }

    public var label: String {
        switch self {
        case .expense: return "Gasto"
        case .income: return "Ingreso"
        case .transfer: return "Movimiento"
        }
    }
}

public struct NewCategory: Encodable, Equatable, Sendable {
    public let name: String
    public let parentCategoryId: String?
    public let icon: String?
    public let type: String

    public init(name: String, parentCategoryId: String?, icon: String?, type: String) {
        self.name = name
        self.parentCategoryId = parentCategoryId
        self.icon = icon
        self.type = type
    }

    enum CodingKeys: String, CodingKey {
        case name, parentCategoryId, icon, type
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(parentCategoryId, forKey: .parentCategoryId)
        try c.encode(icon, forKey: .icon)
        try c.encode(type, forKey: .type)
    }
}

public struct CategoryChanges: Encodable, Equatable, Sendable {
    public let name: String?
    public let parentCategoryId: String?
    public let icon: String?
    public let type: String

    public init(name: String?, parentCategoryId: String?, icon: String?, type: String) {
        self.name = name
        self.parentCategoryId = parentCategoryId
        self.icon = icon
        self.type = type
    }

    enum CodingKeys: String, CodingKey {
        case name, parentCategoryId, icon, type
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(parentCategoryId, forKey: .parentCategoryId)
        try c.encode(icon, forKey: .icon)
        try c.encode(type, forKey: .type)
    }
}

public enum CategoryTree {
    public static func roots(_ tree: [FinanceCategory], kind: CategoryKind) -> [FinanceCategory] {
        tree.filter { ($0.type ?? "expense") == kind.rawValue }
    }

    public static func descendantIds(of id: String, in tree: [FinanceCategory]) -> Set<String> {
        let all = FinanceCategory.flatten(tree)
        var children: [String: [String]] = [:]
        for category in all {
            if let parent = category.parentCategoryId { children[parent, default: []].append(category.id) }
        }
        var ids: Set<String> = [id]
        var stack = [id]
        while let current = stack.popLast() {
            for child in children[current] ?? [] where !ids.contains(child) {
                ids.insert(child)
                stack.append(child)
            }
        }
        return ids
    }

    public static func parentOptions(for editing: FinanceCategory?, kind: CategoryKind, in tree: [FinanceCategory]) -> [FinanceCategory] {
        let excluded = editing.map { descendantIds(of: $0.id, in: tree) } ?? []
        return FinanceCategory.flatten(tree).filter {
            ($0.type ?? "expense") == kind.rawValue && !excluded.contains($0.id)
        }
    }
}

public struct RecurringTemplateChanges: Encodable, Equatable, Sendable {
    public let type: String
    public let accountId: String
    public let amount: Double
    public let note: String?
    public let date: String?
    public let recurrence: String
    public let estimated: Bool
    public let categoryId: String?
    public let propertyId: String?
    public let propertyPhase: String?

    public init(
        type: String, accountId: String, amount: Double, note: String?, date: String?,
        recurrence: String, estimated: Bool, categoryId: String?, propertyId: String?, propertyPhase: String?
    ) {
        self.type = type
        self.accountId = accountId
        self.amount = amount
        self.note = note
        self.date = date
        self.recurrence = recurrence
        self.estimated = estimated
        self.categoryId = categoryId
        self.propertyId = propertyId
        self.propertyPhase = propertyPhase
    }

    enum CodingKeys: String, CodingKey {
        case type, accountId, amount, note, date, isRecurring, recurrence, estimated
        case categoryId, propertyId, propertyPhase
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encode(accountId, forKey: .accountId)
        try c.encode(amount, forKey: .amount)
        try c.encode(note, forKey: .note)
        try c.encodeIfPresent(date, forKey: .date)
        try c.encode(true, forKey: .isRecurring)
        try c.encode(recurrence, forKey: .recurrence)
        try c.encode(estimated, forKey: .estimated)
        try c.encode(categoryId, forKey: .categoryId)
        try c.encode(propertyId, forKey: .propertyId)
        try c.encode(propertyPhase, forKey: .propertyPhase)
    }
}

public struct PaymentAdjustment: Encodable, Equatable, Sendable {
    public let type: String
    public let accountId: String
    public let amount: Double
    public let date: String
    public let note: String?

    public init(type: String, accountId: String, amount: Double, date: String, note: String?) {
        self.type = type
        self.accountId = accountId
        self.amount = amount
        self.date = date
        self.note = note
    }

    enum CodingKeys: String, CodingKey {
        case type, accountId, amount, date, note
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encode(accountId, forKey: .accountId)
        try c.encode(amount, forKey: .amount)
        try c.encode(date, forKey: .date)
        try c.encode(note, forKey: .note)
    }
}

public struct RecurringPaymentRequest: Equatable, Sendable {
    public let item: RecurringItem
    public let type: String
    public let accountId: String
    public let amount: Double
    public let date: String
    public let note: String

    public init(item: RecurringItem, type: String, accountId: String, amount: Double, date: String, note: String) {
        self.item = item
        self.type = type
        self.accountId = accountId
        self.amount = amount
        self.date = date
        self.note = note
    }

    public var newTransaction: NewTransaction {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = item.categoryName.flatMap { $0.isEmpty ? nil : $0 }
        return NewTransaction(
            accountId: accountId,
            type: type,
            amount: amount,
            date: date,
            categoryId: item.categoryId,
            note: trimmed.isEmpty ? fallback : trimmed,
            isRecurring: false,
            parentId: item.id
        )
    }

    public static func quick(item: RecurringItem, today: Day) -> RecurringPaymentRequest {
        RecurringPaymentRequest(
            item: item,
            type: item.type,
            accountId: item.accountId,
            amount: item.amount,
            date: today.key,
            note: item.note ?? item.categoryName ?? "Recurrente"
        )
    }
}
