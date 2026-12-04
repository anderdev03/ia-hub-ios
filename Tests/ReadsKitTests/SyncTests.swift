import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import ReadsKit

private final class MockTransport: HTTPTransport, @unchecked Sendable {
    var requests = [URLRequest]()
    var status = 200
    var body = Data()
    var fail = false

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        requests.append(request)
        if fail { throw URLError(.notConnectedToInternet) }
        return (body, status)
    }
}

final class XPointerTests: XCTestCase {
    func testParseTextPointer() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[12]/body/div/p[5]/text().123"))
        XCTAssertEqual(pointer.fragment, 12)
        XCTAssertEqual(pointer.steps, [.init(name: "body"), .init(name: "div"), .init(name: "p", index: 5)])
        XCTAssertNil(pointer.textIndex)
        XCTAssertEqual(pointer.offset, 123)
        XCTAssertEqual(pointer.description, "/body/DocFragment[12]/body/div/p[5]/text().123")
    }

    func testParseTextIndexAndElementOnly() throws {
        let indexed = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[3]/body/p[2]/text()[2].10"))
        XCTAssertEqual(indexed.textIndex, 2)
        XCTAssertEqual(indexed.offset, 10)
        XCTAssertEqual(indexed.description, "/body/DocFragment[3]/body/p[2]/text()[2].10")
        let element = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[3]/body/div/p[4]"))
        XCTAssertNil(element.offset)
        XCTAssertEqual(element.steps.last, .init(name: "p", index: 4))
    }

    func testParseWithoutFragmentIndexAndInvalid() throws {
        XCTAssertEqual(XPointer(parsing: "/body/DocFragment/body/p")?.fragment, 1)
        XCTAssertNil(XPointer(parsing: "/foo/bar"))
        XCTAssertNil(XPointer(parsing: ""))
        XCTAssertNil(XPointer(parsing: "/body/DocFragment[x]/body"))
    }
}

final class ChapterIndexTests: XCTestCase {
    private let xhtml = """
    <?xml version="1.0" encoding="utf-8"?>
    <html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head>
    <body>
      <div>
        <p>aaaaaaaaaa</p>
        <p>bbbbbbbbbb</p>
        <p>cccccccccc <i>dd</i> eeeeeeeee</p>
      </div>
      <div><p>ffffffffff</p></div>
    </body></html>
    """

    private func index() throws -> ChapterIndex {
        try XCTUnwrap(ChapterIndex(xhtml: Data(xhtml.utf8)))
    }

    func testTotalCharactersIgnoresWhitespaceNodes() throws {
        XCTAssertEqual(try index().totalCharacters, 10 + 10 + 11 + 2 + 10 + 10)
    }

