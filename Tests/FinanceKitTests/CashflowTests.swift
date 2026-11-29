import XCTest
@testable import FinanceKit

final class CashflowTests: XCTestCase {
    private let deficitJSON = """
    {"month":"2026-10","income":1000.0,"expense":1250.5,"savings":-250.5,
     "nodes":[
      {"id":"src:nomina","name":"Nómina","kind":"source","value":1000.0,"pct":79.97,"category_id":"nomina","color_index":null},
      {"id":"deficit","name":"Desde ahorros","kind":"deficit","value":250.5,"pct":20.03,"category_id":null,"color_index":null},
      {"id":"income","name":"Disponible","kind":"income","value":1250.5,"pct":100.0,"category_id":null,"color_index":null},
      {"id":"group:casa","name":"Casa","kind":"group","value":1000.0,"pct":79.97,"category_id":"casa","color_index":0},
      {"id":"cat:alquiler","name":"Alquiler","kind":"category","value":800.0,"pct":63.97,"category_id":"alquiler","color_index":0},
      {"id":"cat:casa:other","name":"Otros","kind":"category","value":200.0,"pct":15.99,"category_id":null,"color_index":0},
      {"id":"group:none","name":"Sin categoría","kind":"group","value":250.5,"pct":20.03,"category_id":null,"color_index":9}
     ],
     "links":[
      {"source":"src:nomina","target":"income","value":1000.0},
      {"source":"deficit","target":"income","value":250.5},
      {"source":"income","target":"group:casa","value":1000.0},
      {"source":"group:casa","target":"cat:alquiler","value":800.0},
      {"source":"group:casa","target":"cat:casa:other","value":200.0},
      {"source":"income","target":"group:none","value":250.5}
     ]}
    """

    private func decode(_ text: String) throws -> CashflowReport {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(CashflowReport.self, from: Data(text.utf8))
    }

    func testDecodesDeficitReport() throws {
        let report = try decode(deficitJSON)
        XCTAssertEqual(report.month, "2026-10")
        XCTAssertEqual(report.savings, -250.5)
        XCTAssertEqual(report.nodes.count, 7)
        XCTAssertEqual(report.nodes[1].kind, .deficit)
        XCTAssertEqual(report.nodes[2].name, "Disponible")
        XCTAssertEqual(report.nodes[0].categoryId, "nomina")
        XCTAssertNil(report.nodes[0].colorIndex)
        XCTAssertEqual(report.nodes[3].colorIndex, 0)
        XCTAssertEqual(report.links[1], CashflowLink(source: "deficit", target: "income", value: 250.5))
        XCTAssertNil(report.savingsNode)
        XCTAssertEqual(report.sources.map(\.id), ["src:nomina", "deficit"])
        XCTAssertEqual(report.groups.map(\.id), ["group:casa", "group:none"])
        XCTAssertEqual(report.children(of: "group:casa").map(\.id), ["cat:alquiler", "cat:casa:other"])
        XCTAssertEqual(report.savingsRate ?? 0, -25.05, accuracy: 0.001)
        XCTAssertEqual(report.deepestColumnSize, 2)
    }

