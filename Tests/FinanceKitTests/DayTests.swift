import XCTest
@testable import FinanceKit

final class DayTests: XCTestCase {
    func testKeyRoundTrip() {
        let d = Day(key: "2026-11-08T10:00:00")!
        XCTAssertEqual(d.key, "2026-11-08")
        XCTAssertEqual(Day(ordinal: d.ordinal), d)
    }

    func testWeekdayMondayFirst() {
        XCTAssertEqual(Day(key: "2026-11-08")!.weekdayMondayFirst, 6)
        XCTAssertEqual(Day(key: "2026-11-02")!.weekdayMondayFirst, 0)
        XCTAssertEqual(Day(key: "1970-01-01")!.weekdayMondayFirst, 3)
    }

    func testAddingDaysCrossesMonthAndYear() {
        XCTAssertEqual(Day(key: "2026-12-30")!.adding(days: 3).key, "2027-01-02")
        XCTAssertEqual(Day(key: "2024-03-01")!.adding(days: -1).key, "2024-02-29")
    }

    func testFirstOfMonthOffset() {
        XCTAssertEqual(Day(key: "2026-01-15")!.firstOfMonth(offset: -2).key, "2025-11-01")
        XCTAssertEqual(Day(key: "2026-11-30")!.firstOfMonth(offset: 2).key, "2027-01-01")
    }

    func testRangeBounds() {
        let today = Day(key: "2026-11-08")!
        XCTAssertEqual(HomeRange.week.bounds(today: today).from?.key, "2026-11-02")
        XCTAssertEqual(HomeRange.month.bounds(today: today).from?.key, "2026-11-01")
        XCTAssertEqual(HomeRange.threeMonths.bounds(today: today).from?.key, "2026-09-01")
        XCTAssertEqual(HomeRange.year.bounds(today: today).from?.key, "2026-01-01")
        XCTAssertNil(HomeRange.all.bounds(today: today).from)
    }
}
