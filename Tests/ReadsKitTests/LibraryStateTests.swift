import XCTest
import Foundation
@testable import ReadsKit

final class LibraryStateTests: XCTestCase {
    private func sample() -> LibraryState {
        var state = LibraryState()
        state.upsert(Book(id: "a", fileName: "a.epub", title: "El héroe de las eras", author: "Brandon Sanderson", addedAt: Date(timeIntervalSince1970: 100)))
        state.upsert(Book(id: "b", fileName: "b.epub", title: "Dune", author: "Frank Herbert", addedAt: Date(timeIntervalSince1970: 200)))
        state.upsert(Book(id: "c", fileName: "c.epub", title: "Aliento de los dioses", author: "Brandon Sanderson", addedAt: Date(timeIntervalSince1970: 300)))
        return state
    }

    func testStatusFromProgress() {
        var book = Book(id: "x", fileName: "x.epub", title: "X", author: "Y")
        XCTAssertEqual(book.status, .unread)
        book.progress = 0.4
        XCTAssertEqual(book.status, .reading)
        XCTAssertEqual(book.percentText, "40 %")
        book.progress = 0.995
        XCTAssertEqual(book.status, .finished)
        XCTAssertEqual(book.percentText, "100 %")
    }

    func testRecordProgressAndFilters() {
        var state = sample()
        state.recordProgress(id: "a", progress: 0.5, locator: "{}", at: Date(timeIntervalSince1970: 1000))
        state.recordProgress(id: "b", progress: 1, locator: nil)
        XCTAssertEqual(state.list(filter: .status(.reading), sort: .title).map(\.id), ["a"])
        XCTAssertEqual(state.list(filter: .status(.finished), sort: .title).map(\.id), ["b"])
        XCTAssertEqual(state.list(filter: .status(.unread), sort: .title).map(\.id), ["c"])
    }

    func testSorts() {
        var state = sample()
        state.recordProgress(id: "b", progress: 0.2, locator: nil, at: Date(timeIntervalSince1970: 5000))
        XCTAssertEqual(state.list(filter: .all, sort: .recent).map(\.id), ["b", "c", "a"])
        XCTAssertEqual(state.list(filter: .all, sort: .added).map(\.id), ["c", "b", "a"])
        XCTAssertEqual(state.list(filter: .all, sort: .title).map(\.id), ["c", "b", "a"])
        XCTAssertEqual(state.list(filter: .all, sort: .author).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(state.list(filter: .all, sort: .progress).first?.id, "b")
    }

    func testSearchIgnoresAccents() {
        let state = sample()
        XCTAssertEqual(state.list(filter: .all, sort: .title, query: "heroe").map(\.id), ["a"])
        XCTAssertEqual(state.list(filter: .all, sort: .title, query: "sanderson").count, 2)
    }

    func testCollections() {
        var state = sample()
        let id = state.addCollection(name: " Cosmere ")!
        XCTAssertEqual(state.addCollection(name: "cosmere"), id)
        XCTAssertNil(state.addCollection(name: "  "))
        state.toggle(book: "a", in: id)
        state.toggle(book: "c", in: id)
        XCTAssertEqual(state.list(filter: .collection(id), sort: .title).map(\.id), ["c", "a"])
        state.toggle(book: "a", in: id)
        XCTAssertFalse(state.isBook("a", in: id))
        state.renameCollection(id: id, to: "Nacidos de la bruma")
        XCTAssertEqual(state.collection(id: id)?.name, "Nacidos de la bruma")
        state.remove(id: "c")
        XCTAssertEqual(state.collection(id: id)?.bookIDs, [])
        state.deleteCollection(id: id)
        XCTAssertTrue(state.collections.isEmpty)
    }

    func testUpsertKeepsProgress() {
        var state = sample()
        state.recordProgress(id: "a", progress: 0.3, locator: "L")
        state.upsert(Book(id: "a", fileName: "nuevo.epub", title: "Nuevo", author: "Autor"))
        XCTAssertEqual(state.book(id: "a")?.progress, 0.3)
        XCTAssertEqual(state.book(id: "a")?.fileName, "nuevo.epub")
    }

    func testPersistence() throws {
        var state = sample()
        state.addCollection(name: "Fantasía")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)/library.json")
        LibraryStorage.save(state, to: url)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        XCTAssertEqual(LibraryStorage.load(from: url), state)
        XCTAssertEqual(LibraryStorage.load(from: url.appendingPathExtension("no")), LibraryState())
    }

