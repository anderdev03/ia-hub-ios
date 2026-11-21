import XCTest
import FinanceKit
@testable import GymKit

final class ActivityTests: XCTestCase {
    private let today = Day(key: "2026-11-21")!

    private func day(_ key: String, level: Int = 2, sessions: Int = 1) -> GymActivityDay {
        GymActivityDay(day: key, sessions: sessions, sets: 12, volumeKg: 4800, level: level)
    }

    func testHomeDecodesActivityFields() throws {
        let json = #"{"calendar":[],"recurring":[],"weekly_volume":[],"streak":2,"records":[],"activity_from":"2025-11-17","activity":[{"day":"2026-11-20","sessions":1,"sets":14,"volume_kg":5200.5,"level":3}],"activity_years":[2026,2025]}"#
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        let home = try d.decode(GymHome.self, from: Data(json.utf8))
        XCTAssertEqual(home.activityFrom, "2025-11-17")
        XCTAssertEqual(home.activity, [GymActivityDay(day: "2026-11-20", sessions: 1, sets: 14, volumeKg: 5200.5, level: 3)])
        XCTAssertEqual(home.activityYears, [2026, 2025])
    }

    func testHomeDecodesOldServerWithoutActivity() throws {
        let json = #"{"calendar":[],"recurring":[],"weekly_volume":[],"streak":2,"records":[]}"#
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        let home = try d.decode(GymHome.self, from: Data(json.utf8))
        XCTAssertNil(home.activityFrom)
        XCTAssertTrue(home.activity.isEmpty)
        XCTAssertTrue(home.activityYears.isEmpty)
    }

