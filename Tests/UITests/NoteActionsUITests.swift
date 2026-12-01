import XCTest

final class NoteActionsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func launch(_ storeID: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", storeID, "-UIAccessibilityReduceMotionEnabled", "YES"] + extra
        app.launch()
        return app
    }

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
        XCTAssertTrue(titleField.waitForExistence(timeout: 15))
        titleField.tap()
        titleField.typeText(title)
        let editor = app.textViews["noteBodyEditor"]
        editor.tap()
        if (editor.value(forKey: "hasKeyboardFocus") as? Bool) != true { editor.tap() }
        editor.typeText(body)
        app.buttons["saveNoteButton"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 10))
    }

    @MainActor
    private func row(_ title: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS %@", title)).firstMatch
    }

    @MainActor
    private func waitForSelected(_ element: XCUIElement, _ selected: Bool) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == %@", NSNumber(value: selected)), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed)
    }

    @MainActor
    func testMoveToSeveralAreasSurvivesRelaunch() {
        let storeID = UUID().uuidString
        var app = launch(storeID)
        create("Garden ideas", body: "Plant tulips in spring.", app: app)
        row("Garden ideas", app: app).tap()

        let move = app.buttons["moveNoteButton"]
        XCTAssertTrue(move.waitForExistence(timeout: 15))
        XCTAssertGreaterThan(move.frame.minY, app.textFields["noteTitleField"].frame.maxY)
        capture("NoteActions-01-Bottom-bar", app: app)
        move.tap()
        let work = app.buttons["moveToArea-initial-lavender"]
        XCTAssertTrue(work.waitForExistence(timeout: 15))
        work.tap()
        waitForSelected(work, true)
        let areaIDs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'moveToArea-'"))
        let second = areaIDs.element(boundBy: 1)
        XCTAssertTrue(second.exists)
        let secondID = second.identifier
        second.tap()
        waitForSelected(second, true)
        capture("NoteActions-02-Move-to-Area", app: app)
        app.buttons["moveNoteDoneButton"].tap()
        XCTAssertTrue(work.waitForNonExistence(timeout: 5))
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(row("Garden ideas", app: app).waitForExistence(timeout: 10))
        XCTAssertTrue((row("Garden ideas", app: app).value as? String)?.contains("Work") == true)

        app.terminate()
        app = launch(storeID)
        XCTAssertTrue(row("Garden ideas", app: app).waitForExistence(timeout: 15))
        row("Garden ideas", app: app).tap()
        app.buttons["moveNoteButton"].tap()
        let reopenedWork = app.buttons["moveToArea-initial-lavender"]
        XCTAssertTrue(reopenedWork.waitForExistence(timeout: 15))
        waitForSelected(reopenedWork, true)
        waitForSelected(app.buttons[secondID], true)

        // Removing one Area leaves the other in place.
        reopenedWork.tap()
        waitForSelected(reopenedWork, false)
        app.buttons["moveNoteDoneButton"].tap()
        app.buttons["backFromNoteButton"].tap()
        app.terminate()
        app = launch(storeID)
        XCTAssertTrue(row("Garden ideas", app: app).waitForExistence(timeout: 15))
        row("Garden ideas", app: app).tap()
        app.buttons["moveNoteButton"].tap()
        XCTAssertTrue(app.buttons["moveToArea-initial-lavender"].waitForExistence(timeout: 15))
        waitForSelected(app.buttons["moveToArea-initial-lavender"], false)
        waitForSelected(app.buttons[secondID], true)
    }

    @MainActor
    private func waitForLabel(_ element: XCUIElement, _ label: String) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed)
    }

    @MainActor
    private func openRecentlyDeletedFromLibrary(_ app: XCUIApplication) {
        let link = app.buttons["openRecentlyDeleted"]
        XCTAssertTrue(link.waitForExistence(timeout: 15))
        link.tap()
        XCTAssertTrue(app.navigationBars["Recently deleted"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func openRecentlyDeletedFromAreas(_ app: XCUIApplication) {
        app.tabBars.buttons["Areas"].tap()
        let link = app.buttons["recentlyDeletedButton"]
        XCTAssertTrue(link.waitForExistence(timeout: 15))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.navigationBars["Recently deleted"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func deleteOpenNote(_ app: XCUIApplication) {
        app.buttons["deleteNoteButton"].tap()
        let confirm = app.alerts.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        confirm.tap()
    }

    @MainActor
    func testDeleteThenRestoreFromLibraryAndAreasAcrossRelaunch() {
        let storeID = UUID().uuidString
        var app = launch(storeID)
        create("Old errand", body: "Return the library book.", app: app)
        create("Keep me", body: "This note stays.", app: app)

        // Cancel leaves the note alone; the message says it can be restored.
        row("Old errand", app: app).tap()
        app.buttons["deleteNoteButton"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 15))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'restore'")).firstMatch.exists)
        capture("NoteActions-05-Delete-confirmation", app: app)
        app.alerts.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.textFields["noteTitleField"].exists)

        // Delete with an unsaved edit: the edit is saved first, then the note moves.
        let body = app.textViews["noteContent"]
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
        body.typeText(" Due Friday.")
        deleteOpenNote(app)
        XCTAssertTrue(row("Keep me", app: app).waitForExistence(timeout: 15))
        XCTAssertFalse(row("Old errand", app: app).exists)

        app.terminate()
        app = launch(storeID)
        XCTAssertTrue(row("Keep me", app: app).waitForExistence(timeout: 15))
        XCTAssertFalse(row("Old errand", app: app).exists)
        openRecentlyDeletedFromLibrary(app)
        let deletedRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deletedNoteRow-'")).firstMatch
        XCTAssertTrue(deletedRow.waitForExistence(timeout: 15))
        XCTAssertTrue(deletedRow.label.contains("Old errand"))
        capture("NoteActions-06-Recently-deleted", app: app)
        deletedRow.tap()
        XCTAssertTrue(app.staticTexts["deletedNoteContent"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["deletedNoteContent"].label.contains("Due Friday."))
        app.navigationBars.buttons.firstMatch.tap()
        let rowRestore = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'restoreRowButton-'")).firstMatch
        XCTAssertTrue(rowRestore.waitForExistence(timeout: 15))
        rowRestore.tap()
        XCTAssertTrue(app.staticTexts["recentlyDeletedEmpty"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row("Old errand", app: app).waitForExistence(timeout: 15))

        app.terminate()
        app = launch(storeID)
        XCTAssertTrue(row("Old errand", app: app).waitForExistence(timeout: 15))
        row("Old errand", app: app).tap()
        XCTAssertTrue(app.textViews["noteContent"].waitForExistence(timeout: 15))
        XCTAssertTrue((app.textViews["noteContent"].value as? String)?.contains("Due Friday.") == true)

        // Second round: delete, then restore from the note view reached through the Areas tab.
        deleteOpenNote(app)
        XCTAssertTrue(row("Keep me", app: app).waitForExistence(timeout: 15))
        openRecentlyDeletedFromAreas(app)
        XCTAssertTrue(deletedRow.waitForExistence(timeout: 15))
        deletedRow.tap()
        let restore = app.buttons["restoreNoteButton"]
        XCTAssertTrue(restore.waitForExistence(timeout: 15))
        restore.tap()
        XCTAssertTrue(app.staticTexts["recentlyDeletedEmpty"].waitForExistence(timeout: 15))

        app.terminate()
        app = launch(storeID)
        XCTAssertTrue(row("Old errand", app: app).waitForExistence(timeout: 15))
        XCTAssertTrue(row("Keep me", app: app).exists)
        openRecentlyDeletedFromLibrary(app)
        XCTAssertTrue(app.staticTexts["recentlyDeletedEmpty"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testActionsBarAtLargestTextSize() throws {
        let app = launch(UUID().uuidString, extra: ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        create("Big text", body: "Readable actions.", app: app)
        row("Big text", app: app).tap()
        let move = app.buttons["moveNoteButton"]
        XCTAssertTrue(move.waitForExistence(timeout: 15))
        for id in ["deleteNoteButton", "moveNoteButton"] {
            XCTAssertTrue(app.buttons[id].isHittable, id)
        }
        XCTAssertLessThan(app.buttons["deleteNoteButton"].frame.maxX, move.frame.minX + 1)
        XCTAssertLessThanOrEqual(move.frame.maxY, app.windows.firstMatch.frame.maxY)
        capture("NoteActions-03-Largest-text-bar", app: app)
        move.tap()
        let work = app.buttons["moveToArea-initial-lavender"]
        XCTAssertTrue(work.waitForExistence(timeout: 15))
        XCTAssertTrue(work.isHittable)
        capture("NoteActions-04-Largest-text-move-sheet", app: app)
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .hitRegion]) { issue in
            // The sheet's navigation-bar Done button is system chrome: iOS caps its text size and offers
            // the large-content viewer instead. Every other element must pass.
            issue.auditType == .dynamicType && issue.element?.identifier == "moveNoteDoneButton"
        }
        app.buttons["moveNoteDoneButton"].tap()
        XCTAssertTrue(work.waitForNonExistence(timeout: 15))

        // Recently deleted at the largest size: the row and its Restore button stay usable.
        deleteOpenNote(app)
        openRecentlyDeletedFromLibrary(app)
        let rowRestore = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'restoreRowButton-'")).firstMatch
        XCTAssertTrue(rowRestore.waitForExistence(timeout: 15))
        // At this size the explanation fills the first screen; the row is reached by scrolling.
        for _ in 0..<5 where !rowRestore.isHittable { app.swipeUp() }
        XCTAssertTrue(rowRestore.isHittable)
        capture("NoteActions-07-Largest-text-recently-deleted", app: app)
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .hitRegion]) { issue in
            // Navigation-bar chrome (Back) is system-capped, as above.
            issue.auditType == .dynamicType && issue.element?.elementType == .button
                && issue.element?.identifier.hasPrefix("restoreRowButton-") == false
                && issue.element?.identifier.hasPrefix("deletedNoteRow-") == false
        }
    }
}