    func testPercentFormat() {
        XCTAssertEqual(PercentFormat.text(0.476), "47,6 %")
        XCTAssertEqual(PercentFormat.text(0.4769), "47,6 %")
        XCTAssertEqual(PercentFormat.text(0.99999), "99,9 %")
        XCTAssertEqual(PercentFormat.text(1), "100,0 %")
        XCTAssertEqual(PercentFormat.text(0.476, decimals: 0), "47 %")
        XCTAssertEqual(PercentFormat.text(-1), "0,0 %")
    }

    func testStampFormat() {
        XCTAssertEqual(StampFormat.text(Date(timeIntervalSince1970: 1796217408)), "2 dic 14:16:48")
    }

    func testInvertImagesOnlyInDarkThemes() {
        var settings = ReaderSettings()
        settings.imageMode = .invert
        settings.theme = .dark
        XCTAssertTrue(settings.invertImages)
        settings.theme = .black
        XCTAssertTrue(settings.invertImages)
        settings.theme = .sepia
        XCTAssertFalse(settings.invertImages)
        settings.theme = .dark
        settings.imageMode = .darken
        XCTAssertFalse(settings.invertImages)
        XCTAssertEqual(ReaderSettings.decode(#"{"imageMode":"warm"}"#).imageMode, .darken)
    }

    func testReadingTime() {
        XCTAssertEqual(ReadingTime.text(minutes: 0), "menos de 1 min")
        XCTAssertEqual(ReadingTime.text(minutes: 45), "45 min")
        XCTAssertEqual(ReadingTime.text(minutes: 60), "1 h")
        XCTAssertEqual(ReadingTime.text(minutes: 200), "3 h 20 min")
        XCTAssertEqual(ReadingTime.minutes(positionsLeft: 0), 0)
        XCTAssertEqual(ReadingTime.minutes(positionsLeft: 100, charactersPerMinute: 1024), 100)
        XCTAssertEqual(ReadingTime.minutes(positionsLeft: 1, charactersPerMinute: 1), 6)
    }

    func testChapterPositions() {
        let chapters = ChapterPositions(counts: [10, 5, 20])
        XCTAssertEqual(chapters.starts, [1, 11, 16])
        XCTAssertEqual(chapters.positionsLeft(inChapter: 0, at: 1), 9)
        XCTAssertEqual(chapters.positionsLeft(inChapter: 0, at: 10), 0)
        XCTAssertEqual(chapters.positionsLeft(inChapter: 1, at: 11), 4)
        XCTAssertEqual(chapters.positionsLeft(inChapter: 2, at: 16), 19)
        XCTAssertNil(chapters.positionsLeft(inChapter: 7, at: 1))
    }

    func testFontsWeightAndColumns() {
        XCTAssertEqual(ReaderFont.iowan.systemName, "Iowan Old Style")
        XCTAssertNil(ReaderFont.serif.systemName)
        var settings = ReaderSettings()
        XCTAssertEqual(settings.fontWeight, 1.0)
        XCTAssertTrue(settings.twoColumns)
        settings.stepFontWeight(1)
        XCTAssertEqual(settings.fontWeight, 1.1)
        for _ in 0..<30 { settings.stepFontWeight(-1) }
        XCTAssertEqual(settings.fontWeight, 0.6)
        let decoded = ReaderSettings.decode(#"{"font":"georgia","fontWeight":1.3,"twoColumns":false}"#)
        XCTAssertEqual(decoded.font, .georgia)
        XCTAssertEqual(decoded.fontWeight, 1.3)
        XCTAssertFalse(decoded.twoColumns)
    }

    func testReaderSettings() {
        var settings = ReaderSettings()
        settings.stepFont(1)
        XCTAssertEqual(settings.fontPercent, 110)
        for _ in 0..<40 { settings.stepFont(1) }
        XCTAssertEqual(settings.fontScale, 2.4)
        for _ in 0..<40 { settings.stepMargins(-1) }
        XCTAssertEqual(settings.margins, 0)
        settings.theme = .sepia
        XCTAssertEqual(ReaderSettings.decode(settings.encoded()), settings)
        XCTAssertEqual(ReaderSettings.decode("basura"), ReaderSettings())
        let old = ReaderSettings.decode(#"{"theme":"paper","font":"serif","fontScale":1.2}"#)
        XCTAssertEqual(old.theme, .sepia)
        XCTAssertEqual(old.fontScale, 1.2)
    }
}
