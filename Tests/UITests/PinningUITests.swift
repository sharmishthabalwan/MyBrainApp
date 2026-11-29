import XCTest

final class PinningUITests: XCTestCase {
    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func create(_ title: String, body: String, app: XCUIApplication) {
        let compose = app.buttons["newNoteButton"]
        XCTAssertTrue(compose.waitForExistence(timeout: 15))
        compose.tap()
        let titleField = app.textFields["noteTitleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(title)
        let editor = app.textViews["noteBodyEditor"]
        editor.tap()
        editor.typeText(body)
        app.buttons["saveNoteButton"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 10))
    }

    @MainActor
    private func row(_ title: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS %@", title)).firstMatch
    }

    @MainActor
    private func firstRow(app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).element(boundBy: 0)
    }

    @MainActor
    private func waitForPin(_ label: String, app: XCUIApplication) {
        let button = app.buttons["pinNoteButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
    }

    @MainActor
    func testPinRelaunchSearchFilterAndUnpinWithScreenshots() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        create("Weekend plan", body: "Take a quiet walk.", app: app)
        create("Coffee list", body: "Buy coffee beans.", app: app)
        XCTAssertTrue(firstRow(app: app).label.contains("Coffee list"))

        row("Weekend plan", app: app).tap()
        waitForPin("Pin", app: app)
        capture("Pinning-01-Pin-a-note", app: app)
        app.buttons["pinNoteButton"].tap()
        waitForPin("Unpin", app: app)
        app.navigationBars["Note"].buttons.firstMatch.tap()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(firstRow(app: app).label.contains("Weekend plan"))
        XCTAssertTrue((firstRow(app: app).value as? String)?.contains("Pinned") == true)
        capture("Pinning-02-Pinned-first", app: app)

        app.terminate()
        app.launch()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 15))
        XCTAssertTrue(firstRow(app: app).label.contains("Weekend plan"))
        XCTAssertTrue((firstRow(app: app).value as? String)?.contains("Pinned") == true)
        capture("Pinning-03-After-relaunch", app: app)

        app.buttons["openLibrarySearch"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Coffee\n")
        XCTAssertTrue(row("Coffee list", app: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row("Weekend plan", app: app).exists)
        capture("Pinning-04-Search-respects-query", app: app)

        app.terminate()
        app.launch()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 15))
        app.buttons["homeFilter"].tap()
        app.buttons["Voice"].tap()
        let show = app.buttons["Show 0 notes"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.tap()
        XCTAssertTrue(app.staticTexts["No notes match these filters"].waitForExistence(timeout: 5))
        XCTAssertFalse(row("Weekend plan", app: app).exists)
        app.buttons["Clear filters"].tap()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 5))

        row("Weekend plan", app: app).tap()
        waitForPin("Unpin", app: app)
        capture("Pinning-05-Unpin-a-note", app: app)
        app.buttons["pinNoteButton"].tap()
        waitForPin("Pin", app: app)
        app.navigationBars["Note"].buttons.firstMatch.tap()
        XCTAssertTrue(row("Coffee list", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(firstRow(app: app).label.contains("Coffee list"))
        XCTAssertFalse((row("Weekend plan", app: app).value as? String)?.contains("Pinned") == true)
        capture("Pinning-06-Date-order-restored", app: app)
        app.terminate()
        app.launch()
        XCTAssertTrue(row("Coffee list", app: app).waitForExistence(timeout: 15))
        XCTAssertTrue(firstRow(app: app).label.contains("Coffee list"))
        XCTAssertFalse((row("Weekend plan", app: app).value as? String)?.contains("Pinned") == true)
    }
}

extension PinningUITests {
    @MainActor
    func testTapToEditBackSaveAreasAndPinnedSections() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        create("Weekend plan", body: "Take a quiet walk.", app: app)
        create("Coffee list", body: "Buy coffee beans.", app: app)
        row("Weekend plan", app: app).tap()
        XCTAssertFalse(app.buttons["editNoteButton"].exists)
        let title = app.textFields["noteTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        title.typeText(" revised")
        let body = app.textViews["noteContent"]
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
        body.typeText(" Add a riverside stop.")
        let editedBody = try XCTUnwrap(body.value as? String)
        capture("Inline-01-Tap-to-edit", app: app)
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 10))
        XCTAssertTrue(firstRow(app: app).label.contains("Weekend plan"))
        XCTAssertFalse((firstRow(app: app).value as? String)?.contains("Unsorted") == true)
        app.terminate()
        app.launch()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 15))
        row("Weekend plan", app: app).tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertEqual(body.value as? String, editedBody)
        XCTAssertTrue((title.value as? String)?.contains("revised") == true)
        waitForPin("Pin", app: app)
        XCTAssertLessThan(app.buttons["pinNoteButton"].frame.minY, title.frame.minY)
        app.buttons["pinNoteButton"].tap()
        waitForPin("Unpin", app: app)
        app.buttons["editNoteAreasButton"].tap()
        let work = app.buttons["assignArea-initial-lavender"]
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        XCTAssertTrue(work.isSelected)
        capture("Inline-02-Area-bubbles-and-pin", app: app)
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(row("Weekend plan", app: app).waitForExistence(timeout: 10))
        XCTAssertTrue((row("Weekend plan", app: app).value as? String)?.contains("Work") == true)
        create("Newest regular note", body: "A newer unpinned thought.", app: app)
        let pinned = row("Weekend plan", app: app)
        let regular = row("Newest regular note", app: app)
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertLessThan(pinned.frame.maxY, regular.frame.minY)
        capture("Inline-03-Pinned-group-and-area-card", app: app)
    }
}