    func testClientActivityRequestsYear() async throws {
        let rec = Recorder()
        let c = GymClient(
            baseURL: URL(string: "https://example.com/api/mobile")!,
            transport: FakeTransport(recorder: rec) { r in
                if r.url.path.hasSuffix("/auth/login") {
                    return HTTPResponse(status: 200, data: Data(#"{"access_token":"tok","expires_at":"2026-12-16T16:15:44.000Z","user":{"id":"u1","email":"a@b.c","name":"A"}}"#.utf8))
                }
                return HTTPResponse(status: 200, data: Data(#"{"year":2025,"activity_from":"2025-01-01","activity_to":"2025-12-31","activity":[{"day":"2025-03-04","sessions":2,"sets":20,"volume_kg":9000,"level":4}]}"#.utf8))
            }
        )
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        let result = try await c.activity(year: 2025)
        XCTAssertEqual(result.year, 2025)
        XCTAssertEqual(result.activityTo, "2025-12-31")
        XCTAssertEqual(result.activity.first?.level, 4)
        let last = rec.requests.last!
        XCTAssertEqual(last.url.path, "/api/mobile/activity")
        XCTAssertEqual(last.url.query, "year=2025")
        XCTAssertEqual(last.headers["Authorization"], "Bearer tok")
    }

    func testClientActivityInvalidYearIs400() async throws {
        let c = GymClient(
            baseURL: URL(string: "https://example.com/api/mobile")!,
            transport: FakeTransport(recorder: Recorder()) { r in
                if r.url.path.hasSuffix("/auth/login") {
                    return HTTPResponse(status: 200, data: Data(#"{"access_token":"tok","expires_at":"2026-12-16T16:15:44.000Z","user":{"id":"u1","email":"a@b.c","name":"A"}}"#.utf8))
                }
                return HTTPResponse(status: 400, data: Data(#"{"error":"Año no válido"}"#.utf8))
            }
        )
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        do {
            _ = try await c.activity(year: 1)
            XCTFail("debía fallar")
        } catch FinanceError.http(let status, let message) {
            XCTAssertEqual(status, 400)
            XCTAssertEqual(message, "Año no válido")
        }
    }

    func testRollingGridShape() {
        let grid = ActivityGrid.build(year: 2026, today: today, activity: [])
        XCTAssertTrue(grid.isCurrent)
        XCTAssertEqual(grid.weekCount, 53)
        XCTAssertTrue(grid.weeks.allSatisfy { $0.count == 7 })
        XCTAssertEqual(grid.weeks[0][0]?.day.key, "2025-11-17")
        XCTAssertEqual(grid.weeks[0][0]?.day.weekdayMondayFirst, 0)
    }

    func testFutureDaysAreGapsAndTodayMarked() {
        let grid = ActivityGrid.build(year: 2026, today: today, activity: [])
        let last = grid.weeks[52]
        XCTAssertEqual(today.weekdayMondayFirst, 5)
        XCTAssertNotNil(last[5])
        XCTAssertEqual(last[5]?.isToday, true)
        XCTAssertNil(last[6])
        XCTAssertEqual(grid.weeks.flatMap { $0 }.compactMap { $0 }.count, 53 * 7 - 1)
    }

    func testLevelsAreUsedAsIsAndMissingDaysAreZero() {
        let grid = ActivityGrid.build(year: 2026, today: today, activity: [day("2026-11-20", level: 4), day("2026-11-18", level: 1)])
        let cells = grid.weeks.flatMap { $0 }.compactMap { $0 }
        XCTAssertEqual(cells.first { $0.day.key == "2026-11-20" }?.level, 4)
        XCTAssertEqual(cells.first { $0.day.key == "2026-11-18" }?.level, 1)
        XCTAssertEqual(cells.first { $0.day.key == "2026-11-19" }?.level, 0)
        XCTAssertEqual(cells.first { $0.day.key == "2026-11-19" }?.hasActivity, false)
    }

    func testActivityOutsideRangeIsIgnoredInTotal() {
        let grid = ActivityGrid.build(year: 2026, today: today, activity: [day("2025-11-16"), day("2025-11-17"), day("2026-11-21", sessions: 2), day("2026-11-22")])
        XCTAssertEqual(grid.total, 3)
        XCTAssertEqual(grid.summary, "3 entrenamientos en el último año")
    }

    func testSummarySingularAndPastYear() {
        let one = ActivityGrid.build(year: 2026, today: today, activity: [day("2026-05-02")])
        XCTAssertEqual(one.summary, "1 entrenamiento en el último año")
        let past = ActivityGrid.build(year: 2024, today: today, activity: [day("2024-05-02"), day("2025-01-01")])
        XCTAssertEqual(past.summary, "1 entrenamiento en 2024")
    }

    func testPastYearRunsJanuaryToDecember() {
        let grid = ActivityGrid.build(year: 2024, today: today, activity: [])
        XCTAssertFalse(grid.isCurrent)
        XCTAssertEqual(grid.weeks[0][0]?.day.key, "2024-01-01")
        XCTAssertNil(ActivityGrid.build(year: 2025, today: today, activity: []).weeks[0][0])
        let cells = grid.weeks.flatMap { $0 }.compactMap { $0 }
        XCTAssertEqual(cells.count, 366)
        XCTAssertEqual(cells.first?.day.key, "2024-01-01")
        XCTAssertEqual(cells.last?.day.key, "2024-12-31")
        XCTAssertEqual(grid.weekCount, 53)
    }

    func testPastYearStartingMidWeekHasLeadingGaps() {
        let grid = ActivityGrid.build(year: 2025, today: today, activity: [])
        XCTAssertEqual(Day(key: "2025-01-01")!.weekdayMondayFirst, 2)
        XCTAssertNil(grid.weeks[0][0])
        XCTAssertNil(grid.weeks[0][1])
        XCTAssertEqual(grid.weeks[0][2]?.day.key, "2025-01-01")
    }

    func testMonthLabelsDoNotOverlapAndFollowMonths() {
        for year in [2026, 2025, 2024] {
            let grid = ActivityGrid.build(year: year, today: today, activity: [])
            let shown = grid.monthLabels.enumerated().filter { !$0.element.isEmpty }.map(\.offset)
            XCTAssertFalse(shown.isEmpty)
            for (a, b) in zip(shown, shown.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, 3) }
        }
        let past = ActivityGrid.build(year: 2024, today: today, activity: [])
        XCTAssertEqual(past.monthLabels[0], "ene")
        XCTAssertEqual(past.monthLabels.filter { !$0.isEmpty }.count, 12)
    }

    func testRollingFirstWeekLabelDroppedWhenNextWeekChangesMonth() {
        let grid = ActivityGrid.build(year: 2026, today: today, activity: [])
        XCTAssertEqual(grid.monthLabels[0], "")
        XCTAssertEqual(grid.monthLabels[2], "dic")
    }

    func testYearOptionsIncludeCurrentAndSortDescending() {
        XCTAssertEqual(ActivityGrid.years(today: today, activityYears: [2024, 2025]), [2026, 2025, 2024])
        XCTAssertEqual(ActivityGrid.years(today: today, activityYears: []), [2026])
        XCTAssertEqual(ActivityGrid.years(today: today, activityYears: [2026, 2026, 2023]), [2026, 2023])
    }

    func testCellIndexHitTesting() {
        XCTAssertEqual(ActivityGrid.cellIndex(x: 1, y: 1, cell: 5, gap: 2, weeks: 53)?.week, 0)
        let hit = ActivityGrid.cellIndex(x: 15, y: 15, cell: 5, gap: 2, weeks: 53)
        XCTAssertEqual(hit?.week, 2)
        XCTAssertEqual(hit?.weekday, 2)
        XCTAssertNil(ActivityGrid.cellIndex(x: 5.5, y: 1, cell: 5, gap: 2, weeks: 53))
        XCTAssertNil(ActivityGrid.cellIndex(x: 1, y: 7 * 7, cell: 5, gap: 2, weeks: 53))
        XCTAssertNil(ActivityGrid.cellIndex(x: 53 * 7 + 1, y: 1, cell: 5, gap: 2, weeks: 53))
        XCTAssertNil(ActivityGrid.cellIndex(x: -1, y: 1, cell: 5, gap: 2, weeks: 53))
    }

    func testLabels() {
        let cell = ActivityCell(day: Day(key: "2026-11-02")!, level: 3, sessions: 2, sets: 20, volumeKg: 10400.4, isToday: false)
        XCTAssertEqual(ActivityGrid.dayLabel(cell.day), "lun, 2 nov")
        XCTAssertEqual(ActivityGrid.detail(cell), "lun, 2 nov · 2 sesiones · 20 series · 10.400 kg")
        let empty = ActivityCell(day: Day(key: "2026-11-03")!, level: 0, sessions: 0, sets: 0, volumeKg: 0, isToday: false)
        XCTAssertEqual(ActivityGrid.detail(empty), "mar, 3 nov · sin entrenamiento")
        XCTAssertEqual(ActivityGrid.accessibilityLabel(empty), "3 de noviembre de 2026: sin entrenamiento")
        XCTAssertEqual(ActivityGrid.streakLabel(0), "Sin racha")
        XCTAssertEqual(ActivityGrid.streakLabel(1), "1 semana de racha")
        XCTAssertEqual(ActivityGrid.streakLabel(4), "4 semanas de racha")
    }

    func testMockHomeAndYearAreConsistent() async throws {
        let repo = MockGymRepository()
        let home = try await repo.home(today: Day.today())
        XCTAssertFalse(home.activity.isEmpty)
        XCTAssertTrue(home.activity.allSatisfy { (1...4).contains($0.level) && $0.day >= home.activityFrom! })
        XCTAssertEqual(home.activityYears, home.activityYears.sorted(by: >))
        let year = Day.today().year - 1
        let past = try await repo.activity(year: year)
        XCTAssertTrue(past.activity.allSatisfy { $0.day.hasPrefix("\(year)-") })
        XCTAssertEqual(past.activityFrom, "\(year)-01-01")
        do {
            _ = try await repo.activity(year: 5)
            XCTFail("debía fallar")
        } catch FinanceError.http(let status, _) {
            XCTAssertEqual(status, 400)
        }
    }
}
