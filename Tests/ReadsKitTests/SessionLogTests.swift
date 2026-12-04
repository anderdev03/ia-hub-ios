import XCTest
@testable import ReadsKit

final class SessionLogTests: XCTestCase {
    private let doc = String(repeating: "a", count: 32)

    func testParsesLinesAndSkipsBadOnes() {
        let text = """
        {"doc":"\(doc)","start":1780000000,"secs":600,"tz":-60,"from":0,"to":0,"title":"A"}
        {"doc":"\(doc)","start":1780100000,"secs":120,"tz":1,"from":0,"to":0}
        {"doc":"short","start":1780100000,"secs":120,"tz":1}
        not json
        {"doc":"\(doc)","start":0,"secs":10}
        """
        let sessions = SessionLog.parse(Data(text.utf8))
        XCTAssertEqual(sessions.count, 2)
        XCTAssertEqual(sessions[0].seconds, 600)
        XCTAssertEqual(sessions[0].bookID, doc)
        XCTAssertEqual(sessions[1].utcOffsetMinutes, 1)
        XCTAssertEqual(sessions[0].endedAt.timeIntervalSince1970 - sessions[0].startedAt.timeIntervalSince1970, 600)
    }

    func testCombineDropsRemoteCopiesOfLocalSessionsAndKeepsOtherDevices() {
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let local = [ReadingSession(id: "l1", bookID: doc, document: doc, startedAt: start, endedAt: start.addingTimeInterval(300), seconds: 300, utcOffsetMinutes: 60, uploaded: true)]
        let same = ReadingSession(id: "srv-1", bookID: doc, document: doc, startedAt: start, endedAt: start.addingTimeInterval(280), seconds: 280, utcOffsetMinutes: 60, uploaded: true)
        let other = ReadingSession(id: "srv-2", bookID: doc, document: doc, startedAt: start.addingTimeInterval(86_400), endedAt: start.addingTimeInterval(86_400 + 600), seconds: 600, utcOffsetMinutes: 60, uploaded: true)
        let combined = SessionLog.combine(local: local, remote: [same, other, other])
        XCTAssertEqual(combined.map(\.id), ["l1", "srv-2"])
        XCTAssertEqual(combined.reduce(0) { $0 + $1.seconds }, 900)
    }
}

final class SessionVisibilityTests: XCTestCase {
    func testSessionsOfDeletedBooksAreHidden() {
        let alive = String(repeating: "a", count: 32), gone = String(repeating: "b", count: 32), mine = String(repeating: "c", count: 32)
        func make(_ doc: String) -> ReadingSession {
            ReadingSession(id: doc, bookID: doc, document: doc, startedAt: Date(timeIntervalSince1970: 1_780_000_000), endedAt: Date(timeIntervalSince1970: 1_780_000_100), seconds: 100, utcOffsetMinutes: 0, uploaded: true)
        }
        let all = [make(alive), make(gone), make(mine)]
        XCTAssertEqual(SessionLog.visible(all, serverDocuments: [alive], localBookIDs: [mine]).map(\.id), [alive, mine])
        XCTAssertEqual(SessionLog.visible(all, serverDocuments: nil, localBookIDs: []).count, 3)
    }
}

final class RemoteStatusTests: XCTestCase {
    func testFinishedOnKindleMarksBookFinished() {
        var state = LibraryState()
        state.books = [Book(id: "a", fileName: "a.epub", title: "A", author: "", addedAt: Date(timeIntervalSince1970: 100))]
        XCTAssertFalse(state.adoptRemoteStatus(id: "a", status: "reading", at: Date(timeIntervalSince1970: 500)))
        XCTAssertFalse(state.adoptRemoteStatus(id: "a", status: "finished", at: Date(timeIntervalSince1970: 50)))
        XCTAssertTrue(state.adoptRemoteStatus(id: "a", status: "finished", at: Date(timeIntervalSince1970: 500)))
        XCTAssertEqual(state.books[0].status, .finished)
        XCTAssertEqual(state.books[0].finishedAt, Date(timeIntervalSince1970: 500))
    }

    func testStatusIsDecodedFromServerRows() {
        let json = #"{"items":[{"document":"d","title":"T","status":"finished","status_at":1796385623}]}"#
        let docs = KOSyncClient.decodeDocuments(Data(json.utf8))
        XCTAssertEqual(docs.first?.status, "finished")
        XCTAssertEqual(docs.first?.statusAt, Date(timeIntervalSince1970: 1_796_385_623))
    }
}

