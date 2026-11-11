import Foundation

public struct FinanceUser: Codable, Equatable, Sendable {
    public let id: String
    public let email: String
    public let name: String

    public init(id: String, email: String, name: String) {
        self.id = id
        self.email = email
        self.name = name
    }
}

public struct AuthResponse: Codable, Equatable, Sendable {
    public let accessToken: String
    public let user: FinanceUser

    public init(accessToken: String, user: FinanceUser) {
        self.accessToken = accessToken
        self.user = user
    }
}

public struct Credentials: Codable, Equatable, Sendable {
    public let email: String
    public let password: String

    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }
}

public struct Account: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let type: String
    public let entity: String?
    public let currency: String
    public let color: String?
    public let balance: Double
    public let isArchived: Bool
    public let order: Int

    public var isLiquid: Bool { Account.liquidTypes.contains(type) }

    public static let liquidTypes: Set<String> = ["bank", "cash", "card"]

    public init(
        id: String,
        name: String,
        type: String,
        entity: String? = nil,
        currency: String = "EUR",
        color: String? = nil,
        balance: Double,
        isArchived: Bool = false,
        order: Int = 0
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.entity = entity
        self.currency = currency
        self.color = color
        self.balance = balance
        self.isArchived = isArchived
        self.order = order
    }

    enum CodingKeys: String, CodingKey {
        case id, name, type, entity, currency, color, balance, isArchived, order
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(String.self, forKey: .type)
        entity = try c.decodeIfPresent(String.self, forKey: .entity)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "EUR"
        color = try c.decodeIfPresent(String.self, forKey: .color)
        balance = try c.decodeIfPresent(Double.self, forKey: .balance) ?? 0
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        order = try c.decodeIfPresent(Int.self, forKey: .order) ?? 0
    }
}

public struct FinanceCategory: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let parentCategoryId: String?
    public let icon: String?
    public let color: String?
    public let type: String?
    public let children: [FinanceCategory]

    public init(
        id: String,
        name: String,
        parentCategoryId: String? = nil,
        icon: String? = nil,
        color: String? = nil,
        type: String? = nil,
        children: [FinanceCategory] = []
    ) {
        self.id = id
        self.name = name
        self.parentCategoryId = parentCategoryId
        self.icon = icon
        self.color = color
        self.type = type
        self.children = children
    }

    enum CodingKeys: String, CodingKey {
        case id, name, parentCategoryId, icon, color, type, children
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        parentCategoryId = try c.decodeIfPresent(String.self, forKey: .parentCategoryId)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        children = try c.decodeIfPresent([FinanceCategory].self, forKey: .children) ?? []
    }

    public static func flatten(_ roots: [FinanceCategory]) -> [FinanceCategory] {
        roots.flatMap { [$0] + flatten($0.children) }
    }
}

public struct FinanceTransaction: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let accountId: String
    public let type: String
    public let amount: Double
    public let currency: String
    public let date: String
    public let categoryId: String?
    public let note: String?
    public let splitOf: String?
    public let transferToAccountId: String?
    public let propertyId: String?
    public let propertyPhase: String?

    public var day: String { String(date.prefix(10)) }

    public init(
        id: String,
        accountId: String,
        type: String,
        amount: Double,
        currency: String = "EUR",
        date: String,
        categoryId: String? = nil,
        note: String? = nil,
        splitOf: String? = nil,
        transferToAccountId: String? = nil,
        propertyId: String? = nil,
        propertyPhase: String? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.type = type
        self.amount = amount
        self.currency = currency
        self.date = date
        self.categoryId = categoryId
        self.note = note
        self.splitOf = splitOf
        self.transferToAccountId = transferToAccountId
        self.propertyId = propertyId
        self.propertyPhase = propertyPhase
    }

    enum CodingKeys: String, CodingKey {
        case id, accountId, type, amount, currency, date, categoryId, note, splitOf, transferToAccountId, propertyId, propertyPhase
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        accountId = try c.decode(String.self, forKey: .accountId)
        type = try c.decode(String.self, forKey: .type)
        amount = try c.decode(Double.self, forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "EUR"
        date = try c.decode(String.self, forKey: .date)
        categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        splitOf = try c.decodeIfPresent(String.self, forKey: .splitOf)
        transferToAccountId = try c.decodeIfPresent(String.self, forKey: .transferToAccountId)
        propertyId = try c.decodeIfPresent(String.self, forKey: .propertyId)
        propertyPhase = try c.decodeIfPresent(String.self, forKey: .propertyPhase)
    }
}

