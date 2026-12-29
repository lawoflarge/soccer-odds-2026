import XCTest

@MainActor
final class ArchiveAccessTests: XCTestCase {
    private func launch(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-screenshotData"] + arguments
        app.launch()
        return app
    }

    private func upgradeButtons(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Unlock with Soccer Odds Pro"))
    }

    private func checkFreeContent(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 8))
        let offers = upgradeButtons(in: app)
        XCTAssertEqual(offers.count, 1)
        XCTAssertLessThan(element.frame.maxY, offers.element(boundBy: 0).frame.minY)
    }

    func testMatchShowsFreeScoresAndRevealsResult() {
        let app = launch("-openFirst")
        checkFreeContent(app.staticTexts["Both Teams to Score"], in: app)
        XCTAssertTrue(app.staticTexts["Most Likely Scores"].exists)
        XCTAssertFalse(app.staticTexts["Expected Goals (xG)"].exists)
        XCTAssertFalse(app.staticTexts["Odds Movement"].exists)
        let result = app.staticTexts["Mexico 2 – 0 South Africa"]
        XCTAssertFalse(result.exists)
        let reveal = app.buttons["Reveal the 90-minute score"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5))
        reveal.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
    }

    func testFreeTeamShowsMatchesBeforeTheUpgrade() {
        let app = launch("-tab", "2", "-favoriteTeam", "Mexico")
        let fixture = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "England")).firstMatch
        checkFreeContent(fixture, in: app)
        XCTAssertFalse(app.staticTexts["Pre-tournament title chance"].exists)
        // The button names the feature. Its actual round-by-round odds stay locked.
        XCTAssertFalse(app.staticTexts["Champion"].exists)
    }

    func testProTeamKeepsTheSimulation() {
        let app = launch("-tab", "2", "-favoriteTeam", "Mexico", "-proUnlocked")
        XCTAssertTrue(app.staticTexts["Simulated tournament path"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Pre-tournament title chance"].exists)
        XCTAssertTrue(app.staticTexts["Champion"].exists)
        XCTAssertEqual(upgradeButtons(in: app).count, 0)
    }

    func testProMatchKeepsOddsAndExpectedGoals() {
        let app = launch("-openFirst", "-proUnlocked")
        XCTAssertTrue(app.staticTexts["Odds Movement"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Expected Goals (xG)"].exists)
        XCTAssertEqual(upgradeButtons(in: app).count, 0)
    }
}