final class LibraryGroupingTests: XCTestCase {
    private func state() -> LibraryState {
        let cal = Calendar(identifier: .gregorian)
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }
        var state = LibraryState()
        state.books = [
            Book(id: "a", fileName: "a.epub", title: "Amanecer rojo", author: "Pierce Brown", progress: 1, finishedAt: day(2025, 8, 24), rating: 9),
            Book(id: "b", fileName: "b.epub", title: "Hijo Dorado", author: "Pierce Brown", progress: 1, finishedAt: day(2026, 7, 20), rating: 8),
            Book(id: "c", fileName: "c.epub", title: "El Imperio Final", author: "Brandon Sanderson", progress: 1, finishedAt: day(2024, 2, 25)),
            Book(id: "d", fileName: "d.epub", title: "Mañana Azul", author: "Pierce Brown", progress: 0.4),
            Book(id: "e", fileName: "e.epub", title: "Sin autor", author: ""),
        ]
        state.collections = [BookCollection(id: "red", name: "Red Rising", bookIDs: ["a", "b", "d"])]
        return state
    }

    func testGroupByAuthorSortsNamesAndLeavesNoAuthorLast() {
        let s = state()
        let sections = s.sections(of: s.list(filter: .all, sort: .title), group: .author)
        XCTAssertEqual(sections.map(\.title), ["Brandon Sanderson", "Pierce Brown", "Sin autor"])
        XCTAssertEqual(sections[1].books.map(\.id), ["a", "b", "d"])
    }

    func testGroupByCollectionKeepsRestApart() {
        let s = state()
        let sections = s.sections(of: s.list(filter: .all, sort: .title), group: .collection)
        XCTAssertEqual(sections.map(\.title), ["Red Rising", "Sin colección"])
        XCTAssertEqual(sections[1].books.map(\.id).sorted(), ["c", "e"])
    }

    func testGroupByStatusAndYear() {
        let s = state()
        let all = s.list(filter: .all, sort: .title)
        XCTAssertEqual(s.sections(of: all, group: .status).map(\.title), ["Leyendo", "Sin empezar", "Terminados"])
        let years = s.sections(of: all, group: .year, calendar: Calendar(identifier: .gregorian))
        XCTAssertEqual(years.map(\.title), ["2026", "2025", "2024", "Sin terminar"])
    }

    func testSortByRatingAndFinishedAndReverse() {
        let s = state()
        XCTAssertEqual(s.list(filter: .all, sort: .rating).prefix(2).map(\.id), ["a", "b"])
        XCTAssertEqual(s.list(filter: .all, sort: .finished).prefix(3).map(\.id), ["b", "a", "c"])
        XCTAssertEqual(s.list(filter: .all, sort: .title, reversed: true).first?.id, "e")
        XCTAssertEqual(s.sections(of: [], group: .author), [])
    }
}

final class CollectionEditingTests: XCTestCase {
    private func state() -> LibraryState {
        var s = LibraryState()
        s.books = ["a", "b", "c", "d"].map { Book(id: $0, fileName: "\($0).epub", title: "T\($0)", author: "X") }
        s.collections = [BookCollection(id: "k", name: "Saga", bookIDs: ["a", "b", "c", "d"])]
        return s
    }

    func testMoveDownAndUp() {
        var s = state()
        s.moveBooks(in: "k", fromOffsets: [0], toOffset: 3)
        XCTAssertEqual(s.collections[0].bookIDs, ["b", "c", "a", "d"])
        s.moveBooks(in: "k", fromOffsets: [3], toOffset: 0)
        XCTAssertEqual(s.collections[0].bookIDs, ["d", "b", "c", "a"])
    }

    func testManualSortFollowsCollectionOrder() {
        var s = state()
        s.moveBooks(in: "k", fromOffsets: [3], toOffset: 0)
        XCTAssertEqual(s.list(filter: .collection("k"), sort: .manual).map(\.id), ["d", "a", "b", "c"])
        let sections = s.sections(of: s.list(filter: .all, sort: .title), group: .collection, manualOrder: true)
        XCTAssertEqual(sections[0].books.map(\.id), ["d", "a", "b", "c"])
    }

    func testAddRemoveAndNoDuplicates() {
        var s = state()
        s.remove(book: "b", from: "k")
        s.add(book: "b", to: "k")
        s.add(book: "b", to: "k")
        XCTAssertEqual(s.collections[0].bookIDs, ["a", "c", "d", "b"])
    }

    func testRenameSurvivesRescan() {
        var s = state()
        s.rename(book: "a", title: "  Amanecer rojo ", author: "Pierce Brown")
        s.upsert(Book(id: "a", fileName: "a.epub", title: "red rising", author: "Brown, Pierce"))
        XCTAssertEqual(s.book(id: "a")?.title, "Amanecer rojo")
        XCTAssertEqual(s.book(id: "a")?.author, "Pierce Brown")
        s.rename(book: "a", title: "   ", author: "Z")
        XCTAssertEqual(s.book(id: "a")?.title, "Amanecer rojo")
    }
}

