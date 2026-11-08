import XCTest
import FinanceKit
@testable import GymKit

final class GymKitTests: XCTestCase {
    func testMonthGridStartsOnMondayAndMarksToday() {
        let today = Day(key: "2026-11-08")!
        let weeks = MonthGrid.weeks(month: today, today: today, sessions: [])
        XCTAssertEqual(weeks.first?.first?.day.key, "2026-10-26")
        XCTAssertEqual(weeks.count, 6)
        XCTAssertTrue(weeks.flatMap { $0 }.contains { $0.isToday && $0.day == today })
        XCTAssertFalse(weeks[0][0].inMonth)
        XCTAssertTrue(weeks[0][6].inMonth)
    }

    func testMonthGridCountsSessionsPerDay() {
        let today = Day(key: "2026-11-08")!
        let sessions = [
            CalendarSession(id: "1", day: "2026-11-03T08:00:00", routineName: "Empuje"),
            CalendarSession(id: "2", day: "2026-11-03", routineName: nil),
        ]
        let cell = MonthGrid.weeks(month: today, today: today, sessions: sessions).flatMap { $0 }.first { $0.day.key == "2026-11-03" }
        XCTAssertEqual(cell?.sessionCount, 2)
    }

    func testMockHomeIsConsistentWithToday() async throws {
        let today = Day(key: "2026-11-08")!
        let home = try await MockGymRepository().home(today: today)
        XCTAssertEqual(home.recurring.count, 5)
        XCTAssertEqual(home.recurringTotal, home.recurring.filter { $0.status != .skipped }.count)
        XCTAssertEqual(home.weeklyVolume.count, 8)
        XCTAssertEqual(home.weeklyVolume.last?.start, "2026-11-02")
        XCTAssertTrue(home.recurring.allSatisfy { $0.status != .pending })
    }

    func testDecodesContractJSON() throws {
        let json = """
        {"calendar":[{"id":"s1","day":"2026-11-03","routine_name":"Empuje"}],
         "recurring":[{"routine_id":"r1","name":"Empuje","weekday":0,"exercise_count":4,"status":"done","done_day":"2026-11-02","avg_minutes":55,"last_day":null}],
         "weekly_volume":[{"start":"2026-11-02","volume":1200.5}],
         "streak":3,
         "records":[{"id":"p1","exercise":"Press banca","weight_kg":82.5,"reps":6,"day":"2026-11-05"}]}
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let home = try decoder.decode(GymHome.self, from: Data(json.utf8))
        XCTAssertEqual(home.recurring.first?.status, .done)
        XCTAssertEqual(home.recurring.first?.id, "r1:0")
        XCTAssertEqual(home.records.first?.weightKg, 82.5)
        XCTAssertEqual(home.calendar.first?.routineName, "Empuje")
    }

    func testRoutinesTotals() async throws {
        let routines = try await MockGymRepository().routines()
        XCTAssertEqual(routines.first?.totalSets, 14)
    }
}
