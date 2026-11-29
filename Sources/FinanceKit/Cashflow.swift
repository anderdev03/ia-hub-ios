import Foundation

public enum CashflowNodeKind: String, Decodable, Sendable {
    case source
    case deficit
    case income
    case group
    case category
    case savings
    case account
    case expense
    case focus
    case unknown

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CashflowNodeKind(rawValue: raw) ?? .unknown
    }
}

public struct CashflowNode: Decodable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let kind: CashflowNodeKind
    public let value: Double
    public let pct: Double
    public let categoryId: String?
    public let colorIndex: Int?
    public let color: String?
    public let zoom: String?

    public init(
        id: String,
        name: String,
        kind: CashflowNodeKind,
        value: Double,
        pct: Double,
        categoryId: String? = nil,
        colorIndex: Int? = nil,
        color: String? = nil,
        zoom: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.value = value
        self.pct = pct
        self.categoryId = categoryId
        self.colorIndex = colorIndex
        self.color = color
        self.zoom = zoom
    }

    public var canOpen: Bool { zoom == nil && categoryId != nil }
}

public struct CashflowLink: Decodable, Equatable, Hashable, Sendable {
    public let source: String
    public let target: String
    public let value: Double

    public init(source: String, target: String, value: Double) {
        self.source = source
        self.target = target
        self.value = value
    }
}

public struct CashflowReport: Decodable, Equatable, Hashable, Sendable {
    public let month: String?
    public let dateFrom: String?
    public let dateTo: String?
    public let total: Double
    public let income: Double
    public let expense: Double
    public let savings: Double
    public let nodes: [CashflowNode]
    public let links: [CashflowLink]

    public init(
        month: String? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil,
        total: Double,
        income: Double,
        expense: Double,
        savings: Double,
        nodes: [CashflowNode],
        links: [CashflowLink]
    ) {
        self.month = month
        self.dateFrom = dateFrom
        self.dateTo = dateTo
        self.total = total
        self.income = income
        self.expense = expense
        self.savings = savings
        self.nodes = nodes
        self.links = links
    }

    enum CodingKeys: String, CodingKey {
        case month, dateFrom, dateTo, total, income, expense, savings, nodes, links
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        month = try c.decodeIfPresent(String.self, forKey: .month)
        dateFrom = try c.decodeIfPresent(String.self, forKey: .dateFrom)
        dateTo = try c.decodeIfPresent(String.self, forKey: .dateTo)
        income = try c.decode(Double.self, forKey: .income)
        expense = try c.decode(Double.self, forKey: .expense)
        savings = try c.decode(Double.self, forKey: .savings)
        total = try c.decodeIfPresent(Double.self, forKey: .total) ?? max(income, expense)
        nodes = try c.decode([CashflowNode].self, forKey: .nodes)
        links = try c.decode([CashflowLink].self, forKey: .links)
    }

    public var savingsRate: Double? {
        income > 0 ? savings / income * 100 : nil
    }

    public func node(_ id: String) -> CashflowNode? {
        nodes.first { $0.id == id }
    }

    public var sources: [CashflowNode] {
        nodes.filter { $0.kind == .source || $0.kind == .deficit }
    }

    public var groups: [CashflowNode] {
        nodes.filter { $0.kind == .group }
    }

    public var savingsNode: CashflowNode? {
        nodes.first { $0.kind == .savings }
    }

    public func children(of id: String) -> [CashflowNode] {
        links.filter { $0.source == id }.compactMap { link in node(link.target) }
    }

    public func parent(of id: String) -> CashflowNode? {
        links.last { $0.target == id }.flatMap { node($0.source) }
    }

    public func share(of id: String) -> (pct: Double, parent: String)? {
        guard let child = node(id), let parent = parent(of: id),
              [.group, .category, .account, .source].contains(parent.kind), parent.value > 0
        else { return nil }
        return (child.value / parent.value * 100, parent.name)
    }

    public var depths: [String: Int] {
        var depth: [String: Int] = [:]
        let targets = Set(links.map(\.target))
        for node in nodes where !targets.contains(node.id) { depth[node.id] = 0 }
        var changed = true
        var guardCount = 0
        while changed && guardCount < 10 {
            changed = false
            guardCount += 1
            for link in links {
                if let d = depth[link.source], (depth[link.target] ?? -1) < d + 1 {
                    depth[link.target] = d + 1
                    changed = true
                }
            }
        }
        return depth
    }

    public var columnSizes: [Int] {
        let depth = depths
        let count = (depth.values.max() ?? -1) + 1
        var columns = Array(repeating: 0, count: max(count, 0))
        for d in depth.values { columns[d] += 1 }
        return columns
    }