final class PeriodStatsTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(timeZone: TimeZone(identifier: "UTC"), year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func session(_ id: String, _ book: String, _ start: Date, minutes: Int) -> ReadingSession {
        ReadingSession(id: id, bookID: book, document: book, startedAt: start, endedAt: start.addingTimeInterval(Double(minutes * 60)), seconds: minutes * 60, utcOffsetMinutes: 0, uploaded: true)
    }

    func testWeekTotalsBucketsAndBooks() {
        // lunes 7 dic 2026 .. domingo 13; "ahora" = miércoles 9
        let now = date(2026, 12, 9, 20)
        let list = [
            session("1", "a", date(2026, 12, 7, 21), minutes: 30),
            session("2", "b", date(2026, 12, 7, 22), minutes: 10),
            session("3", "a", date(2026, 12, 9, 8), minutes: 20),
            session("4", "a", date(2026, 12, 1, 8), minutes: 60),
        ]
        let r = PeriodStats.report(sessions: list, period: .week, now: now, calendar: cal)
        XCTAssertEqual(r.seconds, 60 * 60)
        XCTAssertEqual(r.readingDays, 2)
        XCTAssertEqual(r.buckets.count, 7)
        XCTAssertEqual(r.buckets[0].seconds, 40 * 60)
        XCTAssertEqual(r.books.map(\.bookID), ["a", "b"])
        XCTAssertEqual(r.books[0].fraction, 50.0 / 60.0, accuracy: 0.0001)
        XCTAssertEqual(r.longestSessionSeconds, 30 * 60)
        XCTAssertEqual(r.averageSessionSeconds, 20 * 60)
        XCTAssertEqual(r.weekday[0], 40 * 60)
        XCTAssertEqual(r.weekday[2], 20 * 60)
    }

    func testComparisonUsesSameElapsedSpanForCurrentPeriod() {
        let now = date(2026, 12, 9, 12)   // miércoles a mediodía: han pasado 2,5 días
        let list = [
            session("1", "a", date(2026, 12, 8, 9), minutes: 10),
            session("2", "a", date(2026, 12, 1, 9), minutes: 30),   // lunes anterior: dentro del tramo
            session("3", "a", date(2026, 12, 6, 9), minutes: 50),   // domingo anterior: fuera del tramo
        ]
        let r = PeriodStats.report(sessions: list, period: .week, now: now, calendar: cal)
        XCTAssertEqual(r.previousSeconds, 30 * 60)
        XCTAssertEqual(r.deltaSeconds, 10 * 60 - 30 * 60)
        let past = PeriodStats.report(sessions: list, period: .week, offset: -1, now: now, calendar: cal)
        XCTAssertEqual(past.seconds, 80 * 60)
    }

    func testYearBucketsAreMonthsAndAllHasNoComparison() {
        let now = date(2026, 12, 9)
        let list = [session("1", "a", date(2026, 3, 2, 9), minutes: 15), session("2", "a", date(2025, 6, 2, 9), minutes: 5)]
        let year = PeriodStats.report(sessions: list, period: .year, now: now, calendar: cal)
        XCTAssertEqual(year.buckets.count, 12)
        XCTAssertFalse(year.bucketsAreDays)
        XCTAssertEqual(year.buckets[2].seconds, 15 * 60)
        let all = PeriodStats.report(sessions: list, period: .all, now: now, calendar: cal)
        XCTAssertNil(all.previousSeconds)
        XCTAssertEqual(all.seconds, 20 * 60)
        XCTAssertEqual(all.bestDay?.seconds, 15 * 60)
    }

    func testHourlySplitsAcrossHoursAndDominantPart() {
        let now = date(2026, 12, 9, 23)
        let night = session("1", "a", date(2026, 12, 8, 21, 30), minutes: 60)   // 30 min a las 21 y 30 a las 22
        let r = PeriodStats.report(sessions: [night], period: .week, now: now, calendar: cal)
        XCTAssertEqual(r.hourly[21], 30 * 60)
        XCTAssertEqual(r.hourly[22], 30 * 60)
        XCTAssertEqual(r.hourly.reduce(0, +), 60 * 60)
        XCTAssertEqual(PeriodStats.dominantPartOfDay(hourly: r.hourly), "por la noche")
        XCTAssertNil(PeriodStats.dominantPartOfDay(hourly: [Int](repeating: 0, count: 24)))
    }

    func testEmptyPeriod() {
        let r = PeriodStats.report(sessions: [], period: .month, now: date(2026, 12, 9), calendar: cal)
        XCTAssertEqual(r.seconds, 0)
        XCTAssertEqual(r.buckets.count, 31)
        XCTAssertTrue(r.books.isEmpty)
        XCTAssertNil(r.bestDay?.date)
    }
}
