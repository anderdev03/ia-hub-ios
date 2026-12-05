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

final class LibrarySyncTests: XCTestCase {
    private func t(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + seconds) }

    private func state() -> LibraryState {
        var s = LibraryState()
        s.books = [Book(id: "a", fileName: "a.epub", title: "A", author: "X"), Book(id: "b", fileName: "b.epub", title: "B", author: "X")]
        return s
    }

    func testLocalEditsAreStampedAndPending() {
        var s = state()
        let id = s.addCollection(name: "Saga", at: t(1))!
        s.add(book: "a", to: id, at: t(2))
        s.rename(book: "b", title: "Nuevo", author: "Y", at: t(3))
        let pending = s.pendingLibrary()
        XCTAssertEqual(pending.count, 2)
        XCTAssertEqual(pending.first { $0.kind == .collection }?.editedAt, t(2))
        s.libraryPushed(kind: .collection, key: id, editedAt: t(1))
        XCTAssertEqual(s.pendingLibrary().count, 2)
        s.libraryPushed(kind: .collection, key: id, editedAt: t(2))
        s.libraryPushed(kind: .book, key: "b", editedAt: t(3))
        XCTAssertTrue(s.pendingLibrary().isEmpty)
    }

    func testRemoteCollectionCreatedAndUpdatedOnOtherDevice() {
        var s = state()
        let item = RemoteLibraryItem(kind: .collection, key: "K", data: .collection(name: "Red Rising", books: ["a", "b"]), editedAt: t(10))
        XCTAssertTrue(s.applyRemoteLibrary([item], now: t(11)))
        XCTAssertEqual(s.collections.first?.name, "Red Rising")
        XCTAssertTrue(s.pendingLibrary().isEmpty)
        let newer = RemoteLibraryItem(kind: .collection, key: "K", data: .collection(name: "Red Rising", books: ["b", "a"]), editedAt: t(20))
        s.applyRemoteLibrary([newer], now: t(21))
        XCTAssertEqual(s.collections.first?.bookIDs, ["b", "a"])
        XCTAssertFalse(s.applyRemoteLibrary([newer], now: t(22)))
    }

    func testLocalUnsyncedEditBeatsOlderRemoteButNotNewer() {
        var s = state()
        let id = s.addCollection(name: "Local", at: t(50))!
        let older = RemoteLibraryItem(kind: .collection, key: id, data: .collection(name: "Remota", books: []), editedAt: t(40))
        s.applyRemoteLibrary([older], now: t(60))
        XCTAssertEqual(s.collections.first?.name, "Local")
        let newer = RemoteLibraryItem(kind: .collection, key: id, data: .collection(name: "Remota", books: []), editedAt: t(70))
        s.applyRemoteLibrary([newer], now: t(80))
        XCTAssertEqual(s.collections.first?.name, "Remota")
    }

    func testDeletionPropagatesBothWaysAndDoesNotResurrect() {
        var s = state()
        let id = s.addCollection(name: "Saga", at: t(1))!
        s.libraryPushed(kind: .collection, key: id, editedAt: t(1))
        s.deleteCollection(id: id, at: t(30))
        XCTAssertEqual(s.pendingLibrary().first?.data, .deleted)
        let stale = RemoteLibraryItem(kind: .collection, key: id, data: .collection(name: "Saga", books: []), editedAt: t(20))
        s.applyRemoteLibrary([stale], now: t(31))
        XCTAssertTrue(s.collections.isEmpty)
        s.libraryPushed(kind: .collection, key: id, editedAt: t(30))
        XCTAssertTrue(s.pendingLibrary().isEmpty)

        var other = state()
        let key = other.addCollection(name: "Saga", at: t(1))!
        other.libraryPushed(kind: .collection, key: key, editedAt: t(1))
        other.applyRemoteLibrary([RemoteLibraryItem(kind: .collection, key: key, data: .deleted, editedAt: t(40))], now: t(41))
        XCTAssertTrue(other.collections.isEmpty)
    }

    func testBookRenameArrivesBeforeTheFileAndSurvivesFirstScan() {
        var s = LibraryState()
        let item = RemoteLibraryItem(kind: .book, key: "z", data: .book(title: "Mi título", author: "Yo"), editedAt: t(5))
        s.applyRemoteLibrary([item], now: t(6))
        XCTAssertTrue(s.books.isEmpty)
        s.upsert(Book(id: "z", fileName: "z.epub", title: "original", author: "Otro"))
        XCTAssertEqual(s.book(id: "z")?.title, "Mi título")
        XCTAssertEqual(s.book(id: "z")?.detailsDirty, false)
        s.upsert(Book(id: "z", fileName: "z.epub", title: "original", author: "Otro"))
        XCTAssertEqual(s.book(id: "z")?.title, "Mi título")
    }

    func testLegacyLocalDataGetsStampedAndPushedOnFirstSync() {
        var s = state()
        s.collections = [BookCollection(id: "old", name: "Antigua", bookIDs: ["a"])]
        s.books[0].title = "Renombrado"
        s.books[0].detailsEdited = true
        XCTAssertTrue(s.pendingLibrary().isEmpty)
        s.applyRemoteLibrary([], now: t(100))
        XCTAssertEqual(s.pendingLibrary().count, 2)
        XCTAssertEqual(s.collections[0].editedAt, t(100))
    }

    func testBookRenameConflictFollowsLatestEdit() {
        var s = state()
        s.rename(book: "a", title: "Local", author: "X", at: t(50))
        s.applyRemoteLibrary([RemoteLibraryItem(kind: .book, key: "a", data: .book(title: "Antiguo", author: "X"), editedAt: t(40))], now: t(60))
        XCTAssertEqual(s.book(id: "a")?.title, "Local")
        s.applyRemoteLibrary([RemoteLibraryItem(kind: .book, key: "a", data: .book(title: "Nuevo", author: "Z"), editedAt: t(70))], now: t(80))
        XCTAssertEqual(s.book(id: "a")?.title, "Nuevo")
        XCTAssertEqual(s.book(id: "a")?.author, "Z")
    }
}

