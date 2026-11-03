import XCTest
import UIKit

final class LibrarySearchTests: XCTestCase {
    @MainActor
    func testTitleBodySearchEditedResultsAndClear() throws {
        let app = try launch()
        try create(app, title: "Trip planning", body: "Bring a telescope to the mountains.")
        try create(app, title: nil, body: "Cafe journal by the coast.")
        try create(app, title: "Shopping", body: "Get coffee beans.")
        try search(app, for: "TRIP telescope")
        let trip = row(app, containing: "Trip planning")
        XCTAssertTrue(trip.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(row(app, containing: "Shopping").exists)
        capture("12-Search-title-and-body", app)
        trip.tap()
        app.buttons["editNoteButton"].tap()
        let editor = app.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText(" Nebula.")
        app.buttons["saveNoteButton"].tap()
        let back = app.navigationBars["Note"].buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        try search(app, for: "nebula")
        XCTAssertTrue(trip.waitForExistence(timeout: 10))
        try search(app, for: "CAFE")
        XCTAssertTrue(row(app, containing: "Cafe journal").waitForExistence(timeout: 10))
        XCTAssertFalse(trip.exists)
        try search(app, for: "no-such-note")
        XCTAssertTrue(app.staticTexts["No matching notes"].waitForExistence(timeout: 10))
        capture("13-No-results", app)
        app.buttons["clearSearchButton"].tap()
        XCTAssertTrue(trip.waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, containing: "Shopping").exists)
        XCTAssertTrue(row(app, containing: "Cafe journal").exists)
    }

    @MainActor
    func testSearchFailureRetryAndNewCaptureUnderActiveFilter() throws {
        let app = try launch(extra: ["--fail-first-search"])
        try create(app, title: "Reference", body: "Zebra reference.")
        try search(app, for: "z")
        XCTAssertTrue(app.staticTexts["searchError"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["searchNewNoteButton"].isEnabled)
        app.buttons["retrySearchButton"].tap()
        XCTAssertTrue(row(app, containing: "Reference").waitForExistence(timeout: 10))
        try search(app, for: "nebula")
        XCTAssertTrue(app.staticTexts["No matching notes"].waitForExistence(timeout: 10))
        try create(app, title: nil, body: "A nebula idea saved while searching.")
        XCTAssertTrue(row(app, containing: "A nebula idea").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(row(app, containing: "Zebra reference").exists)
        try search(app, for: "zzzz")
        try search(app, for: "nebula")
        XCTAssertTrue(row(app, containing: "A nebula idea").waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(row(app, containing: "Zebra reference").waitForExistence(timeout: 15))
        XCTAssertTrue(row(app, containing: "A nebula idea").exists)
    }

    @MainActor
    func testLargestTextEditorAndAccessibilityAudit() throws {
        let app = try launch(extra: ["--fail-first-save", "-UIPreferredContentSizeCategoryName",
            UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        (app.buttons["searchNewNoteButton"].exists ? app.buttons["searchNewNoteButton"] : app.buttons["newNoteButton"]).tap()
        let editor = app.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(editor.isHittable)
        XCTAssertGreaterThanOrEqual(editor.frame.height, 44)
        XCTAssertEqual(editor.label, "Note text")
        app.typeText("Accessible note with room to read and edit.")
        if !app.buttons["saveNoteButton"].isHittable { app.swipeDown() }
        XCTAssertTrue(app.buttons["saveNoteButton"].isHittable)
        app.buttons["saveNoteButton"].tap()
        XCTAssertTrue(app.staticTexts["saveErrorMessage"].waitForExistence(timeout: 5))
        // Scroll the outer editor from its padding, away from the nested text editor.
        // Keep the error on screen so the audit actually examines the recovery state.
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.30))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.75))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        app.staticTexts["saveErrorMessage"].tap()
        XCTAssertTrue(app.staticTexts["saveErrorMessage"].isHittable)
        XCTAssertGreaterThanOrEqual(editor.frame.height, 44)
        capture("14-Largest-text-error", app)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        let retry = app.buttons["retrySaveButton"]
        if !retry.isHittable { app.swipeUp() }
        XCTAssertTrue(retry.isHittable)
        retry.tap()
        let note = row(app, containing: "Accessible note")
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        capture("15-Largest-text-library", app)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        note.tap()
        XCTAssertTrue(app.buttons["editNoteButton"].waitForExistence(timeout: 5))
        capture("16-Largest-text-detail", app)
    }

    @MainActor
    private func launch(extra: [String] = []) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString] + extra
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15), app.debugDescription)
        return app
    }

    @MainActor
    private func create(_ app: XCUIApplication, title: String?, body: String) throws {
        (app.buttons["searchNewNoteButton"].exists ? app.buttons["searchNewNoteButton"] : app.buttons["newNoteButton"]).tap()
        let editor = app.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        if let title {
            let field = app.textFields["noteTitleField"]
            field.tap()
            field.typeText(title)
            editor.tap()
            editor.typeText(body)
        } else { app.typeText(body) }
        app.buttons["saveNoteButton"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func search(_ app: XCUIApplication, for text: String) throws {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        if let value = field.value as? String, !value.isEmpty, value != "Search notes" {
            let clear = field.buttons["Clear text"]
            // Tapping an already focused field can open the system selection menu.
            // Clear directly when available; focus only when the field is inactive.
            if !clear.isHittable { field.tap() }
            XCTAssertTrue(clear.waitForExistence(timeout: 3), app.debugDescription)
            clear.tap()
        } else {
            field.tap()
        }
        field.typeText(text)
    }

    @MainActor
    private func row(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
