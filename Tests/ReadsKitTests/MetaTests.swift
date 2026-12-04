import XCTest
@testable import ReadsKit

final class MetaTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return value
    }

    private let id = String(repeating: "a", count: 32)

    private func state(_ book: Book? = nil) -> LibraryState {
        LibraryState(books: [book ?? Book(id: id, fileName: "a.epub", title: "A", author: "")])
    }

    func testDayRoundTrip() {
        let date = MetaDay.date("2026-11-20", calendar: calendar)!
        XCTAssertEqual(MetaDay.string(date, calendar: calendar), "2026-11-20")
        XCTAssertNil(MetaDay.string(nil, calendar: calendar))
        XCTAssertNil(MetaDay.date("20/11/2026", calendar: calendar))
    }

    func testManualEditsMarkOnlyChangedFieldsDirty() {
        var library = state()
        let now = Date(timeIntervalSince1970: 1_000)
        library.setRating(id: id, 7, at: now, calendar: calendar)
        XCTAssertEqual(library.books[0].metaDirty, ["rating"])
        library.setDates(id: id, started: MetaDay.date("2026-11-20", calendar: calendar), finished: nil, at: now, calendar: calendar)
        XCTAssertEqual(Set(library.books[0].metaDirty ?? []), ["rating", "started_at"])
        library.setRating(id: id, 7, at: now.addingTimeInterval(5), calendar: calendar)
        XCTAssertEqual(library.books[0].metaEditedAt, now)
    }

    func testPendingCarriesValuesAndEditTime() {
        var library = state()
        let now = Date(timeIntervalSince1970: 2_000)
        library.setRating(id: id, nil, at: now, calendar: calendar)
        XCTAssertTrue(library.pendingMeta(calendar: calendar).isEmpty)
        library.setRating(id: id, 9, at: now, calendar: calendar)
        let pending = library.pendingMeta(calendar: calendar)
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].rating, 9)
        XCTAssertEqual(pending[0].fields, ["rating"])
        XCTAssertEqual(pending[0].editedAt, now)
    }

    func testRemoteIsAdoptedWhenNothingPending() {
        var library = state()
        let remote = RemoteMeta(document: id, rating: 6, startedAt: "2026-11-02", finishedAt: "2026-11-30")
        XCTAssertTrue(library.applyRemoteMeta(remote, calendar: calendar))
        XCTAssertEqual(library.books[0].rating, 6)
        XCTAssertEqual(MetaDay.string(library.books[0].startedAt, calendar: calendar), "2026-11-02")
        XCTAssertEqual(MetaDay.string(library.books[0].finishedAt, calendar: calendar), "2026-11-30")
        XCTAssertNil(library.books[0].metaDirty)
        XCTAssertFalse(library.applyRemoteMeta(remote, calendar: calendar))
    }

    func testLocalPendingFieldsSurviveAndOthersAreAdopted() {
        var library = state()
        library.setRating(id: id, 10, at: Date(), calendar: calendar)
        let remote = RemoteMeta(document: id, rating: 3, startedAt: "2026-11-02", finishedAt: nil)
        library.applyRemoteMeta(remote, calendar: calendar)
        XCTAssertEqual(library.books[0].rating, 10)
        XCTAssertEqual(MetaDay.string(library.books[0].startedAt, calendar: calendar), "2026-11-02")
    }

    func testEmptyRemoteNeverErasesValuesThatWereNeverSynced() {
        let started = MetaDay.date("2026-11-05", calendar: calendar)
        var library = state(Book(id: id, fileName: "a.epub", title: "A", author: "", startedAt: started, rating: 8))
        let remote = RemoteMeta(document: id, rating: nil, startedAt: nil, finishedAt: nil, editedAt: Date(timeIntervalSince1970: 5_000))
        library.applyRemoteMeta(remote, calendar: calendar)
        XCTAssertEqual(library.books[0].rating, 8)
        XCTAssertEqual(MetaDay.string(library.books[0].startedAt, calendar: calendar), "2026-11-05")
        XCTAssertEqual(Set(library.books[0].metaDirty ?? []), ["rating", "started_at"])
    }

    func testNewerEmptyRemoteClearsWhatThisDeviceAlreadySynced() {
        let started = MetaDay.date("2026-11-05", calendar: calendar)
        var library = state(Book(id: id, fileName: "a.epub", title: "A", author: "", startedAt: started, rating: 8, metaSyncedAt: Date(timeIntervalSince1970: 1_000)))
        let remote = RemoteMeta(document: id, rating: nil, startedAt: nil, finishedAt: nil, editedAt: Date(timeIntervalSince1970: 2_000))
        library.applyRemoteMeta(remote, calendar: calendar)
        XCTAssertNil(library.books[0].rating)
        XCTAssertNil(library.books[0].startedAt)
        XCTAssertNil(library.books[0].metaDirty)
        XCTAssertEqual(library.books[0].metaSyncedAt, Date(timeIntervalSince1970: 2_000))
    }

    func testOlderEmptyRemoteDoesNotClearAfterSync() {
        var library = state(Book(id: id, fileName: "a.epub", title: "A", author: "", rating: 8, metaSyncedAt: Date(timeIntervalSince1970: 3_000)))
        let remote = RemoteMeta(document: id, rating: nil, startedAt: nil, finishedAt: nil, editedAt: Date(timeIntervalSince1970: 2_000))
        library.applyRemoteMeta(remote, calendar: calendar)
        XCTAssertEqual(library.books[0].rating, 8)
        XCTAssertEqual(library.books[0].metaDirty, ["rating"])
    }

    func testRemoteValueAlwaysWinsOverLocalWhenNotPending() {
        var library = state(Book(id: id, fileName: "a.epub", title: "A", author: "", rating: 4))
        let remote = RemoteMeta(document: id, rating: 9, startedAt: nil, finishedAt: nil, editedAt: Date(timeIntervalSince1970: 100))
        library.applyRemoteMeta(remote, calendar: calendar)
        XCTAssertEqual(library.books[0].rating, 9)
    }

    func testPushStampsSyncTimeSoOwnRowDoesNotLoopBack() {
        var library = state()
        let edited = Date(timeIntervalSince1970: 4_000)
        library.setRating(id: id, 6, at: edited, calendar: calendar)
        library.metaPushed(bookID: id, fields: ["rating"], editedAt: edited)
        XCTAssertEqual(library.books[0].metaSyncedAt, edited)
        let ownRow = RemoteMeta(document: id, rating: 6, startedAt: nil, finishedAt: nil, editedAt: edited)
        XCTAssertFalse(library.applyRemoteMeta(ownRow, calendar: calendar))
        XCTAssertNil(library.books[0].metaDirty)
    }

    func testBackfillOnlyForDocumentsUnknownToTheServer() {
        let started = MetaDay.date("2026-11-05", calendar: calendar)
        var library = state(Book(id: id, fileName: "a.epub", title: "A", author: "", startedAt: started))
        library.backfillMeta(knownDocuments: [id], calendar: calendar)
        XCTAssertNil(library.books[0].metaDirty)
        library.backfillMeta(knownDocuments: [], calendar: calendar)
        XCTAssertEqual(library.books[0].metaDirty, ["started_at"])
    }

    func testPushedClearsOnlyWhenNotEditedMeanwhile() {
        var library = state()
        let first = Date(timeIntervalSince1970: 3_000)
        library.setRating(id: id, 4, at: first, calendar: calendar)
        let later = first.addingTimeInterval(10)
        library.setDates(id: id, started: MetaDay.date("2026-11-20", calendar: calendar), finished: nil, at: later, calendar: calendar)
        library.metaPushed(bookID: id, fields: ["rating"], editedAt: first)
        XCTAssertEqual(Set(library.books[0].metaDirty ?? []), ["rating", "started_at"])
        library.metaPushed(bookID: id, fields: ["rating", "started_at"], editedAt: later)
        XCTAssertNil(library.books[0].metaDirty)
        XCTAssertNil(library.books[0].metaEditedAt)
    }

    func testBooksWithoutDocumentIDAreNotPushed() {
        var library = LibraryState(books: [Book(id: "short", fileName: "a.epub", title: "A", author: "")])
        library.setRating(id: "short", 5, calendar: calendar)
        XCTAssertTrue(library.pendingMeta(calendar: calendar).isEmpty)
    }

    func testOldLibraryFilesStillDecode() throws {
        let json = #"{"books":[{"id":"a","fileName":"a.epub","title":"A","author":"","addedAt":0,"progress":0,"markedFinished":false}],"collections":[]}"#
        let decoded = try JSONDecoder().decode(LibraryState.self, from: Data(json.utf8))
        XCTAssertNil(decoded.books[0].metaDirty)
    }
}

final class ReadingBooksTests: XCTestCase {
    func testReadingBooksAreOrderedByMostRecentlyOpened() {
        let old = Date(timeIntervalSince1970: 1_000)
        let recent = Date(timeIntervalSince1970: 2_000)
        var state = LibraryState()
        state.books = [
            Book(id: "a", fileName: "a.epub", title: "A", author: "", lastOpenedAt: old, progress: 0.2),
            Book(id: "b", fileName: "b.epub", title: "B", author: "", lastOpenedAt: recent, progress: 0.4),
            Book(id: "c", fileName: "c.epub", title: "C", author: "", lastOpenedAt: recent)
        ]
        XCTAssertEqual(state.readingBooks.map(\.id), ["b", "a"])
        XCTAssertEqual(state.currentlyReading?.id, "b")
    }
}