final class ComicTests: XCTestCase {
    func testKindFromExtension() {
        XCTAssertEqual(BookKind.from(fileName: "Akira 01.CBZ"), .comic)
        XCTAssertEqual(BookKind.from(fileName: "x.epub"), .book)
        XCTAssertTrue(Book(id: "a", fileName: "a.cbz", title: "A", author: "").isComic)
        XCTAssertFalse(Book(id: "b", fileName: "b.epub", title: "B", author: "").isComic)
        XCTAssertTrue(Book(id: "c", fileName: "c.epub", title: "C", author: "", kind: .comic).isComic)
    }

    func testListFiltersByKind() {
        var s = LibraryState()
        s.books = [Book(id: "a", fileName: "a.cbz", title: "A", author: ""), Book(id: "b", fileName: "b.epub", title: "B", author: "")]
        XCTAssertEqual(s.list(filter: .all, sort: .title, kind: .comic).map(\.id), ["a"])
        XCTAssertEqual(s.list(filter: .all, sort: .title, kind: .book).map(\.id), ["b"])
        XCTAssertEqual(s.list(filter: .all, sort: .title).count, 2)
        XCTAssertEqual(s.count(filter: .all, kind: .comic), 1)
    }

    func testSpreads() {
        XCTAssertEqual(ComicLayout.spreads(pageCount: 0, double: true), [])
        XCTAssertEqual(ComicLayout.spreads(pageCount: 3, double: false).map(\.pages), [[0], [1], [2]])
        XCTAssertEqual(ComicLayout.spreads(pageCount: 6, double: true).map(\.pages), [[0], [1, 2], [3, 4], [5]])
        XCTAssertEqual(ComicLayout.spreads(pageCount: 5, double: true).map(\.pages), [[0], [1, 2], [3, 4]])
        let spreads = ComicLayout.spreads(pageCount: 6, double: true)
        XCTAssertEqual(ComicLayout.spreadIndex(containing: 4, in: spreads), 2)
        XCTAssertEqual(ComicLayout.spreadIndex(containing: 99, in: spreads), 0)
    }

