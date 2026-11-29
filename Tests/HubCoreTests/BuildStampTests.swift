import XCTest
@testable import HubCore

final class BuildStampTests: XCTestCase {
    func testHubMetaFromInfo() {
        let meta = BuildMeta.hub(info: ["CFBundleShortVersionString": "0.5.0", "IAHubCommit": "4d0465f"])
        XCTAssertEqual(meta.versionText, "v0.5.0")
        XCTAssertEqual(meta.commitText, "4d0465f")
    }

    func testHubCommitIsDevLocally() {
        XCTAssertEqual(BuildMeta.hub(info: ["IAHubCommit": "$(GIT_SHA)"]).commitText, "dev")
        XCTAssertEqual(BuildMeta.hub(info: [:]).commitText, "dev")
        XCTAssertEqual(BuildMeta.hub(info: [:]).versionText, "")
    }

    func testDateInSpanishMadrid() {
        let date = Date(timeIntervalSince1970: 1795953600)
        XCTAssertEqual(HubDate.text(date), "domingo, 29 de noviembre de 2026")
    }

    func testDateUsesMadridMidnight() {
        let lateUTC = Date(timeIntervalSince1970: 1795995000)
        XCTAssertEqual(HubDate.text(lateUTC), "lunes, 30 de noviembre de 2026")
    }
}