    func testDecodesEmptyMonth() throws {
        let report = try decode(#"{"month":"2026-01","income":0.0,"expense":0.0,"savings":0.0,"nodes":[],"links":[]}"#)
        XCTAssertTrue(report.nodes.isEmpty)
        XCTAssertNil(report.savingsRate)
        XCTAssertTrue(SankeyLayout.make(report, width: 760, height: 320).nodes.isEmpty)
    }

    func testClientHitsCashflowEndpoint() async throws {
        let mock = MockTransport([HTTPResponse(status: 200, data: Data(deficitJSON.utf8))])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        let report = try await client.cashflow(month: "2026-10")
        XCTAssertEqual(report.nodes.first?.name, "Nómina")
        XCTAssertEqual(mock.requests[0].url.absoluteString, "https://x.test/api/v1/reports/cashflow?month=2026-10")
    }

    func testTones() throws {
        let report = try decode(deficitJSON)
        XCTAssertEqual(Cashflow.tone(report.nodes[0]), .income)
        XCTAssertEqual(Cashflow.tone(report.nodes[1]), .deficit)
        XCTAssertEqual(Cashflow.tone(report.nodes[2]), .income)
        XCTAssertEqual(Cashflow.tone(report.nodes[6]), .chart(1))
        XCTAssertEqual(Cashflow.tone(CashflowReport.preview.savingsNode!), .savings)
        XCTAssertEqual(Cashflow.linkTone(report.links[0], in: report), .income)
        XCTAssertEqual(Cashflow.linkTone(report.links[1], in: report), .deficit)
        XCTAssertEqual(Cashflow.linkTone(report.links[3], in: report), .chart(0))
    }

    func testFormatPct() {
        XCTAssertEqual(Cashflow.formatPct(9.38), "9,4%")
        XCTAssertEqual(Cashflow.formatPct(5.0), "5%")
        XCTAssertEqual(Cashflow.formatPct(0), "0%")
        XCTAssertEqual(Cashflow.formatPct(23.44), "23%")
        XCTAssertEqual(Cashflow.formatPct(100), "100%")
    }

    func testFocusOnNodeFollowsWholePath() {
        let links = CashflowReport.preview.links
        let active = Cashflow.focusedLinks(links, focus: .node("group:casa"))
        XCTAssertEqual(active, [0, 1, 2, 3, 4, 5])
        let nodes = Cashflow.focusedNodes(links, active: active, focus: .node("group:casa"))
        XCTAssertEqual(nodes, ["src:nomina", "src:extra", "income", "group:casa", "cat:alquiler", "cat:luz", "cat:casa:other"])
    }

    func testFocusOnLinkFollowsOnlyItsBranch() {
        let links = CashflowReport.preview.links
        let active = Cashflow.focusedLinks(links, focus: .link(7))
        XCTAssertEqual(active, [0, 1, 6, 7])
        XCTAssertNil(Cashflow.focusedLinks(links, focus: .link(99)))
        XCTAssertNil(Cashflow.focusedLinks(links, focus: nil))
        XCTAssertNil(Cashflow.focusedNodes(links, active: nil, focus: nil))
    }

    func testToggleFocus() {
        XCTAssertEqual(Cashflow.toggle(nil, with: .node("income")), .node("income"))
        XCTAssertNil(Cashflow.toggle(.node("income"), with: .node("income")))
        XCTAssertEqual(Cashflow.toggle(.node("income"), with: .link(2)), .link(2))
        XCTAssertNil(Cashflow.toggle(.link(2), with: nil))
    }

    func testLayoutColumnsAndBounds() {
        let report = CashflowReport.preview
        let config = SankeyConfig()
        let size = config.size(for: report, availableWidth: 375)
        XCTAssertEqual(size.width, 760)
        XCTAssertEqual(size.height, 320)
        let layout = SankeyLayout.make(report, width: size.width, height: size.height, config: config)
        XCTAssertEqual(layout.nodes.count, report.nodes.count)
        XCTAssertEqual(layout.links.count, report.links.count)
        XCTAssertEqual(layout.node("src:nomina")?.column, 0)
        XCTAssertEqual(layout.node("income")?.column, 1)
        XCTAssertEqual(layout.node("savings")?.column, 2)
        XCTAssertEqual(layout.node("cat:super")?.column, 3)
        XCTAssertEqual(layout.node("src:nomina")?.x, 120)
        XCTAssertEqual(layout.node("cat:super")?.maxX ?? 0, 760 - 150, accuracy: 0.001)
        XCTAssertEqual(layout.node("src:nomina")?.labelSide, .leading)
        XCTAssertEqual(layout.node("income")?.labelSide, .trailing)
        XCTAssertEqual(layout.node("cat:super")?.labelSide, .trailing)
        for node in layout.nodes {
            XCTAssertGreaterThanOrEqual(node.y, 12 - 0.001, node.id)
            XCTAssertLessThanOrEqual(node.maxY, 320 - 12 + 0.001, node.id)
        }
    }

    func testLayoutKeepsOrderWithoutOverlapAndProportionalHeights() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        for column in 0..<4 {
            let frames = layout.nodes.filter { $0.column == column }
            for (a, b) in zip(frames, frames.dropFirst()) {
                XCTAssertLessThanOrEqual(a.maxY + 22, b.y + 0.001, "\(a.id) → \(b.id)")
            }
        }
        let income = layout.node("income")!
        let casa = layout.node("group:casa")!
        XCTAssertEqual(casa.height / income.height, 1200.0 / 3200.0, accuracy: 0.001)
    }

