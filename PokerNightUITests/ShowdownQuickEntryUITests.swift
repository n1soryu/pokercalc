import XCTest

/// End-to-end coverage for the quick-entry sheet on a headless Simulator.
final class ShowdownQuickEntryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testBoardThenPlayersInOneSheet() {
        let app = launchChecker()

        tapWhenHittable(app, app.buttons["Add board card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Board — Flop card 1"].exists)
        XCTAssertTrue(app.staticTexts["Choose a rank."].exists)

        enter(app, rank: "Ace", suit: "Ace of spades")
        XCTAssertTrue(app.staticTexts["Board — Flop card 2"].waitForExistence(timeout: 2))
        enter(app, rank: "King", suit: "King of diamonds")
        XCTAssertTrue(app.staticTexts["Board — Flop card 3"].waitForExistence(timeout: 2))
        enter(app, rank: "Queen", suit: "Queen of hearts")

        XCTAssertTrue(app.staticTexts["Board — Turn"].waitForExistence(timeout: 2))
        tapWhenHittable(app, app.buttons["Continue to players"])
        XCTAssertTrue(app.staticTexts["Player 1 — Hole card 1 of 2"].waitForExistence(timeout: 2))

        enter(app, rank: "Nine", suit: "Nine of hearts")
        XCTAssertTrue(app.staticTexts["Player 1 — Hole card 2 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Eight", suit: "Eight of diamonds")
        XCTAssertTrue(app.staticTexts["Player 2 — Hole card 1 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Seven", suit: "Seven of clubs")
        XCTAssertTrue(app.staticTexts["Player 2 — Hole card 2 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Six", suit: "Six of spades")

        XCTAssertFalse(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Result so far"].waitForExistence(timeout: 3))
    }

    func testPartialEntryIsRetainedAndUsedSuitsAreDisabled() {
        let app = launchChecker()

        tapWhenHittable(app, app.buttons["Add board card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 3))

        // Select a rank but no suit, then close. No card may be created.
        tapWhenHittable(app, app.buttons["Ace"])
        tapDone(app)
        XCTAssertFalse(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 2))
        tapWhenHittable(app, app.buttons["Add board card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Board — Flop card 1"].waitForExistence(timeout: 2))

        enter(app, rank: "Ace", suit: "Ace of spades")
        enter(app, rank: "King", suit: "King of diamonds")
        tapWhenHittable(app, app.buttons["Queen"])
        tapDone(app)
        XCTAssertFalse(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 2))

        // Two completed cards survived; the empty third slot reopens there.
        tapWhenHittable(app, app.buttons["Add board card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Board — Flop card 3"].waitForExistence(timeout: 2))

        tapWhenHittable(app, app.buttons["Ace"])
        let usedSuit = app.buttons["Ace of spades"]
        scrollUntilExists(app, usedSuit)
        XCTAssertFalse(usedSuit.isEnabled)
        XCTAssertEqual(usedSuit.value as? String, "Already used")
        let availableSuit = app.buttons["Ace of hearts"]
        XCTAssertTrue(availableSuit.isEnabled)

        tapWhenHittable(app, availableSuit)
        XCTAssertTrue(app.staticTexts["Board — Turn"].waitForExistence(timeout: 2))
        tapDone(app)
    }

    func testStartingFromPlayerRoutesToBoardWhenBoardIsShort() {
        let app = launchChecker()

        tapWhenHittable(app, app.buttons["Add hole card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Player 1 — Hole card 1 of 2"].exists)

        enter(app, rank: "Nine", suit: "Nine of hearts")
        XCTAssertTrue(app.staticTexts["Player 1 — Hole card 2 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Eight", suit: "Eight of diamonds")
        XCTAssertTrue(app.staticTexts["Player 2 — Hole card 1 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Seven", suit: "Seven of clubs")
        XCTAssertTrue(app.staticTexts["Player 2 — Hole card 2 of 2"].waitForExistence(timeout: 2))
        enter(app, rank: "Six", suit: "Six of spades")

        XCTAssertTrue(app.staticTexts["Board — Flop card 1"].waitForExistence(timeout: 2))
        tapDone(app)
        XCTAssertFalse(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 2))
    }

    func testLargestDynamicTypeKeepsSuitsReachable() {
        let app = launchChecker()

        tapWhenHittable(app, app.buttons["Add board card"].firstMatch)
        XCTAssertTrue(app.staticTexts["Quick Card Entry"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Board — Flop card 1"].exists)
        XCTAssertTrue(app.buttons["Ace"].exists)

        tapWhenHittable(app, app.buttons["Ace"])

        for label in ["Ace of spades", "Ace of hearts", "Ace of diamonds", "Ace of clubs"] {
            scrollUntilHittable(app, app.buttons[label])
        }

        tapWhenHittable(app, app.buttons["Ace of spades"])
        XCTAssertTrue(app.staticTexts["Board — Flop card 2"].exists)
        tapDone(app)
    }

    // MARK: - Helpers

    private func launchChecker() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()

        let row = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Showdown checker")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Home did not expose the checker row")

        var attempts = 0
        while !row.isHittable && attempts < 4 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(row.isHittable)
        row.tap()

        XCTAssertTrue(app.staticTexts["Showdown Checker"].waitForExistence(timeout: 5))
        return app
    }

    private func enter(_ app: XCUIApplication, rank: String, suit: String) {
        tapWhenHittable(app, app.buttons[rank])
        tapWhenHittable(app, app.buttons[suit])
    }

    private func tapDone(_ app: XCUIApplication) {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", "Done")).allElementsBoundByIndex
        if let target = matches.first(where: { $0.isHittable }) {
            target.tap()
            return
        }
        print("DONE-DEBUG matches: \(matches.count)")
        for (index, element) in matches.enumerated() {
            print("DONE-DEBUG[\(index)] exists=\(element.exists) hittable=\(element.isHittable) frame=\(element.frame)")
        }
        print("DONE-DEBUG HIERARCHY\n\(app.debugDescription)")
        XCTFail("No hittable Done button")
    }

    private func scrollUntilHittable(
        _ app: XCUIApplication,
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var attempts = 0
        while attempts < 8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.exists && element.isHittable, "Element not reachable", file: file, line: line)
    }

    private func scrollUntilExists(
        _ app: XCUIApplication,
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var attempts = 0
        while attempts < 8 {
            if element.exists { return }
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.exists, "Element not reachable", file: file, line: line)
    }

    private func tapWhenHittable(
        _ app: XCUIApplication,
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var attempts = 0
        while attempts < 8 {
            if element.exists && element.isHittable {
                element.tap()
                return
            }
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.exists && element.isHittable, "Element not reachable", file: file, line: line)
    }
}
