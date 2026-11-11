import Foundation

public struct TransactionFilter: Equatable, Sendable {
    public var from: String?
    public var to: String?
    public var accountId: String?
    public var type: String?
    public var categoryId: String?
    public var search: String?
    public var amountMin: String?
    public var amountMax: String?
    public var sortBy: String?
    public var sortOrder: String?

    public init(
        from: String? = nil,
        to: String? = nil,
        accountId: String? = nil,
        type: String? = nil,
        categoryId: String? = nil,
        search: String? = nil,
        amountMin: String? = nil,
        amountMax: String? = nil,
        sortBy: String? = nil,
        sortOrder: String? = nil
    ) {
        self.from = from
        self.to = to
        self.accountId = accountId
        self.type = type
        self.categoryId = categoryId
        self.search = search
        self.amountMin = amountMin
        self.amountMax = amountMax
        self.sortBy = sortBy
        self.sortOrder = sortOrder
    }
}

public struct NewTransaction: Encodable, Equatable, Sendable {
    public let accountId: String
    public let type: String
    public let amount: Double
    public let date: String
    public let categoryId: String?
    public let note: String?
    public let transferToAccountId: String?
    public let isRecurring: Bool?
    public let recurrence: String?
    public let estimated: Bool?
    public let parentId: String?
    public let propertyId: String?
    public let propertyPhase: String?

    public init(
        accountId: String,
        type: String,
        amount: Double,
        date: String,
        categoryId: String? = nil,
        note: String? = nil,
        transferToAccountId: String? = nil,
        isRecurring: Bool? = nil,
        recurrence: String? = nil,
        estimated: Bool? = nil,
        parentId: String? = nil,
        propertyId: String? = nil,
        propertyPhase: String? = nil
    ) {
        self.accountId = accountId
        self.type = type
        self.amount = amount
        self.date = date
        self.categoryId = categoryId
        self.note = note
        self.transferToAccountId = transferToAccountId
        self.isRecurring = isRecurring
        self.recurrence = recurrence
        self.estimated = estimated
        self.parentId = parentId
        self.propertyId = propertyId
        self.propertyPhase = propertyPhase
    }
}

public enum PropertyLink: Equatable, Sendable {
    case unlink
    case link(id: String, phase: String)
}

public struct TransactionChanges: Encodable, Equatable, Sendable {
    public var accountId: String?
    public var type: String?
    public var amount: Double?
    public var date: String?
    public var categoryId: String?
    public var note: String?
    public var transferToAccountId: String?
    public var propertyLink: PropertyLink?

    public init(
        accountId: String? = nil,
        type: String? = nil,
        amount: Double? = nil,
        date: String? = nil,
        categoryId: String? = nil,
        note: String? = nil,
        transferToAccountId: String? = nil,
        propertyLink: PropertyLink? = nil
    ) {
        self.accountId = accountId
        self.type = type
        self.amount = amount
        self.date = date
        self.categoryId = categoryId
        self.note = note
        self.transferToAccountId = transferToAccountId
        self.propertyLink = propertyLink
    }

    enum CodingKeys: String, CodingKey {
        case accountId, type, amount, date, categoryId, note, transferToAccountId, propertyId, propertyPhase
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(accountId, forKey: .accountId)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(amount, forKey: .amount)
        try c.encodeIfPresent(date, forKey: .date)
        try c.encodeIfPresent(categoryId, forKey: .categoryId)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(transferToAccountId, forKey: .transferToAccountId)
        switch propertyLink {
        case .unlink:
            try c.encodeNil(forKey: .propertyId)
            try c.encodeNil(forKey: .propertyPhase)
        case .link(let id, let phase):
            try c.encode(id, forKey: .propertyId)
            try c.encode(phase, forKey: .propertyPhase)
        case nil:
            break
        }
    }
}

public struct OrderItem: Encodable, Equatable, Sendable {
    public let id: String
    public let order: Int

    public init(id: String, order: Int) {
        self.id = id
        self.order = order
    }
}

public struct NewAccount: Encodable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let entity: String?
    public let color: String?
    public let balance: Double

    public init(name: String, type: String, entity: String? = nil, color: String? = nil, balance: Double = 0) {
        self.name = name
        self.type = type
        self.entity = entity
        self.color = color
        self.balance = balance
    }
}

public enum ColorChange: Equatable, Sendable {
    case set(String)
    case auto
}

public struct AccountChanges: Encodable, Equatable, Sendable {
    public var name: String?
    public var type: String?
    public var entity: String?
    public var isArchived: Bool?
    public var color: ColorChange?

