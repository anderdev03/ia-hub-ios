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
