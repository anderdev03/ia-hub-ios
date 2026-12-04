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
        XCTAssertEqual(HubCatalog.apps.map(\.label), ["finance", "gym", "habits", "tasks", "reads"])
        XCTAssertFalse(HubCatalog.apps[2].isEnabled)
        XCTAssertFalse(HubCatalog.apps[3].isEnabled)
        XCTAssertEqual(HubCatalog.apps[1].native, .gym)
        XCTAssertTrue(HubCatalog.apps[4].isEnabled)
        XCTAssertEqual(HubCatalog.apps[4].native, .reads)
        XCTAssertNil(HubCatalog.apps[4].url)
    }
}

final class CatalogVersionTests: XCTestCase {
    func testEveryEnabledAppShowsTheSameVersionAsItsWebCounterpart() {
        let apps = HubCatalog.apps
        XCTAssertTrue(apps.filter(\.isEnabled).allSatisfy { $0.version != nil })
        XCTAssertEqual(apps.first { $0.name == "Finance" }?.version, HubCatalog.financeVersion)
        XCTAssertEqual(apps.first { $0.name == "Gym" }?.version, HubCatalog.gymVersion)
        XCTAssertEqual(apps.first { $0.name == "Finance" }?.commit, HubCatalog.financeCommit)
        XCTAssertEqual(apps.first { $0.name == "Gym" }?.commit, HubCatalog.gymCommit)
        XCTAssertEqual(apps.first { $0.name == "Habits" }?.version, "0.0.1")
        XCTAssertEqual(apps.first { $0.name == "Tasks" }?.version, "0.0.1")
        XCTAssertEqual(apps.first { $0.name == "Reads" }?.version, HubCatalog.readsVersion)
    }
}