    public init(name: String? = nil, type: String? = nil, entity: String? = nil, isArchived: Bool? = nil, color: ColorChange? = nil) {
        self.name = name
        self.type = type
        self.entity = entity
        self.isArchived = isArchived
        self.color = color
    }

    enum CodingKeys: String, CodingKey {
        case name, type, entity, isArchived, color
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(entity, forKey: .entity)
        try c.encodeIfPresent(isArchived, forKey: .isArchived)
        switch color {
        case .set(let value): try c.encode(value, forKey: .color)
        case .auto: try c.encodeNil(forKey: .color)
        case nil: break
        }
    }
}

public enum TransactionKind: String, CaseIterable, Identifiable, Sendable {
    case expense
    case income
    case transfer
    case adjustment

    public var id: String { rawValue }

    public static let recurringKinds: [TransactionKind] = [.expense, .income, .transfer]

    public var label: String {
        switch self {
        case .expense: return "Gasto"
        case .income: return "Ingreso"
        case .transfer: return "Transfer."
        case .adjustment: return "Ajuste"
        }
    }
}

public struct TransactionDraft: Equatable, Sendable {
    public var kind: TransactionKind = .expense
    public var amountText = ""
    public var accountId = ""
    public var transferToAccountId = ""
    public var categoryId = ""
    public var note = ""
    public var day: Day
    public var hasTransferCategories = false
    public var isRecurring = false
    public var recurrence = "monthly"
    public var estimated = false
    public var adjustmentNegative = false
    public var propertyId = ""
    public var propertyPhase = ""
    public var wasLinkedToProperty = false

    public init(day: Day) {
        self.day = day
    }

    public init(editing tx: FinanceTransaction) {
        kind = TransactionKind(rawValue: tx.type) ?? .expense
        adjustmentNegative = kind == .adjustment && tx.amount < 0
        amountText = Self.format(abs(tx.amount))
        accountId = tx.accountId
        transferToAccountId = tx.transferToAccountId ?? ""
        categoryId = tx.categoryId ?? ""
        note = tx.note ?? ""
        day = Day(key: tx.date) ?? Day.today()
        propertyId = tx.propertyId ?? ""
        propertyPhase = tx.propertyId == nil ? "" : (tx.propertyPhase ?? "other")
        wasLinkedToProperty = tx.propertyId != nil
    }

    public var amount: Double? { Money.parse(amountText) }

    public var problem: String? {
        if amount == nil { return "Introduce un importe mayor que 0." }
        if accountId.isEmpty { return "Elige una cuenta." }
        if kind == .transfer {
            if transferToAccountId.isEmpty { return "Elige la cuenta de destino." }
            if transferToAccountId == accountId { return "El origen y el destino deben ser distintos." }
        }
        if categoryRequired && categoryId.isEmpty { return "Elige una categoría." }
        return nil
    }

    public var categoryRequired: Bool {
        switch kind {
        case .expense, .income: return true
        case .transfer: return hasTransferCategories
        case .adjustment: return false
        }
    }

    public var signedAmount: Double? {
        guard let amount else { return nil }
        return kind == .adjustment && adjustmentNegative ? -amount : amount
    }

    public mutating func keepCategory(in options: [String]) {
        if !options.contains(categoryId) { categoryId = "" }
    }

    public var isValid: Bool { problem == nil }

    public func makeNew(defaultNote: String? = nil) -> NewTransaction? {
        guard isValid, let amount = signedAmount else { return nil }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = defaultNote.flatMap { $0.isEmpty ? nil : $0 }
        return NewTransaction(
            accountId: accountId,
            type: kind.rawValue,
            amount: amount,
            date: day.key,
            categoryId: categoryId.isEmpty || kind == .adjustment ? nil : categoryId,
            note: trimmed.isEmpty ? fallback : trimmed,
            transferToAccountId: kind == .transfer ? transferToAccountId : nil,
            isRecurring: isRecurring,
            recurrence: isRecurring ? recurrence : nil,
            estimated: isRecurring ? estimated : false
        )
    }

    public func makeChanges() -> TransactionChanges? {
        guard isValid, let amount = signedAmount else { return nil }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return TransactionChanges(
            accountId: accountId,
            type: kind.rawValue,
            amount: amount,
            date: day.key,
            categoryId: categoryId.isEmpty || kind == .adjustment ? nil : categoryId,
            note: trimmed,
            transferToAccountId: kind == .transfer ? transferToAccountId : nil,
            propertyLink: propertyLink
        )
    }

    var propertyLink: PropertyLink? {
        if kind == .expense, !propertyPhase.isEmpty, !propertyId.isEmpty {
            return .link(id: propertyId, phase: propertyPhase)
        }
        return wasLinkedToProperty ? .unlink : nil
    }

    static func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.2f", value)
    }
}
