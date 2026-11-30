import XCTest
@testable import HubCore

final class HubLoginTests: XCTestCase {
    func testAddsGmailWhenThereIsNoAt() {
        XCTAssertEqual(HubLogin.email("  Ander "), "ander@gmail.com")
    }

    func testKeepsFullEmail() {
        XCTAssertEqual(HubLogin.email("A@Example.com"), "a@example.com")
    }

    func testEmptyStaysEmpty() {
        XCTAssertEqual(HubLogin.email("   "), "")
    }

    func testPromptUsesFirstNameLowercased() {
        XCTAssertEqual(HubLogin.promptUser(name: "Ander Díaz", email: "x@y.z"), "ander@ia-hub")
    }

    func testPromptFallsBackToEmailLocalPart() {
        XCTAssertEqual(HubLogin.promptUser(name: "  ", email: "Andia37.hub@gmail.com"), "andia37.hub@ia-hub")
    }

    func testPromptFallsBackToHub() {
        XCTAssertEqual(HubLogin.promptUser(name: nil, email: ""), "ia-hub@ia-hub")
    }

    func testFailureTextsMatchTheWeb() {
        XCTAssertEqual(HubLogin.failure(status: 401), "Login incorrect")
        XCTAssertEqual(HubLogin.failure(status: 400), "Login incorrect")
        XCTAssertEqual(HubLogin.failure(status: 503), "gym: error 503")
        XCTAssertEqual(HubLogin.failure(status: nil), "gym: connection refused")
    }
}
