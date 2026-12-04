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