    public var deepestColumnSize: Int {
        max(1, columnSizes.max() ?? 0)
    }
}

public enum CashflowGroupBy: String, Codable, CaseIterable, Identifiable, Sendable {
    case category
    case group
    case account

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .category: return "Grupo y categoría"
        case .group: return "Solo grupos"
        case .account: return "Por cuenta"
        }
    }
}

public enum CashflowSide: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case expense
    case income

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .all: return "Todo"
        case .expense: return "Gastos"
        case .income: return "Ingresos"
        }
    }
}

public struct CashflowSettings: Codable, Equatable, Hashable, Sendable {
    public var groupBy: CashflowGroupBy
    public var view: CashflowSide
    public var exclude: [String]
    public var hiddenAccounts: [String]
    public var excludeProperty: Bool

    public init(
        groupBy: CashflowGroupBy = .category,
        view: CashflowSide = .all,
        exclude: [String] = [],
        hiddenAccounts: [String] = [],
        excludeProperty: Bool = false
    ) {
        self.groupBy = groupBy
        self.view = view
        self.exclude = exclude
        self.hiddenAccounts = hiddenAccounts
        self.excludeProperty = excludeProperty
    }

    enum CodingKeys: String, CodingKey {
        case groupBy, view, exclude, hiddenAccounts, excludeProperty
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groupBy = (try? c.decode(CashflowGroupBy.self, forKey: .groupBy)) ?? .category
        view = (try? c.decode(CashflowSide.self, forKey: .view)) ?? .all
        exclude = (try? c.decode([String].self, forKey: .exclude)) ?? []
        hiddenAccounts = (try? c.decode([String].self, forKey: .hiddenAccounts)) ?? []
        excludeProperty = (try? c.decode(Bool.self, forKey: .excludeProperty)) ?? false
    }

    public static func decode(_ raw: String) -> CashflowSettings {
        guard !raw.isEmpty, let value = try? JSONDecoder().decode(CashflowSettings.self, from: Data(raw.utf8)) else {
            return CashflowSettings()
        }
        return value
    }

    public var encoded: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    public var filterCount: Int {
        exclude.count + hiddenAccounts.count + (excludeProperty ? 1 : 0)
    }

    public func includedAccounts(active: [String]) -> [String] {
        hiddenAccounts.isEmpty ? [] : active.filter { !hiddenAccounts.contains($0) }
    }

    public func togglingAccount(_ id: String, active: [String]) -> CashflowSettings {
        var next = self
        next.hiddenAccounts = Self.toggle(hiddenAccounts, id)
        if next.hiddenAccounts.count >= active.count { return self }
        return next
    }

    public func togglingCategory(_ id: String) -> CashflowSettings {
        var next = self
        next.exclude = Self.toggle(exclude, id)
        return next
    }

    public var cleared: CashflowSettings {
        var next = self
        next.exclude = []
        next.hiddenAccounts = []
        next.excludeProperty = false
        return next
    }

    static func toggle(_ list: [String], _ id: String) -> [String] {
        list.contains(id) ? list.filter { $0 != id } : list + [id]
    }
}

public enum CashflowPeriod: Equatable, Hashable, Sendable {
    case month(String)
    case span(from: Day, to: Day)
    case all

    public static func from(range: HomeRange, today: Day) -> CashflowPeriod {
        let bounds = range.bounds(today: today)
        if let from = bounds.from, let to = bounds.to { return .span(from: from, to: to) }
        return .all
    }

    public var queryItems: [URLQueryItem] {
        switch self {
        case .month(let key): return [URLQueryItem(name: "month", value: key)]
        case .span(let from, let to):
            return [URLQueryItem(name: "date_from", value: from.key), URLQueryItem(name: "date_to", value: to.key)]
        case .all: return [URLQueryItem(name: "all_time", value: "true")]
        }
    }

    public var bounds: (from: Day, to: Day)? {
        switch self {
        case .month(let key):
            guard let parts = MonthKey.parts(key) else { return nil }
            return (
                Day(year: parts.year, month: parts.month, day: 1),
                Day(year: parts.year, month: parts.month, day: Day.daysInMonth(year: parts.year, month: parts.month))
            )
        case .span(let from, let to): return (from, to)
        case .all: return nil
        }
    }
}

public struct CashflowQuery: Equatable, Hashable, Sendable {
    public var period: CashflowPeriod
    public var settings: CashflowSettings
    public var accounts: [String]
    public var focus: String?

    public init(period: CashflowPeriod, settings: CashflowSettings, accounts: [String] = [], focus: String? = nil) {
        self.period = period
        self.settings = settings
        self.accounts = accounts
        self.focus = focus
    }