    func testLinksStackOnBothEnds() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        let income = layout.node("income")!
        let incoming = layout.links.filter { report.links[$0.index].target == "income" }
        XCTAssertEqual(incoming.first!.targetY - incoming.first!.width / 2, income.y, accuracy: 0.001)
        XCTAssertEqual(incoming.last!.targetY + incoming.last!.width / 2, income.maxY, accuracy: 0.001)
        let outgoing = layout.links.filter { report.links[$0.index].source == "income" }
        let outgoingWidth = outgoing.reduce(0) { $0 + $1.width }
        XCTAssertEqual(outgoingWidth, income.height, accuracy: 0.001)
        for link in layout.links {
            XCTAssertEqual(link.sourceX, layout.node(report.links[link.index].source)!.maxX)
            XCTAssertEqual(link.targetX, layout.node(report.links[link.index].target)!.x)
        }
    }

    func testCategoriesSitNearTheirGroup() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        let alquiler = layout.node("cat:alquiler")!
        let restaurantes = layout.node("cat:restaurantes")!
        XCTAssertLessThan(alquiler.y, restaurantes.y)
        let link = layout.links.first { report.links[$0.index].target == "cat:alquiler" }!
        XCTAssertEqual(link.targetY, alquiler.y + link.width / 2, accuracy: 0.001)
    }

    func testDeficitLayoutPlacesDisponibleInTheMiddle() throws {
        let report = try decode(deficitJSON)
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        XCTAssertEqual(layout.node("deficit")?.column, 0)
        XCTAssertEqual(layout.node("income")?.column, 1)
        XCTAssertEqual(layout.node("group:none")?.column, 2)
        XCTAssertEqual(layout.node("group:none")?.labelSide, .trailing)
    }

    func testLayoutWithoutCategoriesUsesThreeColumns() {
        let report = CashflowReport(
            month: "2026-11", income: 100, expense: 60, savings: 40,
            nodes: [
                CashflowNode(id: "src:none", name: "Sin categoría", kind: .source, value: 100, pct: 100),
                CashflowNode(id: "income", name: "Ingresos", kind: .income, value: 100, pct: 100),
                CashflowNode(id: "group:none", name: "Sin categoría", kind: .group, value: 60, pct: 60, colorIndex: 0),
                CashflowNode(id: "savings", name: "Ahorro", kind: .savings, value: 40, pct: 40),
            ],
            links: [
                CashflowLink(source: "src:none", target: "income", value: 100),
                CashflowLink(source: "income", target: "group:none", value: 60),
                CashflowLink(source: "income", target: "savings", value: 40),
            ]
        )
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        XCTAssertEqual(layout.node("savings")?.column, 2)
        XCTAssertEqual(layout.node("savings")?.maxX ?? 0, 610, accuracy: 0.001)
    }

    func testHitTesting() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 320)
        let income = layout.node("income")!
        XCTAssertEqual(layout.hit(x: income.x + 2, y: income.midY), .node("income"))
        let link = layout.links[7]
        let middle = link.point(at: 0.5)
        XCTAssertEqual(layout.hit(x: middle.x, y: middle.y), .link(7))
        XCTAssertNil(layout.hit(x: 2, y: 2))
        XCTAssertEqual(link.centerY(atX: link.sourceX) ?? 0, link.sourceY, accuracy: 0.01)
        XCTAssertEqual(link.centerY(atX: link.targetX) ?? 0, link.targetY, accuracy: 0.01)
        XCTAssertNil(link.centerY(atX: link.targetX + 1))
    }
}
