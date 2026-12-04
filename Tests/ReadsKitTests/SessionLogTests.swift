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