    func testProgressAndLocator() {
        XCTAssertEqual(ComicLayout.progress(page: 0, count: 10), 0)
        XCTAssertEqual(ComicLayout.progress(page: 9, count: 10), 1)
        XCTAssertEqual(ComicLayout.progress(page: 3, count: 1), 1)
        XCTAssertEqual(ComicLayout.page(forProgress: 0.5, count: 11), 5)
        XCTAssertEqual(ComicLayout.page(forProgress: 2, count: 11), 10)
        XCTAssertEqual(ComicLayout.page(fromLocator: "page:7", count: 10), 7)
        XCTAssertEqual(ComicLayout.page(fromLocator: "page:70", count: 10), 9)
        XCTAssertNil(ComicLayout.page(fromLocator: "{json}", count: 10))
        XCTAssertNil(ComicLayout.page(fromLocator: nil, count: 10))
        XCTAssertEqual(ComicLayout.locator(page: 4), "page:4")
    }

    func testTapZonesFollowReadingDirection() {
        XCTAssertEqual(ComicLayout.step(forTapAtFraction: 0.1, rtl: false), -1)
        XCTAssertEqual(ComicLayout.step(forTapAtFraction: 0.9, rtl: false), 1)
        XCTAssertEqual(ComicLayout.step(forTapAtFraction: 0.1, rtl: true), 1)
        XCTAssertEqual(ComicLayout.step(forTapAtFraction: 0.9, rtl: true), -1)
        XCTAssertNil(ComicLayout.step(forTapAtFraction: 0.5, rtl: true))
    }
}

final class FileMoveTests: XCTestCase {
    func testSetFileNameKeepsEverythingElse() {
        var s = LibraryState()
        s.books = [Book(id: "a", fileName: "a.epub", title: "A", author: "X", progress: 0.4, finishedAt: Date(timeIntervalSince1970: 10), rating: 8)]
        s.setFileName(id: "a", "Books/X/a.epub")
        XCTAssertEqual(s.book(id: "a")?.fileName, "Books/X/a.epub")
        XCTAssertEqual(s.book(id: "a")?.rating, 8)
        XCTAssertEqual(s.book(id: "a")?.progress, 0.4)
        XCTAssertNotNil(s.book(fileName: "Books/X/a.epub"))
        XCTAssertNil(s.book(fileName: "a.epub"))
    }
}

final class CollectionKindTests: XCTestCase {
    func testCollectionsFollowTheirBooks() {
        var s = LibraryState()
        s.books = [
            Book(id: "b", fileName: "b.epub", title: "B", author: ""),
            Book(id: "c", fileName: "c.cbz", title: "C", author: ""),
        ]
        s.collections = [
            BookCollection(id: "k1", name: "Libros", bookIDs: ["b"]),
            BookCollection(id: "k2", name: "Cómics", bookIDs: ["c"]),
            BookCollection(id: "k3", name: "Mixta", bookIDs: ["b", "c"]),
            BookCollection(id: "k4", name: "Vacía cómics", bookIDs: [], kind: .comic),
            BookCollection(id: "k5", name: "Vacía sin tipo", bookIDs: []),
        ]
        XCTAssertEqual(s.collections(for: .book).map(\.id), ["k1", "k3", "k5"])
        XCTAssertEqual(s.collections(for: .comic).map(\.id), ["k2", "k3", "k4", "k5"])
    }

    func testNewCollectionRemembersWhereItWasCreated() {
        var s = LibraryState()
        let id = s.addCollection(name: "Sagas", kind: .comic)!
        XCTAssertEqual(s.collections(for: .comic).map(\.id), [id])
        XCTAssertTrue(s.collections(for: .book).isEmpty)
    }
}

