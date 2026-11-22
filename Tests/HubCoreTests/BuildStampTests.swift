import XCTest
@testable import HubCore

final class BuildStampTests: XCTestCase {
    func testFullStamp() {
        XCTAssertEqual(BuildStamp.text(version: "0.4.0", build: "10", commit: "4d0465f"), "v0.4.0 · #10 · 4d0465f")
    }

    func testSkipsMissingAndUnexpandedValues() {
        XCTAssertEqual(BuildStamp.text(version: "0.4.0", build: nil, commit: "$(GIT_SHA)"), "v0.4.0")
        XCTAssertEqual(BuildStamp.text(version: " ", build: "", commit: nil), "")
    }
}
