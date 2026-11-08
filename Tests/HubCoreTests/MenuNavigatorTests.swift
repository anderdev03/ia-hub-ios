import XCTest
@testable import HubCore

final class MenuNavigatorTests: XCTestCase {
    private let apps = [
        HubApp(name: "Finance", url: URL(string: "https://example.com/f")),
        HubApp(name: "Gym", url: URL(string: "https://example.com/g")),
        HubApp(name: "Habits", url: nil),
    ]

    func testStartsOnFirstEnabled() {
        XCTAssertEqual(MenuNavigator(apps: apps).active, 0)
    }

    func testMoveDownSkipsDisabledAndWraps() {
        var nav = MenuNavigator(apps: apps)
        nav.moveDown()
        XCTAssertEqual(nav.active, 1)
        nav.moveDown()
        XCTAssertEqual(nav.active, 0)
    }

    func testMoveUpWraps() {
        var nav = MenuNavigator(apps: apps)
        nav.moveUp()
        XCTAssertEqual(nav.active, 1)
    }

    func testSelectDisabledIsIgnored() {
        var nav = MenuNavigator(apps: apps)
        XCTAssertFalse(nav.select(2))
        XCTAssertEqual(nav.active, 0)
        XCTAssertTrue(nav.select(1))
        XCTAssertEqual(nav.active, 1)
    }

    func testCatalogLabelsAreLowercase() {
        XCTAssertEqual(HubCatalog.apps.map(\.label), ["finance", "gym", "gym beta", "habits"])
        XCTAssertFalse(HubCatalog.apps[3].isEnabled)
    }
}

final class CatalogVersionTests: XCTestCase {
    func testWebAppsHaveVersionAndNativeUseBundle() {
        let gym = HubCatalog.apps.first { $0.name == "Gym" }
        XCTAssertEqual(gym?.version, "0.7.0")
        XCTAssertTrue(HubCatalog.apps.filter { $0.native != nil }.allSatisfy { $0.version == nil })
    }
}