public struct Totals: Codable, Equatable, Sendable {
    public let income: Double
    public let expense: Double
    public let net: Double

    public init(income: Double, expense: Double, net: Double? = nil) {
        self.income = income
        self.expense = expense
        self.net = net ?? (income - expense)
    }

    enum CodingKeys: String, CodingKey {
        case income, expense, net
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let income = try c.decodeIfPresent(Double.self, forKey: .income) ?? 0
        let expense = try c.decodeIfPresent(Double.self, forKey: .expense) ?? 0
        self.income = income
        self.expense = expense
        self.net = try c.decodeIfPresent(Double.self, forKey: .net) ?? (income - expense)
    }

    public static let zero = Totals(income: 0, expense: 0, net: 0)
}

public struct TransactionPage: Codable, Equatable, Sendable {
    public let items: [FinanceTransaction]
    public let total: Int
    public let totals: Totals
    public let page: Int
    public let pageSize: Int
    public let totalPages: Int
}

public struct PropertyTotals: Codable, Equatable, Sendable {
    public let paid: Double
    public let remaining: Double?

    public init(paid: Double, remaining: Double?) {
        self.paid = paid
        self.remaining = remaining
    }

    enum CodingKeys: String, CodingKey {
        case paid, remaining
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        paid = try c.decodeIfPresent(Double.self, forKey: .paid) ?? 0
        remaining = try c.decodeIfPresent(Double.self, forKey: .remaining)
    }
}

public struct PropertyDetail: Codable, Equatable, Sendable {
    public let totals: PropertyTotals
}

public struct Budget: Decodable, Identifiable, Equatable, Sendable {
    public let id: String?
    public let categoryId: String
    public let categoryName: String
    public let alias: String?
    public let amount: Double
    public let period: String
    public let periodKey: String
    public let inherited: Bool
    public let spent: Double
    public let remaining: Double
    public let progress: Double
    public let over: Bool

    public var identity: String { id ?? "\(categoryId):\(periodKey)" }

    public var title: String { (alias?.isEmpty == false ? alias : nil) ?? categoryName }

    enum CodingKeys: String, CodingKey {
        case id, categoryId, categoryName, alias, amount, period, periodKey, inherited, spent, remaining, progress, over
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        categoryId = try c.decode(String.self, forKey: .categoryId)
        categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName) ?? ""
        alias = try c.decodeIfPresent(String.self, forKey: .alias)
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        period = try c.decodeIfPresent(String.self, forKey: .period) ?? "monthly"
        periodKey = try c.decodeIfPresent(String.self, forKey: .periodKey) ?? ""
        inherited = try c.decodeIfPresent(Bool.self, forKey: .inherited) ?? false
        spent = try c.decodeIfPresent(Double.self, forKey: .spent) ?? 0
        remaining = try c.decodeIfPresent(Double.self, forKey: .remaining) ?? 0
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        over = try c.decodeIfPresent(Bool.self, forKey: .over) ?? false
    }

    public init(
        id: String?, categoryId: String, categoryName: String, alias: String? = nil, amount: Double,
        period: String = "monthly", periodKey: String = "", inherited: Bool = false,
        spent: Double, remaining: Double, progress: Double, over: Bool
    ) {
        self.id = id
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.alias = alias
        self.amount = amount
        self.period = period
        self.periodKey = periodKey
        self.inherited = inherited
        self.spent = spent
        self.remaining = remaining
        self.progress = progress
        self.over = over
    }
}
