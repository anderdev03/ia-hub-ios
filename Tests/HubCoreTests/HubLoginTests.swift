import XCTest
@testable import HubCore

final class HubLoginTests: XCTestCase {
    func testAddsGmailWhenThereIsNoAt() {
        XCTAssertEqual(HubLogin.email("  Zen "), "zen@gmail.com")
    }

    func testKeepsFullEmail() {
        XCTAssertEqual(HubLogin.email("A@Example.com"), "a@example.com")
    }

    func testEmptyStaysEmpty() {
        XCTAssertEqual(HubLogin.email("   "), "")
    }

    func testPromptUsesFirstNameLowercased() {
        XCTAssertEqual(HubLogin.promptUser(name: "Zen Prueba", email: "x@y.z"), "zen@ia-hub")
    }

    func testPromptFallsBackToEmailLocalPart() {
        XCTAssertEqual(HubLogin.promptUser(name: "  ", email: "Prueba.Uno@example.com"), "prueba.uno@ia-hub")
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