final class FolderGroupingTests: XCTestCase {
    func testFolderTitles() {
        XCTAssertEqual(LibraryState.folderTitle(for: "Comics/Red Rising - Sons of Ares/Volume 1/01.cbz"), "Red Rising - Sons of Ares · Volume 1")
        XCTAssertEqual(LibraryState.folderTitle(for: "Comics/Cosmere - Arena Blanca/Arena Blanca.cbz"), "Cosmere - Arena Blanca")
        XCTAssertEqual(LibraryState.folderTitle(for: "Books/Pierce Brown/Amanecer rojo.epub"), "Pierce Brown")
        XCTAssertEqual(LibraryState.folderTitle(for: "suelto.epub"), "")
        XCTAssertEqual(LibraryState.folderTitle(for: "Comics/suelto.cbz"), "")
    }

    func testFolderSectionsAreNaturallyOrdered() {
        var s = LibraryState()
        s.books = [
            Book(id: "a", fileName: "Comics/Serie/Volume 10/a.cbz", title: "A", author: ""),
            Book(id: "b", fileName: "Comics/Serie/Volume 2/b.cbz", title: "B", author: ""),
            Book(id: "c", fileName: "Comics/Serie/Volume 2/c.cbz", title: "C", author: ""),
            Book(id: "d", fileName: "d.cbz", title: "D", author: ""),
        ]
        let sections = s.sections(of: s.list(filter: .all, sort: .title), group: .folder)
        XCTAssertEqual(sections.map(\.title), ["Serie · Volume 2", "Serie · Volume 10", "Sin carpeta"])
        XCTAssertEqual(sections[0].books.map(\.id), ["b", "c"])
    }
}

final class BookFinishTests: XCTestCase {
    private func session(_ book: String, day: Int, seconds: Int) -> ReadingSession {
        let start = Date(timeIntervalSince1970: Double(day) * 86400 + 36000)
        return ReadingSession(id: UUID().uuidString, bookID: book, document: book, startedAt: start, endedAt: start.addingTimeInterval(Double(seconds)), seconds: seconds, utcOffsetMinutes: 0)
    }

    func testSummary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let book = Book(id: "a", fileName: "a.epub", title: "A", author: "")
        let list = [session("a", day: 10, seconds: 600), session("a", day: 10, seconds: 1200), session("a", day: 14, seconds: 300), session("b", day: 10, seconds: 999)]
        let now = Date(timeIntervalSince1970: 14 * 86400 + 50000)
        let result = BookFinish.summary(book: book, sessions: list, now: now, calendar: calendar)
        XCTAssertEqual(result.totalSeconds, 2100)
        XCTAssertEqual(result.sessionCount, 3)
        XCTAssertEqual(result.readingDays, 2)
        XCTAssertEqual(result.longestSeconds, 1200)
        XCTAssertEqual(result.calendarDays, 5)
    }

    func testEndRule() {
        XCTAssertFalse(BookFinish.reachedEnd(progress: 0.98))
        XCTAssertTrue(BookFinish.reachedEnd(progress: 0.997))
    }

    func testNextInCollectionThenFolder() {
        var s = LibraryState()
        s.books = [
            Book(id: "1", fileName: "Comics/S/Volume 1/01.cbz", title: "1", author: ""),
            Book(id: "2", fileName: "Comics/S/Volume 1/02.cbz", title: "2", author: ""),
            Book(id: "3", fileName: "Comics/S/Volume 1/10.cbz", title: "3", author: ""),
            Book(id: "e", fileName: "Books/x.epub", title: "e", author: ""),
        ]
        let all: Set<String> = ["1", "2", "3", "e"]
        XCTAssertEqual(s.nextBook(after: "1", available: all)?.id, "2")
        XCTAssertEqual(s.nextBook(after: "2", available: all)?.id, "3")
        XCTAssertNil(s.nextBook(after: "3", available: all))
        XCTAssertNil(s.nextBook(after: "e", available: all))
        XCTAssertEqual(s.nextBook(after: "1", available: ["1", "3"])?.id, "3")
        s.collections = [BookCollection(id: "k", name: "K", bookIDs: ["3", "1"])]
        XCTAssertEqual(s.nextBook(after: "3", available: all)?.id, "1")
    }
}

