import XCTest
@testable import FinanceKit

final class CashflowTests: XCTestCase {
    private let deficitJSON = """
    {"month":null,"date_from":"2026-10-01","date_to":"2026-10-31","total":1250.5,"income":1000.0,"expense":1250.5,"savings":-250.5,
     "nodes":[
      {"id":"src:nomina","name":"Nómina","kind":"source","value":1000.0,"pct":79.97,"category_id":"nomina","color_index":null,"color":null,"zoom":null},
      {"id":"deficit","name":"Desde ahorros","kind":"deficit","value":250.5,"pct":20.03,"category_id":null,"color_index":null,"color":null,"zoom":null},
      {"id":"income","name":"Disponible","kind":"income","value":1250.5,"pct":100.0,"category_id":null,"color_index":null,"color":null,"zoom":null},
      {"id":"group:casa","name":"Casa","kind":"group","value":1000.0,"pct":79.97,"category_id":"casa","color_index":0,"color":null,"zoom":"cat:casa"},
      {"id":"cat:alquiler","name":"Alquiler","kind":"category","value":800.0,"pct":63.97,"category_id":"alquiler","color_index":0,"color":null,"zoom":null},
      {"id":"cat:casa:other","name":"Otros casa","kind":"category","value":200.0,"pct":15.99,"category_id":null,"color_index":0,"color":null,"zoom":null},
      {"id":"group:none","name":"Sin categoría","kind":"group","value":250.5,"pct":20.03,"category_id":null,"color_index":9,"color":null,"zoom":null}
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

    private let accountJSON = """
    {"month":"2026-11","date_from":null,"date_to":null,"total":900.0,"income":0.0,"expense":900.0,"savings":-900.0,
     "nodes":[
      {"id":"expense","name":"Gastos","kind":"expense","value":900.0,"pct":100.0,"category_id":null,"color_index":null,"color":null,"zoom":null},
      {"id":"account:a1","name":"BBVA","kind":"account","value":900.0,"pct":100.0,"category_id":null,"color_index":null,"color":"#b07a72","zoom":"account:a1"},
      {"id":"group:casa","name":"Casa","kind":"group","value":900.0,"pct":100.0,"category_id":"casa","color_index":0,"color":null,"zoom":"cat:casa"},
      {"id":"x","name":"Nuevo","kind":"wormhole","value":0.0,"pct":0.0,"category_id":null,"color_index":null,"color":null,"zoom":null}
     ],
     "links":[
      {"source":"expense","target":"account:a1","value":900.0},
      {"source":"account:a1","target":"group:casa","value":900.0}
     ]}
    """

    private func decode(_ text: String) throws -> CashflowReport {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(CashflowReport.self, from: Data(text.utf8))
    }

    func testDecodesDeficitReport() throws {
        let report = try decode(deficitJSON)
        XCTAssertNil(report.month)
        XCTAssertEqual(report.dateFrom, "2026-10-01")
        XCTAssertEqual(report.dateTo, "2026-10-31")
        XCTAssertEqual(report.total, 1250.5)
        XCTAssertEqual(report.savings, -250.5)
        XCTAssertEqual(report.nodes[1].kind, .deficit)
        XCTAssertEqual(report.nodes[0].categoryId, "nomina")
        XCTAssertEqual(report.nodes[3].zoom, "cat:casa")
        XCTAssertEqual(report.nodes[3].colorIndex, 0)
        XCTAssertFalse(report.nodes[3].canOpen)
        XCTAssertTrue(report.nodes[4].canOpen)
        XCTAssertFalse(report.nodes[5].canOpen)
        XCTAssertEqual(report.sources.map(\.id), ["src:nomina", "deficit"])
        XCTAssertEqual(report.groups.map(\.id), ["group:casa", "group:none"])
        XCTAssertEqual(report.children(of: "group:casa").map(\.id), ["cat:alquiler", "cat:casa:other"])
        XCTAssertEqual(report.savingsRate ?? 0, -25.05, accuracy: 0.001)
        XCTAssertEqual(report.columnSizes, [2, 1, 2, 2])
        XCTAssertEqual(report.deepestColumnSize, 2)
    }

    func testDecodesAccountsAndUnknownKinds() throws {
        let report = try decode(accountJSON)
        XCTAssertEqual(report.nodes[1].kind, .account)
        XCTAssertEqual(report.nodes[1].color, "#b07a72")
        XCTAssertEqual(report.nodes[3].kind, .unknown)
        XCTAssertEqual(Cashflow.tone(report.nodes[0]), .expense)
        XCTAssertEqual(Cashflow.tone(report.nodes[1]), .custom("#b07a72"))
        XCTAssertEqual(Cashflow.linkTone(report.links[0], in: report), .custom("#b07a72"))
        XCTAssertEqual(Cashflow.linkTone(report.links[1], in: report), .chart(0))
        XCTAssertEqual(report.share(of: "group:casa")?.parent, "BBVA")
        XCTAssertEqual(report.share(of: "group:casa")?.pct ?? 0, 100, accuracy: 0.001)
        XCTAssertNil(report.share(of: "account:a1"))
    }

    func testDecodesEmptyReportWithoutTotal() throws {
        let report = try decode(#"{"month":"2026-01","income":0.0,"expense":0.0,"savings":0.0,"nodes":[],"links":[]}"#)
        XCTAssertEqual(report.total, 0)
        XCTAssertNil(report.savingsRate)
        XCTAssertEqual(report.deepestColumnSize, 1)
        XCTAssertTrue(SankeyLayout.make(report, width: 760, height: 340).nodes.isEmpty)
    }

    func testQueryMatchesWebParameters() {
        let settings = CashflowSettings()
        XCTAssertEqual(CashflowQuery(period: .month("2026-10"), settings: settings).queryItems, [URLQueryItem(name: "month", value: "2026-10")])
        XCTAssertEqual(CashflowQuery(period: .all, settings: settings).queryItems, [URLQueryItem(name: "all_time", value: "true")])
        let full = CashflowQuery(
            period: .span(from: Day(year: 2026, month: 9, day: 1), to: Day(year: 2026, month: 11, day: 29)),
            settings: CashflowSettings(groupBy: .account, view: .expense, exclude: ["c1", "c2"], hiddenAccounts: ["a3"], excludeProperty: true),
            accounts: ["a1", "a2"],
            focus: "account:a1"
        )
        XCTAssertEqual(full.queryItems.map { "\($0.name)=\($0.value ?? "")" }, [
            "date_from=2026-09-01", "date_to=2026-11-29", "group_by=account", "view=expense",
            "focus=account:a1", "exclude=c1,c2", "accounts=a1,a2", "exclude_property=true",
        ])
    }

    func testClientHitsCashflowEndpoint() async throws {
        let mock = MockTransport([HTTPResponse(status: 200, data: Data(deficitJSON.utf8))])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        let query = CashflowQuery(period: .month("2026-10"), settings: CashflowSettings(view: .income))
        let report = try await client.cashflowReport(query)
        XCTAssertEqual(report.nodes.first?.name, "Nómina")
        XCTAssertEqual(mock.requests[0].url.absoluteString, "https://x.test/api/v1/reports/cashflow?month=2026-10&view=income")
    }

    func testPeriodFromHomeRange() {
        let today = Day(year: 2026, month: 11, day: 29)
        XCTAssertEqual(CashflowPeriod.from(range: .month, today: today), .span(from: Day(year: 2026, month: 11, day: 1), to: today))
        XCTAssertEqual(CashflowPeriod.from(range: .all, today: today), .all)
        XCTAssertEqual(CashflowPeriod.month("2026-02").bounds?.to, Day(year: 2026, month: 2, day: 28))
    }

    func testSettingsRoundTripAndFilters() {
        let raw = #"{"groupBy":"group","view":"income","exclude":["c1"],"hiddenAccounts":[],"excludeProperty":true}"#
        let settings = CashflowSettings.decode(raw)
        XCTAssertEqual(settings.groupBy, .group)
        XCTAssertEqual(settings.view, .income)
        XCTAssertEqual(settings.filterCount, 2)
        XCTAssertEqual(CashflowSettings.decode(settings.encoded), settings)
        XCTAssertEqual(CashflowSettings.decode("basura"), CashflowSettings())
        XCTAssertEqual(CashflowSettings.decode(#"{"view":"expense"}"#).view, .expense)
        XCTAssertEqual(settings.cleared.filterCount, 0)
        XCTAssertEqual(settings.cleared.view, .income)
        XCTAssertEqual(settings.togglingCategory("c1").exclude, [])
        XCTAssertEqual(settings.togglingCategory("c2").exclude, ["c1", "c2"])
        let active = ["a1", "a2"]
        let hidden = settings.togglingAccount("a1", active: active)
        XCTAssertEqual(hidden.hiddenAccounts, ["a1"])
        XCTAssertEqual(hidden.includedAccounts(active: active), ["a2"])
        XCTAssertEqual(hidden.togglingAccount("a2", active: active), hidden)
        XCTAssertEqual(settings.includedAccounts(active: active), [])
    }

    func testMovementsFilterFollowsPeriodAndAccountZoom() throws {
        let report = try decode(deficitJSON)
        let alquiler = report.nodes[4]
        let month = try XCTUnwrap(CashflowMovements.make(node: alquiler, period: .month("2026-10"), focus: "account:a1"))
        XCTAssertEqual(month.categoryId, "alquiler")
        XCTAssertEqual(month.accountId, "a1")
        let filters = month.historyFilters
        XCTAssertEqual(filters.range, .custom)
        XCTAssertEqual(filters.customFrom, Day(year: 2026, month: 10, day: 1))
        XCTAssertEqual(filters.customTo, Day(year: 2026, month: 10, day: 31))
        XCTAssertEqual(filters.accountId, "a1")
        let all = try XCTUnwrap(CashflowMovements.make(node: alquiler, period: .all, focus: "cat:casa"))
        XCTAssertNil(all.accountId)
        XCTAssertEqual(all.historyFilters.range, .all)
        XCTAssertNil(CashflowMovements.make(node: report.nodes[3], period: .all, focus: nil))
        XCTAssertNil(CashflowMovements.make(node: report.nodes[5], period: .all, focus: nil))
    }

    func testTones() throws {
        let report = try decode(deficitJSON)
        XCTAssertEqual(Cashflow.tone(report.nodes[0]), .income)
        XCTAssertEqual(Cashflow.tone(report.nodes[1]), .deficit)
        XCTAssertEqual(Cashflow.tone(report.nodes[2]), .income)
        XCTAssertEqual(Cashflow.tone(report.nodes[6]), .chart(1))
        XCTAssertEqual(Cashflow.tone(CashflowReport.preview.savingsNode!), .savings)
        XCTAssertEqual(Cashflow.tone(CashflowNode(id: "focus", name: "Casa", kind: .focus, value: 1, pct: 100)), .neutral)
        XCTAssertEqual(Cashflow.linkTone(report.links[0], in: report), .income)
        XCTAssertEqual(Cashflow.linkTone(report.links[1], in: report), .deficit)
        XCTAssertEqual(Cashflow.linkTone(report.links[2], in: report), .chart(0))
        XCTAssertEqual(Cashflow.linkTone(report.links[3], in: report), .chart(0))
    }

    func testFormatAmountMatchesWeb() {
        XCTAssertEqual(Cashflow.formatAmount(3165), "3.165\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(3165.6), "3.166\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(1234567), "1.234.567\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(100), "100\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(99.5), "99,50\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(7.05), "7,05\u{00A0}€")
        XCTAssertEqual(Cashflow.formatAmount(0), "0,00\u{00A0}€")
    }

    func testFormatPct() {
        XCTAssertEqual(Cashflow.formatPct(9.38), "9,4%")
        XCTAssertEqual(Cashflow.formatPct(5.0), "5%")
        XCTAssertEqual(Cashflow.formatPct(0), "0%")
        XCTAssertEqual(Cashflow.formatPct(23.44), "23%")
        XCTAssertEqual(Cashflow.formatPct(37.5), "38%")
        XCTAssertEqual(Cashflow.formatPct(100), "100%")
    }

    func testSpanLabel() {
        XCTAssertEqual(Cashflow.spanLabel(from: nil, to: nil), "Todo el histórico")
        let today = Day(year: 2026, month: 11, day: 29)
        XCTAssertEqual(Cashflow.spanLabel(from: today, to: today), "29 nov 2026")
        XCTAssertEqual(Cashflow.spanLabel(from: Day(year: 2026, month: 9, day: 1), to: today), "1 sept – 29 nov 2026")
        XCTAssertEqual(Cashflow.spanLabel(from: Day(year: 2025, month: 12, day: 1), to: today), "1 dic 2025 – 29 nov 2026")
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
        XCTAssertEqual(Cashflow.focusedLinks(links, focus: .link(7)), [0, 1, 6, 7])
        XCTAssertNil(Cashflow.focusedLinks(links, focus: .link(99)))
        XCTAssertNil(Cashflow.focusedLinks(links, focus: nil))
        XCTAssertNil(Cashflow.focusedNodes(links, active: nil, focus: nil))
    }

    func testToggleFocusAndClip() {
        XCTAssertEqual(Cashflow.toggle(nil, with: .node("income")), .node("income"))
        XCTAssertNil(Cashflow.toggle(.node("income"), with: .node("income")))
        XCTAssertEqual(Cashflow.toggle(.node("income"), with: .link(2)), .link(2))
        XCTAssertNil(Cashflow.toggle(.link(2), with: nil))
        XCTAssertEqual(Cashflow.clip("Restaurantes"), "Restaurantes")
        XCTAssertEqual(Cashflow.clip("Suscripciones y servicios digitales"), "Suscripciones y servi…")
    }

    func testLayoutMatchesRechartsOutput() {
        let report = CashflowReport.preview
        XCTAssertEqual(SankeyConfig.height(for: report), 340)
        let layout = SankeyLayout.make(report, width: 760, height: 340)
        let expected: [String: (x: Double, y: Double, h: Double)] = [
            "src:nomina": (120, 145.842, 101.5),
            "src:extra": (120, 281.342, 10.5),
            "income": (280, 145.873, 112),
            "group:casa": (440, 137.482, 42),
            "cat:alquiler": (600, 12, 31.5),
            "cat:luz": (600, 77.5, 6.3),
            "cat:casa:other": (600, 117.8, 4.2),
            "group:comida": (440, 213.482, 26.25),
            "cat:super": (600, 156, 18.2),
            "cat:restaurantes": (600, 208.2, 8.05),
            "group:ocio": (600, 250.25, 17.5),
            "savings": (600, 301.75, 26.25),
        ]
        for (id, value) in expected {
            let frame = layout.node(id)!
            XCTAssertEqual(frame.x, value.x, accuracy: 0.01, id)
            XCTAssertEqual(frame.y, value.y, accuracy: 0.01, id)
            XCTAssertEqual(frame.height, value.h, accuracy: 0.01, id)
        }
        let sourceOffsets = [0, 0, 0, 0, 31.5, 37.8, 42, 0, 18.2, 68.25, 85.75]
        let targetOffsets = [0, 101.5, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        for link in layout.links {
            let l = report.links[link.index]
            let source = layout.node(l.source)!
            let target = layout.node(l.target)!
            XCTAssertEqual(link.sourceY - link.width / 2 - source.y, sourceOffsets[link.index], accuracy: 0.01)
            XCTAssertEqual(link.targetY - link.width / 2 - target.y, targetOffsets[link.index], accuracy: 0.01)
            XCTAssertEqual(link.sourceX, source.maxX)
            XCTAssertEqual(link.targetX, target.x)
        }
        XCTAssertEqual(layout.columns, 4)
        XCTAssertEqual(layout.node("src:nomina")?.labelSide, .leading)
        XCTAssertEqual(layout.node("income")?.labelSide, .trailing)
        XCTAssertEqual(layout.node("savings")?.isSink, true)
    }

    func testDeficitColumnsByDepth() throws {
        let report = try decode(deficitJSON)
        let layout = SankeyLayout.make(report, width: 760, height: 340)
        XCTAssertEqual(layout.node("deficit")?.column, 0)
        XCTAssertEqual(layout.node("income")?.column, 1)
        XCTAssertEqual(layout.node("group:casa")?.column, 2)
        XCTAssertEqual(layout.node("group:none")?.column, 3)
    }

    func testHitTesting() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 340)
        let income = layout.node("income")!
        XCTAssertEqual(layout.hit(x: income.x + 2, y: income.midY), .node("income"))
        let link = layout.links[2]
        let middle = link.point(at: 0.5)
        XCTAssertEqual(layout.hit(x: middle.x, y: middle.y), .link(2))
        XCTAssertNil(layout.hit(x: 2, y: 2))
        XCTAssertEqual(link.centerY(atX: link.sourceX) ?? 0, link.sourceY, accuracy: 0.01)
        XCTAssertNil(link.centerY(atX: link.targetX + 1))
        XCTAssertEqual(layout.labelHit(x: income.maxX + 20, y: income.midY) { _ in 60 }, "income")
    }

    func testLabelWinsOverLinksLeavingItsNode() {
        let report = CashflowReport.preview
        let layout = SankeyLayout.make(report, width: 760, height: 340)
        let casa = layout.node("group:casa")!
        let x = casa.maxX + 30
        let y = casa.midY
        if case .link = layout.hit(x: x, y: y) {} else { XCTFail("sin etiquetas debería tocarse un tramo") }
        XCTAssertEqual(layout.hit(x: x, y: y) { _ in 80 }, .node("group:casa"))
        XCTAssertEqual(layout.hit(x: casa.maxX + 200, y: y) { _ in 80 }.map { $0 == .node("group:casa") }, false)
    }

    func testCarouselMatchesWeb() {
        XCTAssertNil(SankeyCarousel.make(boxWidth: 700, columns: 4))
        XCTAssertNil(SankeyCarousel.make(boxWidth: 375, columns: 2))
        let carousel = SankeyCarousel.make(boxWidth: 343, columns: 4)!
        XCTAssertEqual(carousel.width, 110 + 3 * 183 + 10 + 140)
        XCTAssertEqual(carousel.offsets, [0, 273, 456])
        XCTAssertEqual(carousel.nearest(to: 300), 1)
        XCTAssertEqual(carousel.target(from: 0, predicted: 900), 273)
        XCTAssertEqual(carousel.target(from: 273, predicted: 100), 0)
        XCTAssertEqual(carousel.target(from: 273, predicted: 290), 273)
    }

    func testZoomTransforms() {
        let box = ZoomBox(x: 100, y: 50, w: 10, h: 40, stageWidth: 400, stageHeight: 340)
        let grow = ZoomTransform.grow(box)
        XCTAssertEqual(grow.scale, 5.95, accuracy: 0.001)
        XCTAssertEqual(grow.tx + grow.scale * 105, 200, accuracy: 0.001)
        XCTAssertEqual(grow.ty + grow.scale * 70, 170, accuracy: 0.001)
        let shrink = ZoomTransform.shrink(box)
        XCTAssertEqual(shrink.scale, 40.0 / 340, accuracy: 0.001)
        XCTAssertEqual(shrink.tx + shrink.scale * 200, 105, accuracy: 0.001)
        XCTAssertEqual(ZoomMotion.ease(0), 0)
        XCTAssertEqual(ZoomMotion.ease(1), 1)
        XCTAssertGreaterThan(ZoomMotion.ease(0.3), 0.6)
        XCTAssertEqual(ZoomMotion.leaving(0, to: grow).opacity, 1)
        XCTAssertEqual(ZoomMotion.leaving(0.6, to: grow).opacity, 0, accuracy: 0.001)
        XCTAssertEqual(ZoomMotion.leaving(1, to: grow).transform, grow)
        XCTAssertEqual(ZoomMotion.entering(0, from: shrink).transform, shrink)
        XCTAssertEqual(ZoomMotion.entering(1, from: shrink).transform, .identity)
        XCTAssertEqual(ZoomMotion.entering(0.5, from: shrink).opacity, 1, accuracy: 0.001)
    }

    func testNewLevelIsBornWhereTheNodeIsSeen() {
        let box = ZoomBox(x: 100, y: 50, w: 10, h: 40, stageWidth: 400, stageHeight: 340)
        let grow = ZoomTransform.grow(box)
        let shrink = ZoomTransform.shrink(box)
        let start = ZoomMotion.approached(elapsed: 0.4, to: grow)
        let begin = ZoomMotion.cross(0, from: start, exit: grow, enter: shrink)
        XCTAssertEqual(begin.ghost, start)
        XCTAssertEqual(begin.ghostOpacity, 1)
        XCTAssertEqual(begin.enteringOpacity, 0)
        let seen = start.then(shrink)
        XCTAssertEqual(begin.entering.scale, seen.scale, accuracy: 0.0001)
        XCTAssertEqual(begin.entering.tx, seen.tx, accuracy: 0.0001)
        let center = (x: box.x + box.w / 2, y: box.y + box.h / 2)
        let stageCenterNow = (x: seen.tx + seen.scale * 200, y: seen.ty + seen.scale * 170)
        let nodeCenterNow = (x: start.tx + start.scale * center.x, y: start.ty + start.scale * center.y)
        XCTAssertEqual(stageCenterNow.x, nodeCenterNow.x, accuracy: 0.0001)
        XCTAssertEqual(stageCenterNow.y, nodeCenterNow.y, accuracy: 0.0001)
        let end = ZoomMotion.cross(1, from: start, exit: grow, enter: shrink)
        XCTAssertEqual(end.entering, .identity)
        XCTAssertEqual(end.ghost, grow)
        XCTAssertEqual(end.ghostOpacity, 0)
        XCTAssertEqual(end.enteringOpacity, 1)
        let middle = ZoomMotion.cross(0.4, from: start, exit: grow, enter: shrink)
        XCTAssertGreaterThan(middle.ghostOpacity, 0.2)
        XCTAssertGreaterThan(middle.enteringOpacity, 0.5)
    }

    func testApproachStartsAtOnceAndLeavingContinuesFromIt() {
        let box = ZoomBox(x: 100, y: 50, w: 10, h: 40, stageWidth: 400, stageHeight: 340)
        let grow = ZoomTransform.grow(box)
        XCTAssertEqual(ZoomMotion.approachDuration, 1.36, accuracy: 0.0001)
        XCTAssertEqual(ZoomMotion.approached(elapsed: 0, to: grow), .identity)
        XCTAssertEqual(ZoomMotion.approached(elapsed: 5, to: grow), grow)
        let midway = ZoomMotion.approached(elapsed: 0.68, to: grow)
        XCTAssertEqual(midway.scale, 1 + (grow.scale - 1) * 0.5, accuracy: 0.01)
        let start = ZoomMotion.leaving(0, from: midway, to: grow)
        XCTAssertEqual(start.transform, midway)
        XCTAssertEqual(start.opacity, 1)
        XCTAssertEqual(ZoomMotion.leaving(1, from: midway, to: grow).transform, grow)
    }
}
