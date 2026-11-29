import Foundation

public enum CashflowNodeKind: String, Decodable, Sendable {
    case source
    case deficit
    case income
    case group
    case category
    case savings

    public var column: Int {
        switch self {
        case .source, .deficit: return 0
        case .income: return 1
        case .group, .savings: return 2
        case .category: return 3
        }
    }
}

public struct CashflowNode: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let kind: CashflowNodeKind
    public let value: Double
    public let pct: Double
    public let categoryId: String?
    public let colorIndex: Int?

    public init(id: String, name: String, kind: CashflowNodeKind, value: Double, pct: Double, categoryId: String? = nil, colorIndex: Int? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.value = value
        self.pct = pct
        self.categoryId = categoryId
        self.colorIndex = colorIndex
    }
}

public struct CashflowLink: Decodable, Equatable, Sendable {
    public let source: String
    public let target: String
    public let value: Double

    public init(source: String, target: String, value: Double) {
        self.source = source
        self.target = target
        self.value = value
    }
}

public struct CashflowReport: Decodable, Equatable, Sendable {
    public let month: String
    public let income: Double
    public let expense: Double
    public let savings: Double
    public let nodes: [CashflowNode]
    public let links: [CashflowLink]

    public init(month: String, income: Double, expense: Double, savings: Double, nodes: [CashflowNode], links: [CashflowLink]) {
        self.month = month
        self.income = income
        self.expense = expense
        self.savings = savings
        self.nodes = nodes
        self.links = links
    }

    public var savingsRate: Double? {
        income > 0 ? savings / income * 100 : nil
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
        links.filter { $0.source == id }.compactMap { link in nodes.first { $0.id == link.target } }
    }

    public var deepestColumnSize: Int {
        let count = { (kinds: [CashflowNodeKind]) in nodes.filter { kinds.contains($0.kind) }.count }
        return max(count([.source, .deficit]), count([.group, .savings]), count([.category]))
    }
}

public enum CashflowTone: Equatable, Sendable {
    case income
    case deficit
    case savings
    case chart(Int)
}

public enum CashflowFocus: Equatable, Hashable, Sendable {
    case node(String)
    case link(Int)
}

public enum Cashflow {
    public static func tone(_ node: CashflowNode) -> CashflowTone {
        switch node.kind {
        case .deficit: return .deficit
        case .savings: return .savings
        case .source, .income: return .income
        case .group, .category: return .chart((node.colorIndex ?? 0) % 8)
        }
    }

    public static func linkTone(_ link: CashflowLink, in report: CashflowReport) -> CashflowTone? {
        let target = report.nodes.first { $0.id == link.target }
        let source = report.nodes.first { $0.id == link.source }
        let end = (target.map { $0.kind != .income } ?? false) ? target : source
        return end.map(tone)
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
    public func cashflow(month: String?) async throws -> CashflowReport {
        let query = month.map { [URLQueryItem(name: "month", value: $0)] } ?? []
        return try await get("/reports/cashflow", query: query)
    }
}

extension CashflowReport {
    public static let preview = CashflowReport(
        month: "2026-11",
        income: 3200,
        expense: 2450,
        savings: 750,
        nodes: [
            CashflowNode(id: "src:nomina", name: "Nómina", kind: .source, value: 2900, pct: 90.63, categoryId: "nomina"),
            CashflowNode(id: "src:extra", name: "Extras", kind: .source, value: 300, pct: 9.38, categoryId: "extra"),
            CashflowNode(id: "income", name: "Ingresos", kind: .income, value: 3200, pct: 100),
            CashflowNode(id: "group:casa", name: "Casa", kind: .group, value: 1200, pct: 37.5, categoryId: "casa", colorIndex: 0),
            CashflowNode(id: "cat:alquiler", name: "Alquiler", kind: .category, value: 900, pct: 28.13, categoryId: "alquiler", colorIndex: 0),
            CashflowNode(id: "cat:luz", name: "Luz", kind: .category, value: 180, pct: 5.63, categoryId: "luz", colorIndex: 0),
            CashflowNode(id: "cat:casa:other", name: "Otros", kind: .category, value: 120, pct: 3.75, colorIndex: 0),
            CashflowNode(id: "group:comida", name: "Comida", kind: .group, value: 750, pct: 23.44, categoryId: "comida", colorIndex: 1),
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
