import XCTest
import Foundation
@testable import ReadsKit

final class StatsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func session(_ id: String, book: String, _ date: Date, seconds: Int) -> ReadingSession {
        ReadingSession(id: id, bookID: book, document: "d", startedAt: date, endedAt: date.addingTimeInterval(Double(seconds)), seconds: seconds, utcOffsetMinutes: 0)
    }

    func testSummaryTotalsAndStreak() {
        let now = date(2026, 12, 2)
        let sessions = [
            session("1", book: "a", date(2026, 12, 2, 9), seconds: 600),
            session("2", book: "a", date(2026, 12, 2, 20), seconds: 300),
            session("3", book: "b", date(2026, 12, 1), seconds: 1200),
            session("4", book: "b", date(2026, 11, 30), seconds: 60),
            session("5", book: "a", date(2026, 11, 20), seconds: 100),
        ]
        let summary = ReadingStats.summary(sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(summary.todaySeconds, 900)
        XCTAssertEqual(summary.weekSeconds, 900 + 1200 + 60)
        XCTAssertEqual(summary.monthSeconds, 900 + 1200)
        XCTAssertEqual(summary.totalSeconds, 2260)
        XCTAssertEqual(summary.readingDays, 4)
        XCTAssertEqual(summary.currentStreak, 3)
        XCTAssertEqual(summary.longestStreak, 3)
        XCTAssertEqual(summary.books.first, BookTime(bookID: "b", seconds: 1260))
    }

    func testStreakKeepsYesterdayAndBreaks() {
        let now = date(2026, 12, 5)
        let sessions = [session("1", book: "a", date(2026, 12, 4), seconds: 100), session("2", book: "a", date(2026, 12, 3), seconds: 100)]
        XCTAssertEqual(ReadingStats.summary(sessions: sessions, now: now, calendar: calendar).currentStreak, 2)
        XCTAssertEqual(ReadingStats.summary(sessions: sessions, now: date(2026, 12, 7), calendar: calendar).currentStreak, 0)
        XCTAssertEqual(ReadingStats.summary(sessions: [], now: now, calendar: calendar).longestStreak, 0)
    }

    func testExtraDaysFromServerCountForStreak() {
        let now = date(2026, 12, 2)
        let extra: Set<Date> = [calendar.startOfDay(for: date(2026, 12, 1)), calendar.startOfDay(for: date(2026, 11, 30))]
        let sessions = [session("1", book: "a", now, seconds: 100)]
        let summary = ReadingStats.summary(sessions: sessions, now: now, calendar: calendar, extraReadingDays: extra)
        XCTAssertEqual(summary.currentStreak, 3)
        XCTAssertEqual(summary.readingDays, 3)
    }

    func testMonthGridStartsMondayAndMarksDays() {
        let now = date(2026, 12, 2)
        let sessions = [session("1", book: "a", date(2026, 12, 2), seconds: 1900)]
        let summary = ReadingStats.summary(sessions: sessions, now: now, calendar: calendar)
        let extra: Set<Date> = [calendar.startOfDay(for: date(2026, 12, 10))]
        let grid = ReadingStats.monthGrid(month: now, dailySeconds: summary.dailySeconds, extraDays: extra, now: now, calendar: calendar)
        XCTAssertEqual(grid.count, 5)
        XCTAssertTrue(grid.allSatisfy { $0.count == 7 })
        let first = grid[0][0]
        XCTAssertEqual(calendar.component(.weekday, from: first.date), 2)
        XCTAssertFalse(first.inMonth)
        let december2 = grid.flatMap { $0 }.first { calendar.component(.day, from: $0.date) == 2 && $0.inMonth }
        XCTAssertEqual(december2?.isToday, true)
        XCTAssertEqual(december2?.intensity, 4 - 1)
        let tenth = grid.flatMap { $0 }.first { calendar.component(.day, from: $0.date) == 10 && $0.inMonth }
        XCTAssertEqual(tenth?.serverOnly, true)
        XCTAssertEqual(tenth?.intensity, 1)
    }

    func testIntensityAndDuration() {
        XCTAssertEqual(ReadingStats.intensity(seconds: 0, serverOnly: false), 0)
        XCTAssertEqual(ReadingStats.intensity(seconds: 300, serverOnly: false), 1)
        XCTAssertEqual(ReadingStats.intensity(seconds: 1200, serverOnly: false), 2)
        XCTAssertEqual(ReadingStats.intensity(seconds: 2400, serverOnly: false), 3)
        XCTAssertEqual(ReadingStats.intensity(seconds: 7200, serverOnly: false), 4)
        XCTAssertEqual(ReadingStats.durationText(seconds: 30), "<1 min")
        XCTAssertEqual(ReadingStats.durationText(seconds: 3900), "1 h 5 min")
    }

    func testOverviewDecodeAndDates() throws {
        let anchor = 9793
        let bytes: [UInt8] = [0b0000_0101, 0b0000_0010]
        let json = #"{"anchor_day":\#(anchor),"days":16,"history_b64":"\#(Data(bytes).base64EncodedString())","reading_days":3,"current_streak":1,"longest_streak":6,"books_finished":496,"finished_this_year":31,"pages_read":142177,"seconds":2880,"sessions":0,"today_seconds":420,"week_seconds":2880}"#
        let overview = try XCTUnwrap(StatsOverview.decode(Data(json.utf8)))
        XCTAssertEqual(overview.booksFinished, 496)
        XCTAssertEqual(overview.history, bytes)
        let dates = overview.readingDates(calendar: calendar)
        let base = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1))!
        let today = calendar.date(byAdding: .day, value: anchor, to: base)!
        XCTAssertEqual(dates.count, 3)
        XCTAssertTrue(dates.contains(calendar.startOfDay(for: today)))
        XCTAssertTrue(dates.contains(calendar.date(byAdding: .day, value: -2, to: today)!))
        XCTAssertTrue(dates.contains(calendar.date(byAdding: .day, value: -9, to: today)!))
        XCTAssertNil(StatsOverview.decode(Data("{}".utf8)))
    }
}