final class ComicRemoteProgressTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1000)
    private let t1 = Date(timeIntervalSince1970: 2000)

    func testAdoptsNewerRemotePage() {
        XCTAssertEqual(ComicLayout.remotePage(progress: "page:40", percentage: 0.4, count: 100, fromOtherDevice: true, remoteDate: t1, localDate: t0, localPage: 5), 40)
    }

    func testFallsBackToPercentage() {
        XCTAssertEqual(ComicLayout.remotePage(progress: "x", percentage: 0.5, count: 101, fromOtherDevice: true, remoteDate: t1, localDate: nil, localPage: 0), 50)
    }

    func testIgnoresOwnOlderOrSame() {
        XCTAssertNil(ComicLayout.remotePage(progress: "page:40", percentage: 0.4, count: 100, fromOtherDevice: false, remoteDate: t1, localDate: t0, localPage: 5))
        XCTAssertNil(ComicLayout.remotePage(progress: "page:40", percentage: 0.4, count: 100, fromOtherDevice: true, remoteDate: t0, localDate: t1, localPage: 5))
        XCTAssertNil(ComicLayout.remotePage(progress: "page:5", percentage: 0.05, count: 100, fromOtherDevice: true, remoteDate: t1, localDate: t0, localPage: 5))
    }
}

final class ResetReadingTests: XCTestCase {
    func testResetClearsProgressAndDates() {
        var s = LibraryState()
        let start = Date(timeIntervalSince1970: 1000)
        s.books = [Book(id: "a", fileName: "a.cbz", title: "A", author: "", progress: 0.4, locator: "page:9", startedAt: start)]
        let now = Date(timeIntervalSince1970: 5000)
        s.resetReading(id: "a", at: now)
        let book = s.books[0]
        XCTAssertEqual(book.status, .unread)
        XCTAssertEqual(book.progress, 0)
        XCTAssertNil(book.locator)
        XCTAssertNil(book.startedAt)
        XCTAssertNil(book.finishedAt)
        XCTAssertEqual(book.lastOpenedAt, now)
        XCTAssertFalse(s.adoptRemoteProgress(id: "a", progress: 0.4, remoteDate: start))
    }

    func testResetFromFinished() {
        var s = LibraryState()
        s.books = [Book(id: "a", fileName: "a.epub", title: "A", author: "", progress: 1, markedFinished: true, startedAt: Date(timeIntervalSince1970: 1), finishedAt: Date(timeIntervalSince1970: 2))]
        s.resetReading(id: "a")
        XCTAssertEqual(s.books[0].status, .unread)
        XCTAssertNil(s.books[0].finishedAt)
    }
}

final class AnnounceBooksTests: XCTestCase {
    func testAnnounceDoesNotOverrideRealEdits() {
        var s = LibraryState()
        s.books = [Book(id: "a", fileName: "a.cbz", title: "A original", author: "X")]
        s.announceBooks()
        let pending = s.pendingLibrary()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].editedAt, LibraryState.announcedAt)
        let renamed = Date(timeIntervalSince1970: 5000)
        let applied = s.applyRemoteLibrary([RemoteLibraryItem(kind: .book, key: "a", data: .book(title: "Renombrado", author: "X"), editedAt: renamed)])
        XCTAssertTrue(applied)
        XCTAssertEqual(s.books[0].title, "Renombrado")
        var other = LibraryState()
        other.books = [Book(id: "a", fileName: "a.cbz", title: "Mi título", author: "")]
        other.applyRemoteLibrary([RemoteLibraryItem(kind: .book, key: "a", data: .book(title: "Otro", author: ""), editedAt: LibraryState.announcedAt)])
        XCTAssertEqual(other.books[0].title, "Mi título")
    }

    func testKnownTitleFromAnnouncementOfOtherDevice() {
        var s = LibraryState()
        s.applyRemoteLibrary([RemoteLibraryItem(kind: .book, key: "abc", data: .book(title: "Arena Blanca", author: "Sanderson"), editedAt: LibraryState.announcedAt)])
        XCTAssertEqual(s.knownTitle(for: "ABC"), "Arena Blanca")
        XCTAssertNil(s.knownTitle(for: "zzz"))
    }
}