    func testFractionForParagraphStart() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div/p[2]/text().0"))
        XCTAssertEqual(try XCTUnwrap(index().fraction(for: pointer)), 10.0 / 53.0, accuracy: 0.0001)
    }

    func testFractionWithOffsetAndSecondDiv() throws {
        let inside = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div/p[2]/text().5"))
        XCTAssertEqual(try XCTUnwrap(index().fraction(for: inside)), 15.0 / 53.0, accuracy: 0.0001)
        let second = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div[2]/p/text().0"))
        XCTAssertEqual(try XCTUnwrap(index().fraction(for: second)), 43.0 / 53.0, accuracy: 0.0001)
    }

    func testUnknownPathFallsBackToDeepestElement() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div[2]/section/p/text().3"))
        XCTAssertEqual(try XCTUnwrap(index().fraction(for: pointer)), 43.0 / 53.0, accuracy: 0.0001)
    }

    func testRoundTripFractionToPointer() throws {
        let chapter = try index()
        let pointer = try XCTUnwrap(chapter.pointer(forFraction: 15.0 / 53.0, fragment: 4))
        XCTAssertEqual(pointer.description, "/body/DocFragment[4]/body/div/p[2]/text().5")
        let back = try XCTUnwrap(chapter.fraction(for: pointer))
        XCTAssertEqual(back, 15.0 / 53.0, accuracy: 0.0001)
    }

    func testMixedContentUsesTextIndex() throws {
        let chapter = try index()
        let pointer = try XCTUnwrap(chapter.pointer(forFraction: 35.0 / 53.0, fragment: 1))
        XCTAssertEqual(pointer.steps.last, .init(name: "p", index: 3))
        XCTAssertEqual(pointer.textIndex, 2)
        XCTAssertEqual(pointer.offset, 2)
        XCTAssertEqual(try XCTUnwrap(chapter.fraction(for: pointer)), 35.0 / 53.0, accuracy: 0.0001)
    }

    func testAnchorGivesSelectorAndSnippet() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div/p[2]/text().5"))
        let anchor = try XCTUnwrap(index().anchor(for: pointer))
        XCTAssertEqual(anchor.cssSelector, "body > div:nth-of-type(1) > p:nth-of-type(2)")
        XCTAssertEqual(anchor.highlight, "bbbbb")
        XCTAssertEqual(anchor.before, "bbbbb")
        XCTAssertEqual(anchor.fraction, 15.0 / 53.0, accuracy: 0.0001)
    }

    func testAnchorForElementOnlyPointerUsesFirstText() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div[2]/p"))
        let anchor = try XCTUnwrap(index().anchor(for: pointer))
        XCTAssertEqual(anchor.cssSelector, "body > div:nth-of-type(2) > p:nth-of-type(1)")
        XCTAssertEqual(anchor.highlight, "ffffffffff")
        XCTAssertEqual(anchor.before, "")
    }

    func testAnchorWithUnknownPathFallsBackToDeepestElement() throws {
        let pointer = try XCTUnwrap(XPointer(parsing: "/body/DocFragment[1]/body/div[2]/section/p/text().3"))
        let anchor = try XCTUnwrap(index().anchor(for: pointer))
        XCTAssertEqual(anchor.cssSelector, "body > div:nth-of-type(2) > p:nth-of-type(1)")
    }

    func testPointerForSnippetPicksClosestRepeat() throws {
        let xhtml = "<html><body><p>Sí, claro que sí.</p><p>Otra cosa distinta.</p><p>Sí, claro que sí.</p></body></html>"
        let chapter = try XCTUnwrap(ChapterIndex(xhtml: Data(xhtml.utf8)))
        let early = try XCTUnwrap(chapter.pointer(forSnippet: "Sí, claro que sí.", near: 0.0, fragment: 3))
        XCTAssertEqual(early.steps.last, .init(name: "p", index: 1))
        let late = try XCTUnwrap(chapter.pointer(forSnippet: "Sí, claro que sí.", near: 0.9, fragment: 3))
        XCTAssertEqual(late.steps.last, .init(name: "p", index: 3))
        XCTAssertEqual(late.fragment, 3)
        XCTAssertEqual(late.offset, 0)
    }

    func testPointerForSnippetNormalizesWhitespaceAndFailsWhenMissing() throws {
        let chapter = try index()
        let pointer = try XCTUnwrap(chapter.pointer(forSnippet: "\n   bbbbbbbbbb  \n", near: 0.3, fragment: 1))
        XCTAssertEqual(pointer.steps.last, .init(name: "p", index: 2))
        XCTAssertNil(chapter.pointer(forSnippet: "zzzzzzzzzzzz", near: 0.3, fragment: 1))
    }

    func testBrokenXMLReturnsNil() {
        XCTAssertNil(ChapterIndex(xhtml: Data("<html><body><p>hola&nbsp;</body>".utf8)))
    }
}

final class KOSyncTests: XCTestCase {
    private func client(_ transport: MockTransport, server: String = "sync.example.com/") throws -> KOSyncClient {
        try KOSyncClient(server: server, credentials: KOSyncCredentials(username: "ander", password: "abc"), transport: transport)
    }

    func testNormalizeServer() {
        XCTAssertEqual(KOSyncClient.normalize(" sync.example.com/ ")?.absoluteString, "https://sync.example.com")
        XCTAssertEqual(KOSyncClient.normalize("http://localhost:8080")?.absoluteString, "http://localhost:8080")
        XCTAssertNil(KOSyncClient.normalize(""))
        XCTAssertNil(KOSyncClient.normalize("ftp://x.com"))
    }

