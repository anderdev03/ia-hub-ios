import Foundation

public struct PropertyInfo: Decodable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let targetPrice: Double?
    public let initialPaid: Double
    public let initialPaidDate: String?

    enum CodingKeys: String, CodingKey {
        case id, name, targetPrice, initialPaid, initialPaidDate
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Piso"
        targetPrice = try c.decodeIfPresent(Double.self, forKey: .targetPrice)
        initialPaid = try c.decodeIfPresent(Double.self, forKey: .initialPaid) ?? 0
        initialPaidDate = try c.decodeIfPresent(String.self, forKey: .initialPaidDate)
    }

    public init(id: String, name: String, targetPrice: Double?, initialPaid: Double = 0, initialPaidDate: String? = nil) {
        self.id = id
        self.name = name
        self.targetPrice = targetPrice
        self.initialPaid = initialPaid
        self.initialPaidDate = initialPaidDate
    }
}

public struct PropertyOverviewTotals: Decodable, Equatable, Sendable {
    public let paid: Double
    public let initialPaid: Double
    public let target: Double?
    public let remaining: Double?
    public let progress: Double?

    enum CodingKeys: String, CodingKey {
        case paid, initialPaid, target, remaining, progress
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        paid = try c.decodeIfPresent(Double.self, forKey: .paid) ?? 0
        initialPaid = try c.decodeIfPresent(Double.self, forKey: .initialPaid) ?? 0
        target = try c.decodeIfPresent(Double.self, forKey: .target)
        remaining = try c.decodeIfPresent(Double.self, forKey: .remaining)
        progress = try c.decodeIfPresent(Double.self, forKey: .progress)
    }

    public init(paid: Double, initialPaid: Double = 0, target: Double? = nil, remaining: Double? = nil, progress: Double? = nil) {
        self.paid = paid
        self.initialPaid = initialPaid
        self.target = target
        self.remaining = remaining
        self.progress = progress
    }
}

public struct PropertySectionItem: Decodable, Identifiable, Equatable, Sendable {
    public let key: String
    public let label: String
    public let amount: Double

    public var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, amount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
    }

    public init(key: String, label: String, amount: Double) {
        self.key = key
        self.label = label
        self.amount = amount
    }
}

public struct PropertySection: Decodable, Identifiable, Equatable, Sendable {
    public let key: String
    public let label: String
    public let paid: Double
    public let target: Double?
    public let remaining: Double?
    public let items: [PropertySectionItem]

    public var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, paid, target, remaining, items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        paid = try c.decodeIfPresent(Double.self, forKey: .paid) ?? 0
        target = try c.decodeIfPresent(Double.self, forKey: .target)
        remaining = try c.decodeIfPresent(Double.self, forKey: .remaining)
        items = try c.decodeIfPresent([PropertySectionItem].self, forKey: .items) ?? []
    }

    public init(key: String, label: String, paid: Double, target: Double? = nil, remaining: Double? = nil, items: [PropertySectionItem] = []) {
        self.key = key
        self.label = label
        self.paid = paid
        self.target = target
        self.remaining = remaining
        self.items = items
    }
}

public struct PropertyPayment: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let date: String
    public let amount: Double
    public let note: String?
    public let accountId: String
    public let accountName: String?
    public let categoryId: String?
    public let propertyPhase: String
    public let excluded: Bool

    enum CodingKeys: String, CodingKey {
        case id, date, amount, note, accountId, accountName, categoryId, propertyPhase, excluded
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        note = try c.decodeIfPresent(String.self, forKey: .note)
        accountId = try c.decodeIfPresent(String.self, forKey: .accountId) ?? ""
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName)
        categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId)
        propertyPhase = try c.decodeIfPresent(String.self, forKey: .propertyPhase) ?? "other"
        excluded = try c.decodeIfPresent(Bool.self, forKey: .excluded) ?? false
    }

    public init(
        id: String, date: String, amount: Double, note: String? = nil, accountId: String = "",
        accountName: String? = nil, categoryId: String? = nil, propertyPhase: String = "other", excluded: Bool = false
    ) {
        self.id = id
        self.date = date
        self.amount = amount
        self.note = note
        self.accountId = accountId
        self.accountName = accountName
        self.categoryId = categoryId
        self.propertyPhase = propertyPhase
        self.excluded = excluded
    }
}

public struct PropertyOverview: Decodable, Equatable, Sendable {
    public let property: PropertyInfo?
    public let totals: PropertyOverviewTotals
    public let sections: [PropertySection]
    public let payments: [PropertyPayment]

    enum CodingKeys: String, CodingKey {
        case property, totals, sections, payments
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        property = try c.decodeIfPresent(PropertyInfo.self, forKey: .property)
        totals = try c.decodeIfPresent(PropertyOverviewTotals.self, forKey: .totals) ?? PropertyOverviewTotals(paid: 0)
        sections = try c.decodeIfPresent([PropertySection].self, forKey: .sections) ?? []
        payments = try c.decodeIfPresent([PropertyPayment].self, forKey: .payments) ?? []
    }

    public init(property: PropertyInfo?, totals: PropertyOverviewTotals, sections: [PropertySection] = [], payments: [PropertyPayment] = []) {
        self.property = property
        self.totals = totals
        self.sections = sections
        self.payments = payments
    }

    public var target: Double? { totals.target ?? property?.targetPrice }
}

public struct PropertyPhaseOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
}

public enum PropertyPhases {
    public static let all: [PropertyPhaseOption] = [
        PropertyPhaseOption(id: "down_payment", label: "Entrada"),
        PropertyPhaseOption(id: "mortgage", label: "Hipoteca"),
        PropertyPhaseOption(id: "other", label: "Otros"),
    ]

    public static func label(_ phase: String?) -> String {
        guard let phase else { return "Piso" }
        let key = phase == "installment" ? "down_payment" : phase
        return all.first { $0.id == key }?.label ?? "Piso"
    }
}

public struct PropertyUpdate: Encodable, Equatable, Sendable {
    public let name: String
    public let targetPrice: Double?

    public init(name: String, targetPrice: Double?) {
        self.name = name
        self.targetPrice = targetPrice
    }

    enum CodingKeys: String, CodingKey {
        case name, targetPrice
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(targetPrice, forKey: .targetPrice)
    }
}

public struct PaymentExclusion: Encodable, Equatable, Sendable {
    public let propertyExcluded: Bool

    public init(excluded: Bool) {
        propertyExcluded = excluded
    }
}