    public var queryItems: [URLQueryItem] {
        var items = period.queryItems
        if settings.groupBy != .category { items.append(URLQueryItem(name: "group_by", value: settings.groupBy.rawValue)) }
        if settings.view != .all { items.append(URLQueryItem(name: "view", value: settings.view.rawValue)) }
        if let focus { items.append(URLQueryItem(name: "focus", value: focus)) }
        if !settings.exclude.isEmpty { items.append(URLQueryItem(name: "exclude", value: settings.exclude.joined(separator: ","))) }
        if !accounts.isEmpty { items.append(URLQueryItem(name: "accounts", value: accounts.joined(separator: ","))) }
        if settings.excludeProperty { items.append(URLQueryItem(name: "exclude_property", value: "true")) }
        return items
    }

    public func zooming(_ focus: String?) -> CashflowQuery {
        var next = self
        next.focus = focus
        return next
    }
}

public struct CashflowMovements: Equatable, Sendable {
    public let categoryId: String
    public let from: Day?
    public let to: Day?
    public let accountId: String?

    public init(categoryId: String, from: Day?, to: Day?, accountId: String?) {
        self.categoryId = categoryId
        self.from = from
        self.to = to
        self.accountId = accountId
    }

    public static func make(node: CashflowNode, period: CashflowPeriod, focus: String?) -> CashflowMovements? {
        guard let categoryId = node.categoryId, node.zoom == nil else { return nil }
        let bounds = period.bounds
        var accountId: String?
        if let focus, focus.hasPrefix("account:") { accountId = String(focus.dropFirst("account:".count)) }
        return CashflowMovements(categoryId: categoryId, from: bounds?.from, to: bounds?.to, accountId: accountId)
    }

    public var historyFilters: HistoryFilters {
        var filters = HistoryFilters()
        if let from, let to {
            filters.range = .custom
            filters.customFrom = from
            filters.customTo = to
        } else {
            filters.range = .all
        }
        filters.categoryId = categoryId
        filters.accountId = accountId ?? ""
        return filters
    }
}

public enum CashflowTone: Equatable, Sendable {
    case custom(String)
    case income
    case expense
    case deficit
    case savings
    case neutral
    case chart(Int)
}

public enum CashflowFocus: Equatable, Hashable, Sendable {
    case node(String)
    case link(Int)
}

public enum Cashflow {
    public static func tone(_ node: CashflowNode) -> CashflowTone {
        if let color = node.color, !color.isEmpty { return .custom(color) }
        switch node.kind {
        case .deficit: return .deficit
        case .savings: return .savings
        case .source, .income: return .income
        case .expense: return .expense
        case .focus, .account: return .neutral
        case .group, .category, .unknown: return .chart((node.colorIndex ?? 0) % 8)
        }
    }

    public static func linkTone(_ link: CashflowLink, in report: CashflowReport) -> CashflowTone {
        let hubs: Set<CashflowNodeKind> = [.income, .expense, .focus]
        let target = report.node(link.target)
        let source = report.node(link.source)
        let end = (target.map { !hubs.contains($0.kind) } ?? false) ? target : source
        return end.map(tone) ?? .deficit
    }