    func testAuthorizeSendsHeaders() async throws {
        let transport = MockTransport()
        try await client(transport).authorize()
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/users/auth")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-auth-user"), "ander")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-auth-key"), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/vnd.koreader.v1+json")
    }

    func testAuthorizeErrors() async throws {
        let transport = MockTransport()
        transport.status = 401
        do {
            try await client(transport).authorize()
            XCTFail()
        } catch {
            XCTAssertEqual(error as? KOSyncError, .unauthorized)
        }
        transport.status = 500
        do {
            try await client(transport).authorize()
            XCTFail()
        } catch {
            XCTAssertEqual(error as? KOSyncError, .server(500))
        }
        transport.fail = true
        do {
            try await client(transport).authorize()
            XCTFail()
        } catch {
            XCTAssertEqual(error as? KOSyncError, .network)
        }
    }

    func testFetchProgressDecodes() async throws {
        let transport = MockTransport()
        transport.body = Data("""
        {"document":"abc","progress":"/body/DocFragment[12]/body/div/p[5]/text().123","percentage":0.4231,"device":"Kindle","device_id":"K1","timestamp":1796200000}
        """.utf8)
        let remote = try await client(transport).fetchProgress(document: "abc")
        XCTAssertEqual(remote?.percentage, 0.4231)
        XCTAssertEqual(remote?.deviceID, "K1")
        XCTAssertEqual(remote?.progress, "/body/DocFragment[12]/body/div/p[5]/text().123")
        XCTAssertEqual(remote?.timestamp, Date(timeIntervalSince1970: 1796200000))
        XCTAssertEqual(transport.requests.first?.url?.absoluteString, "https://sync.example.com/syncs/progress/abc")
    }

    func testFetchProgressEmptyCases() async throws {
        let transport = MockTransport()
        transport.status = 404
        let missing = try await client(transport).fetchProgress(document: "abc")
        XCTAssertNil(missing)
        transport.status = 200
        transport.body = Data("{}".utf8)
        let empty = try await client(transport).fetchProgress(document: "abc")
        XCTAssertNil(empty)
        transport.body = Data("no es json".utf8)
        let broken = try await client(transport).fetchProgress(document: "abc")
        XCTAssertNil(broken)
    }

    func testPushSendsJSONWithHeaders() async throws {
        let transport = MockTransport()
        try await client(transport).pushProgress(
            document: "abc", progress: "/body/DocFragment[3]/body/p[2]/text().4", percentage: 0.476123, device: "iPad", deviceID: "d1"
        )
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/syncs/progress")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-auth-key"), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(request.httpBody)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["document"] as? String, "abc")
        XCTAssertEqual(object["progress"] as? String, "/body/DocFragment[3]/body/p[2]/text().4")
        XCTAssertEqual(object["percentage"] as? Double, 0.4761)
        XCTAssertEqual(object["device"] as? String, "iPad")
        XCTAssertEqual(object["device_id"] as? String, "d1")
    }

    func testPushStatuses() async throws {
        let transport = MockTransport()
        transport.status = 202
        try await client(transport).pushProgress(document: "a", progress: "p", percentage: 0.1, device: "d", deviceID: "i")
        transport.status = 401
        do {
            try await client(transport).pushProgress(document: "a", progress: "p", percentage: 0.1, device: "d", deviceID: "i")
            XCTFail()
        } catch {
            XCTAssertEqual(error as? KOSyncError, .unauthorized)
        }
        transport.status = 500
        do {
            try await client(transport).pushProgress(document: "a", progress: "p", percentage: 0.1, device: "d", deviceID: "i")
            XCTFail()
        } catch {
            XCTAssertEqual(error as? KOSyncError, .server(500))
        }
    }

    func testThrottle() {
        var throttle = PushThrottle()
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertTrue(throttle.shouldPush(progress: 0.1, now: start, force: false))
        throttle.didPush(progress: 0.1, at: start)
        XCTAssertFalse(throttle.shouldPush(progress: 0.11, now: start.addingTimeInterval(10), force: false))
        XCTAssertTrue(throttle.shouldPush(progress: 0.11, now: start.addingTimeInterval(31), force: false))
        XCTAssertFalse(throttle.shouldPush(progress: 0.10001, now: start.addingTimeInterval(60), force: false))
        XCTAssertTrue(throttle.shouldPush(progress: 0.11, now: start.addingTimeInterval(5), force: true))
        XCTAssertFalse(throttle.shouldPush(progress: 0.1, now: start.addingTimeInterval(5), force: true))
    }

    func testDecodeDevices() {
        let body = Data(#"{"document":"abc","devices":[{"device_id":"K1","device":"Kindle","percentage":0.468,"progress":"/body/DocFragment[3]/body/p[1]","position":null,"timestamp":1796217408},{"device_id":"P1","device":"iPhone","percentage":0.492,"progress":"/x","timestamp":1796200000}]}"#.utf8)
        let devices = KOSyncClient.decodeDevices(body)
        XCTAssertEqual(devices.count, 2)
        XCTAssertEqual(devices[0].device, "Kindle")
        XCTAssertEqual(devices[0].percentage, 0.468)
        XCTAssertEqual(devices[1].timestamp, Date(timeIntervalSince1970: 1796200000))
        XCTAssertTrue(KOSyncClient.decodeDevices(Data("{}".utf8)).isEmpty)
        XCTAssertTrue(KOSyncClient.decodeDevices(Data("basura".utf8)).isEmpty)
    }

    func testFetchDevicesUsesExtendedEndpoint() async throws {
        let transport = MockTransport()
        transport.body = Data(#"{"document":"abc","devices":[]}"#.utf8)
        let devices = try await client(transport).fetchDevices(document: "abc")
        XCTAssertTrue(devices.isEmpty)
        XCTAssertEqual(transport.requests.first?.url?.absoluteString, "https://sync.example.com/api/v1/progress/abc")
    }

    func testMatchBooksByTitleAndFilename() {
        let docs = [
            RemoteDocument(document: "d1", title: "El héroe de las eras", author: "Brandon Sanderson", filename: "El heroe de las eras - Brandon Sanderson.epub", percentage: 0.47, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d2", title: "Dune", author: "Frank Herbert", filename: nil, percentage: 0.1, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d3", title: nil, author: nil, filename: nil, percentage: 0.2, device: "Kindle", timestamp: nil),
        ]
        let found = BookMatcher.candidates(title: "El héroe de las eras", author: "Brandon Sanderson", fileName: "heroe.epub", in: docs)
        XCTAssertEqual(found.map(\.document), ["d1"])
        let byFile = BookMatcher.candidates(title: "???", author: "", fileName: "El heroe de las eras - Brandon Sanderson.epub", in: docs)
        XCTAssertEqual(byFile.map(\.document), ["d1"])
        XCTAssertTrue(BookMatcher.candidates(title: "Otro libro", author: "", fileName: "otro.epub", in: docs).isEmpty)
    }

    func testUnmatchedDocumentsAreTheOnesWithoutLocalCopy() {
        let docs = [
            RemoteDocument(document: "d1", title: "El héroe de las eras", author: "Brandon Sanderson", filename: nil, percentage: 0.4, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d2", title: "Dune", author: "Frank Herbert", filename: nil, percentage: 0.1, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d3", title: "Dune", author: "Frank Herbert", filename: nil, percentage: 0.2, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d4", title: nil, author: nil, filename: nil, percentage: 0.2, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d5", title: nil, author: nil, filename: "Foundryside.epub", percentage: 0.3, device: "Kindle", timestamp: nil),
            RemoteDocument(document: "d6", title: "Emilia", author: "X", filename: nil, percentage: 0.3, device: "Kindle", timestamp: nil),
        ]
        let local = [Book(id: "b1", fileName: "heroe.epub", title: "PRUEBA - El Héroe de las Eras", author: "Brandon Sanderson", addedAt: Date())]
        let missing = BookMatcher.unmatched(documents: docs, books: local, knownIDs: ["d6"])
        XCTAssertEqual(missing.map(\.document), ["d2", "d5"])
    }

    func testSHA256Vectors() {
        XCTAssertEqual(SHA256.hex(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(SHA256.hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(
            SHA256.hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
            "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
        )
        XCTAssertEqual(SHA256.hex(String(repeating: "a", count: 1000)), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    }

    func testBookmarkIDIsFirst16HexOfSHA256() {
        XCTAssertEqual(Bookmark.makeID(xpath: "abc"), "ba7816bf8f01cfea")
    }

    func testBookmarkToggleMergeAndPending() {
        var set = BookmarkSet()
        let xpath = "/body/DocFragment[3]/body/p[12]/text().0"
        XCTAssertTrue(set.toggle(xpath: xpath, percentage: 0.35, summary: "Era el mejor"))
        XCTAssertTrue(set.contains(xpath: xpath))
        XCTAssertEqual(set.pending.count, 1)
        set.markPushed(set.pending.map(\.id))
        XCTAssertTrue(set.pending.isEmpty)
        XCTAssertFalse(set.toggle(xpath: xpath, percentage: 0.35, summary: ""))
        XCTAssertFalse(set.contains(xpath: xpath))
        XCTAssertEqual(set.pending.first?.deleted, true)
        XCTAssertTrue(set.toggle(xpath: xpath, percentage: 0.35, summary: "otra vez"))
        XCTAssertEqual(set.active.first?.summary, "otra vez")

        var other = BookmarkSet()
        other.merge([
            RemoteBookmark(id: "a1", xpath: "/body/DocFragment[1]/body/p", percentage: 0.1, summary: "uno", name: "", deleted: false),
            RemoteBookmark(id: "a2", xpath: "/body/DocFragment[2]/body/p", percentage: 0.2, summary: "dos", name: "", deleted: true),
        ])
        XCTAssertEqual(other.active.map(\.id), ["a1"])
        other.remove(id: "a1")
        other.merge([RemoteBookmark(id: "a1", xpath: "/x", percentage: 0.9, summary: "x", name: "", deleted: false)])
        XCTAssertTrue(other.active.isEmpty)
    }

    func testDecodeBookmarksAndPush() async throws {
        let body = Data(#"{"document":"abc","until":1796217408,"more":true,"items":[{"id":"9f86d081884c7d65","xpath":"/body/DocFragment[3]/body/p[12]/text().0","percentage":0.35,"summary":"It was","name":"","deleted":0,"updated_at":1796217000},{"id":"dead","deleted":1,"xpath":"/x","percentage":0.1}]}"#.utf8)
        let page = KOSyncClient.decodeBookmarks(body, since: 0)
        XCTAssertEqual(page.items.count, 2)
        XCTAssertEqual(page.until, 1796217408)
        XCTAssertTrue(page.more)
        XCTAssertTrue(page.items[1].deleted)

        let transport = MockTransport()
        let bookmarks = [
            Bookmark(id: "a1", xpath: "/body/DocFragment[1]/body/p", percentage: 0.1234567, summary: "uno"),
            Bookmark(id: "a2", xpath: "/x", percentage: 0.2, summary: "dos", deleted: true),
        ]
        try await client(transport).pushBookmarks(document: "abc", items: bookmarks)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/api/v1/bookmarks/abc")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        let items = try XCTUnwrap(object["items"] as? [[String: Any]])
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0]["percentage"] as? Double, 0.1235)
        XCTAssertEqual(items[1]["deleted"] as? Int, 1)
        XCTAssertNil(items[1]["xpath"])
    }

    func testSessionClockCountsActiveTimeAndCapsIdle() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var clock = SessionClock(start: start)
        clock.activity(at: start.addingTimeInterval(60))
        clock.activity(at: start.addingTimeInterval(120))
        clock.activity(at: start.addingTimeInterval(120 + 1000))
        XCTAssertEqual(clock.activeSeconds, 120 + 180)
        let session = try XCTUnwrap(clock.finish(bookID: "b", document: "d", now: start.addingTimeInterval(1200), timeZone: TimeZone(identifier: "Europe/Madrid")!))
        XCTAssertEqual(session.seconds, 300 + 80)
        XCTAssertEqual(session.utcOffsetMinutes, 60)
        XCTAssertEqual(session.id.count, 24)
        XCTAssertEqual(session.id, SessionClock.makeID(bookID: "b", start: start))
    }

    func testSessionTooShortIsDropped() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let clock = SessionClock(start: start)
        XCTAssertNil(clock.finish(bookID: "b", document: "d", now: start.addingTimeInterval(5)))
    }

    func testPushSessions() async throws {
        let transport = MockTransport()
        transport.body = Data(#"{"until":1,"accepted_session_ids":["s1"],"refused":[]}"#.utf8)
        let start = Date(timeIntervalSince1970: 1_000_000)
        let session = ReadingSession(id: "s1", bookID: "b", document: "abc", startedAt: start, endedAt: start.addingTimeInterval(600), seconds: 600, utcOffsetMinutes: 60)
        let accepted = try await client(transport).pushSessions(deviceID: "dev", sessions: [session])
        XCTAssertEqual(accepted, ["s1"])
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/api/v1/stats/sessions")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(object["device_id"] as? String, "dev")
        let items = try XCTUnwrap(object["items"] as? [[String: Any]])
        XCTAssertEqual(items.first?["seconds"] as? Int, 600)
        XCTAssertEqual(items.first?["started_at"] as? Int, 1_000_000)
        XCTAssertEqual(items.first?["utc_offset_minutes"] as? Int, 60)
    }

    func testHighlightIDAndColors() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(Highlight.makeID(createdAt: date, text: "hola"), String(SHA256.hex("1700000000hola").prefix(16)))
        XCTAssertEqual(HighlightColor(server: "GREEN"), .green)
        XCTAssertEqual(HighlightColor(server: "#ff0"), .yellow)
        XCTAssertEqual(HighlightColor(server: nil), .yellow)
        XCTAssertEqual(HighlightColor(server: ""), .beige)
        XCTAssertEqual(HighlightColor(server: "gray"), .beige)
        XCTAssertEqual(HighlightColor(server: "red"), .rose)
        XCTAssertEqual(HighlightColor(server: "cyan"), .aqua)
        XCTAssertEqual(HighlightColor(server: "algo raro"), .yellow)
        XCTAssertEqual(HighlightColor(server: "Purple"), .purple)
        XCTAssertEqual(HighlightColor.allCases.count, 10)
        XCTAssertEqual(HighlightColor.tones.count + HighlightColor.neutrals.count, 10)
        XCTAssertEqual(HighlightColor(server: "beigeDark"), .beigeDark)
        for theme in ReaderTheme.allCases {
            XCTAssertEqual(Set(HighlightColor.allCases.map { $0.hex(for: theme) }).count, 10)
        }
        XCTAssertNotEqual(HighlightColor.yellow.hex(for: .sepia), HighlightColor.yellow.hex(for: .dark))
        XCTAssertEqual(HighlightColor.yellow.hex(for: .dark), HighlightColor.yellow.hex(for: .black))
        XCTAssertFalse(ReaderSettings().highlightLine)
        XCTAssertTrue(ReaderSettings.decode(#"{"highlightLine":true}"#).highlightLine)
    }

    func testHighlightSetLifecycle() {
        var set = HighlightSet()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let first = set.add(locator: "{}", spine: 3, chapter: "Cap 3", text: "  Era el mejor  ", now: now)
        XCTAssertEqual(first?.text, "Era el mejor")
        XCTAssertNil(set.add(locator: "{}", spine: 3, chapter: "", text: "   "))
        XCTAssertEqual(set.add(locator: "{}", spine: 3, chapter: "Cap 3", text: "Era el mejor", now: now.addingTimeInterval(5))?.id, first?.id)
        XCTAssertEqual(set.active.count, 1)
        set.update(id: first!.id, note: "idea", color: .blue)
        XCTAssertEqual(set.highlight(id: first!.id)?.note, "idea")
        XCTAssertEqual(set.highlight(id: first!.id)?.color, .blue)
        XCTAssertEqual(set.pending.count, 1)
        set.markPushed([first!.id])
        XCTAssertTrue(set.pending.isEmpty)
        set.remove(id: first!.id)
        XCTAssertTrue(set.active.isEmpty)
        XCTAssertEqual(set.pending.first?.deleted, true)
    }

    func testMergeSkipsDuplicatesOfOwnItems() {
        var highlights = HighlightSet()
        let own = highlights.add(locator: "{}", spine: 3, chapter: "Cap", text: "Una frase   con espacios")
        highlights.markPushed([own!.id])
        highlights.merge([
            RemoteHighlight(id: "ko-1", spine: 0, chapter: "Cap", text: "Una frase con espacios", note: "", color: "gray", createdAt: Date(), deleted: false),
            RemoteHighlight(id: "ko-2", spine: 0, chapter: "Cap", text: "Otra distinta", note: "", color: "gray", createdAt: Date(), deleted: false),
        ])
        XCTAssertEqual(highlights.active.count, 2)
        XCTAssertNil(highlights.highlight(id: "ko-1"))
        XCTAssertNotNil(highlights.highlight(id: "ko-2"))

        var marks = BookmarkSet()
        marks.toggle(xpath: "/body/DocFragment[3]/body/p[1]/text().0", percentage: 0.1, summary: "")
        marks.merge([
            RemoteBookmark(id: "ko-9", xpath: "/body/DocFragment[3]/body/p[1]/text().0", percentage: 0.1, summary: "", name: "", deleted: false),
            RemoteBookmark(id: "ko-10", xpath: "/body/DocFragment[4]/body/p[1]/text().0", percentage: 0.2, summary: "", name: "", deleted: false),
        ])
        XCTAssertEqual(marks.active.count, 2)
    }

    func testAdoptRemoteProgressOnlyWhenNewer() {
        let added = Date(timeIntervalSince1970: 1_000)
        var state = LibraryState(books: [Book(id: "a", fileName: "a.epub", title: "A", author: "", addedAt: added, lastOpenedAt: Date(timeIntervalSince1970: 2_000), progress: 0.04)])
        XCTAssertFalse(state.adoptRemoteProgress(id: "a", progress: 0.9, remoteDate: Date(timeIntervalSince1970: 1_500)))
        XCTAssertEqual(state.books[0].progress, 0.04, accuracy: 0.0001)
        XCTAssertTrue(state.adoptRemoteProgress(id: "a", progress: 0.9, remoteDate: Date(timeIntervalSince1970: 3_000)))
        XCTAssertEqual(state.books[0].progress, 0.9, accuracy: 0.0001)
        XCTAssertEqual(state.books[0].lastOpenedAt, Date(timeIntervalSince1970: 2_000))
        XCTAssertFalse(state.adoptRemoteProgress(id: "a", progress: 0.9, remoteDate: Date(timeIntervalSince1970: 4_000)))
        XCTAssertFalse(state.adoptRemoteProgress(id: "a", progress: 0.5, remoteDate: nil))
    }

    func testCurrentlyReadingIsMostRecentUnfinished() {
        let base = Date(timeIntervalSince1970: 1_000)
        let state = LibraryState(books: [
            Book(id: "a", fileName: "a.epub", title: "A", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(10), progress: 0.2),
            Book(id: "b", fileName: "b.epub", title: "B", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(50), progress: 1.0),
            Book(id: "c", fileName: "c.epub", title: "C", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(30), progress: 0.5),
            Book(id: "d", fileName: "d.epub", title: "D", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(90), progress: 0),
        ])
        XCTAssertEqual(state.currentlyReading?.id, "c")
        XCTAssertNil(LibraryState(books: []).currentlyReading)
    }

    func testLastFinishedAndUnreadBooks() {
        let base = Date(timeIntervalSince1970: 1_000)
        let state = LibraryState(books: [
            Book(id: "a", fileName: "a.epub", title: "Zeta", author: "", addedAt: base, progress: 0),
            Book(id: "b", fileName: "b.epub", title: "B", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(5), progress: 1),
            Book(id: "c", fileName: "c.epub", title: "C", author: "", addedAt: base, lastOpenedAt: base.addingTimeInterval(20), progress: 1),
            Book(id: "d", fileName: "d.epub", title: "Alfa", author: "", addedAt: base, progress: 0),
            Book(id: "e", fileName: "e.epub", title: "E", author: "", addedAt: base, progress: 0.3),
        ])
        XCTAssertEqual(state.lastFinished?.id, "c")
        XCTAssertEqual(state.unreadBooks.map(\.id), ["d", "a"])
    }

    func testBookDatesRatingAndPages() {
        let t0 = Date(timeIntervalSince1970: 10_000)
        var state = LibraryState(books: [Book(id: "a", fileName: "a.epub", title: "A", author: "")])
        state.recordProgress(id: "a", progress: 0.2, locator: nil, at: t0)
        XCTAssertEqual(state.books[0].startedAt, t0)
        XCTAssertNil(state.books[0].finishedAt)
        state.recordProgress(id: "a", progress: 1.0, locator: nil, at: t0.addingTimeInterval(500))
        XCTAssertEqual(state.books[0].finishedAt, t0.addingTimeInterval(500))
        state.recordProgress(id: "a", progress: 0.5, locator: nil, at: t0.addingTimeInterval(900))
        XCTAssertNil(state.books[0].finishedAt)
        XCTAssertEqual(state.books[0].startedAt, t0)
        state.setFinished(id: "a", true, at: t0.addingTimeInterval(2_000))
        XCTAssertEqual(state.books[0].finishedAt, t0.addingTimeInterval(2_000))
        state.setFinished(id: "a", false)
        XCTAssertNil(state.books[0].finishedAt)
        state.setRating(id: "a", 14)
        XCTAssertEqual(state.books[0].rating, 10)
        state.setRating(id: "a", nil)
        XCTAssertNil(state.books[0].rating)
        state.setPageCount(id: "a", 672)
        state.setPageCount(id: "a", 0)
        XCTAssertEqual(state.books[0].pageCount, 672)
        state.setDates(id: "a", started: t0, finished: nil)
        XCTAssertEqual(state.books[0].startedAt, t0)
    }

    func testOldLibraryStateStillDecodes() throws {
        let json = #"{"books":[{"id":"x","fileName":"x.epub","title":"X","author":"Y","addedAt":0,"progress":0.4,"markedFinished":false}],"collections":[]}"#
        let state = try JSONDecoder().decode(LibraryState.self, from: Data(json.utf8))
        XCTAssertEqual(state.books.first?.progress, 0.4)
        XCTAssertNil(state.books.first?.rating)
    }

    func testResolveDoesNotMarkDirty() {
        var set = HighlightSet()
        set.merge([RemoteHighlight(id: "ko-1", spine: 0, chapter: "Capítulo 39", text: "Adonasium", note: "", color: "gray", createdAt: Date(), deleted: false)])
        XCTAssertEqual(set.highlight(id: "ko-1")?.spine, 0)
        XCTAssertEqual(set.highlight(id: "ko-1")?.color, .beige)
        set.resolve(id: "ko-1", locator: "{\"href\":\"x\"}", spine: 53)
        XCTAssertEqual(set.highlight(id: "ko-1")?.spine, 53)
        XCTAssertFalse(set.highlight(id: "ko-1")!.locator.isEmpty)
        XCTAssertTrue(set.pending.isEmpty)
    }

    func testHighlightMerge() {
        var set = HighlightSet()
        let remote = [
            RemoteHighlight(id: "r1", spine: 2, chapter: "Cap 2", text: "texto uno", note: "n", color: "green", createdAt: Date(timeIntervalSince1970: 1_000), deleted: false),
            RemoteHighlight(id: "r2", spine: 2, chapter: "", text: "borrado", note: "", color: nil, createdAt: Date(), deleted: true),
            RemoteHighlight(id: "r3", spine: 1, chapter: "", text: "", note: "", color: nil, createdAt: Date(), deleted: false),
        ]
        set.merge(remote)
        XCTAssertEqual(set.active.map(\.id), ["r1"])
        XCTAssertEqual(set.highlight(id: "r1")?.color, .green)
        XCTAssertTrue(set.pending.isEmpty)
        set.update(id: "r1", note: "mío")
        set.merge([RemoteHighlight(id: "r1", spine: 2, chapter: "", text: "texto uno", note: "servidor", color: "blue", createdAt: Date(), deleted: false)])
        XCTAssertEqual(set.highlight(id: "r1")?.note, "mío")
    }

    func testPushAndDecodeHighlights() async throws {
        let transport = MockTransport()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let items = [
            Highlight(id: "aaaaaaaaaaaaaaaa", locator: "{}", spine: 4, chapter: "Capítulo cuatro", text: "una frase", note: "nota", color: .rose, createdAt: date),
            Highlight(id: "bbbbbbbbbbbbbbbb", locator: "", spine: 1, chapter: "", text: "x", createdAt: date, deleted: true),
        ]
        try await client(transport).pushHighlights(document: "abc", items: items)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/api/v1/clippings/abc")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        let sent = try XCTUnwrap(object["items"] as? [[String: Any]])
        XCTAssertEqual(sent[0]["spine"] as? Int, 4)
        XCTAssertEqual(sent[0]["color"] as? String, "rose")
        XCTAssertEqual(sent[0]["created_at"] as? Int, 1_700_000_000)
        XCTAssertEqual(sent[0]["note"] as? String, "nota")
        XCTAssertEqual(sent[1]["deleted"] as? Int, 1)
        XCTAssertNil(sent[1]["text"])

        let body = Data(#"{"document":"abc","until":99,"more":false,"items":[{"id":"c1","spine":5,"chapter":"C","text":"hola","note":null,"color":"green","created_at":1700000000,"deleted":0}]}"#.utf8)
        let page = KOSyncClient.decodeHighlights(body, since: 0)
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items[0].spine, 5)
        XCTAssertEqual(page.items[0].note, "")
        XCTAssertEqual(page.until, 99)
    }

    func testSetStatus() async throws {
        let transport = MockTransport()
        try await client(transport).setStatus(document: "abc", finished: true)
        var request = try XCTUnwrap(transport.requests.last)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.absoluteString, "https://sync.example.com/api/v1/documents/abc/status")
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(object["status"] as? String, "finished")
        try await client(transport).setStatus(document: "abc", finished: nil)
        request = try XCTUnwrap(transport.requests.last)
        object = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertTrue(object["status"] is NSNull)
    }

    func testDecision() {
        let remote = RemoteProgress(document: "d", progress: "/p", percentage: 0.5, device: "Kindle", deviceID: "K1")
        XCTAssertTrue(SyncDecision.shouldOfferRemote(remote: remote, localProgress: 0.2, localDeviceID: "IPAD"))
        XCTAssertFalse(SyncDecision.shouldOfferRemote(remote: remote, localProgress: 0.495, localDeviceID: "IPAD"))
        XCTAssertFalse(SyncDecision.shouldOfferRemote(remote: remote, localProgress: 0.8, localDeviceID: "IPAD"))
        XCTAssertFalse(SyncDecision.shouldOfferRemote(remote: remote, localProgress: 0.2, localDeviceID: "K1"))
        XCTAssertFalse(SyncDecision.shouldOfferRemote(remote: nil, localProgress: 0, localDeviceID: "IPAD"))
        XCTAssertTrue(SyncDecision.isPlausible(estimated: 0.45, remote: 0.5))
        XCTAssertFalse(SyncDecision.isPlausible(estimated: 0.2, remote: 0.5))
    }
}
