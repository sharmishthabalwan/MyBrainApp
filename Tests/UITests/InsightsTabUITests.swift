import XCTest

final class InsightsTabUITests: XCTestCase {
    @MainActor
    func testSwipeUndoOpenSourceAndRetainFeedback() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()

        for text in ["First source", "Second source"] {
            let compose = app.buttons["newNoteButton"]
            XCTAssertTrue(compose.waitForExistence(timeout: 15))
            compose.tap()
            let body = app.textViews["noteBodyEditor"]
            XCTAssertTrue(body.waitForExistence(timeout: 5))
            body.tap()
            body.typeText(text + " https://example.com/review")
            app.buttons["saveNoteButton"].tap()
            XCTAssertTrue(body.waitForNonExistence(timeout: 10))
        }

        app.tabBars.buttons["Insights"].tap()
        let heading = app.staticTexts["These notes share a link"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10), app.debugDescription)
        let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'insightSource-'")).firstMatch
        let start = heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 120, dy: 0)))
        XCTAssertTrue(app.staticTexts["insightsCaughtUp"].waitForExistence(timeout: 5))
        app.buttons["insightsUndo"].tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        XCTAssertTrue(app.buttons["editNoteButton"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["insightsNotUseful"].tap()

        app.terminate()
        app.launch()
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["insightsCaughtUp"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["insightsUndo"].exists)
        XCTAssertFalse(heading.exists)
    }
}