    public static func formatAmount(_ value: Double) -> String {
        let cents: Bool = abs(value) < 100
        let factor: Double = cents ? 100 : 1
        let scaled: Int = Int((abs(value) * factor).rounded())
        let whole: Int = cents ? scaled / 100 : scaled
        var digits: String = String(whole)
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits = String(digits.dropLast(3))
        }
        groups.insert(digits, at: 0)
        var text: String = groups.joined(separator: ".")
        if cents { text += "," + String(format: "%02d", scaled % 100) }
        let sign: String = value < 0 ? "-" : ""
        return sign + text + "\u{00A0}€"
    }

    public static func formatPct(_ pct: Double) -> String {
        if pct < 10 {
            let rounded = (pct * 10).rounded() / 10
            if rounded == rounded.rounded() { return "\(Int(rounded))%" }
            return String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",") + "%"
        }
        return "\(Int(pct.rounded()))%"
    }

    public static func focusedLinks(_ links: [CashflowLink], focus: CashflowFocus?) -> Set<Int>? {
        guard let focus else { return nil }
        var out = Set<Int>()
        switch focus {
        case .node(let id):
            walk(links, from: id, forward: true, into: &out)
            walk(links, from: id, forward: false, into: &out)
        case .link(let index):
            guard links.indices.contains(index) else { return nil }
            out.insert(index)
            walk(links, from: links[index].target, forward: true, into: &out)
            walk(links, from: links[index].source, forward: false, into: &out)
        }
        return out
    }

    public static func focusedNodes(_ links: [CashflowLink], active: Set<Int>?, focus: CashflowFocus?) -> Set<String>? {
        guard let active else { return nil }
        var out = Set<String>()
        if case .node(let id) = focus { out.insert(id) }
        for index in active where links.indices.contains(index) {
            out.insert(links[index].source)
            out.insert(links[index].target)
        }
        return out
    }

    public static func toggle(_ current: CashflowFocus?, with tapped: CashflowFocus?) -> CashflowFocus? {
        guard let tapped else { return nil }
        return current == tapped ? nil : tapped
    }

    public static func clip(_ name: String, max: Int = 22) -> String {
        name.count > max ? String(name.prefix(max - 1)) + "…" : name
    }

    public static func spanLabel(from: Day?, to: Day?) -> String {
        guard let from, let to else { return "Todo el histórico" }
        func format(_ day: Day, year: Bool) -> String {
            "\(day.day) \(Day.shortMonthNames[day.month - 1])" + (year ? " \(day.year)" : "")
        }
        if from == to { return format(from, year: true) }
        return "\(format(from, year: from.year != to.year)) – \(format(to, year: true))"
    }

    private static func walk(_ links: [CashflowLink], from start: String, forward: Bool, into out: inout Set<Int>) {
        var stack = [start]
        var seen = Set<String>()
        while let id = stack.popLast() {
            if !seen.insert(id).inserted { continue }
            for (index, link) in links.enumerated() where (forward ? link.source : link.target) == id {
                out.insert(index)
                stack.append(forward ? link.target : link.source)
            }
        }
    }
}

extension FinanceClient {
    public func cashflowReport(_ query: CashflowQuery) async throws -> CashflowReport {
        try await get("/reports/cashflow", query: query.queryItems)
    }
}

extension CashflowReport {
    public static let preview = CashflowReport(
        month: "2026-11",
        total: 3200,
        income: 3200,
        expense: 2450,
        savings: 750,
        nodes: [
            CashflowNode(id: "src:nomina", name: "Nómina", kind: .source, value: 2900, pct: 90.63, categoryId: "nomina"),
            CashflowNode(id: "src:extra", name: "Extras", kind: .source, value: 300, pct: 9.38, categoryId: "extra"),
            CashflowNode(id: "income", name: "Ingresos", kind: .income, value: 3200, pct: 100),
            CashflowNode(id: "group:casa", name: "Casa", kind: .group, value: 1200, pct: 37.5, categoryId: "casa", colorIndex: 0, zoom: "cat:casa"),
            CashflowNode(id: "cat:alquiler", name: "Alquiler", kind: .category, value: 900, pct: 28.13, categoryId: "alquiler", colorIndex: 0),
            CashflowNode(id: "cat:luz", name: "Luz", kind: .category, value: 180, pct: 5.63, categoryId: "luz", colorIndex: 0),
            CashflowNode(id: "cat:casa:other", name: "Otros casa", kind: .category, value: 120, pct: 3.75, colorIndex: 0),
            CashflowNode(id: "group:comida", name: "Comida", kind: .group, value: 750, pct: 23.44, categoryId: "comida", colorIndex: 1, zoom: "cat:comida"),
            CashflowNode(id: "cat:super", name: "Supermercado", kind: .category, value: 520, pct: 16.25, categoryId: "super", colorIndex: 1),
            CashflowNode(id: "cat:restaurantes", name: "Restaurantes", kind: .category, value: 230, pct: 7.19, categoryId: "restaurantes", colorIndex: 1),
            CashflowNode(id: "group:ocio", name: "Ocio", kind: .group, value: 500, pct: 15.63, categoryId: "ocio", colorIndex: 2),
            CashflowNode(id: "savings", name: "Ahorro", kind: .savings, value: 750, pct: 23.44),
        ],
        links: [
            CashflowLink(source: "src:nomina", target: "income", value: 2900),
            CashflowLink(source: "src:extra", target: "income", value: 300),
            CashflowLink(source: "income", target: "group:casa", value: 1200),
            CashflowLink(source: "group:casa", target: "cat:alquiler", value: 900),
            CashflowLink(source: "group:casa", target: "cat:luz", value: 180),
            CashflowLink(source: "group:casa", target: "cat:casa:other", value: 120),
            CashflowLink(source: "income", target: "group:comida", value: 750),
            CashflowLink(source: "group:comida", target: "cat:super", value: 520),
            CashflowLink(source: "group:comida", target: "cat:restaurantes", value: 230),
            CashflowLink(source: "income", target: "group:ocio", value: 500),
            CashflowLink(source: "income", target: "savings", value: 750),
        ]
    )
}
