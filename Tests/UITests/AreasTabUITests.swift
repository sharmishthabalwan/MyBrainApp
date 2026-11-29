import XCTest

final class AreasTabUITests: XCTestCase {
    @MainActor
    func testManualFilingSurvivesRelaunchAndFiltersSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "-UIAccessibilityReduceMotionEnabled", "YES"]
        app.launch()
        let create = app.buttons["firstNoteButton"]
        XCTAssertTrue(create.waitForExistence(timeout: 15))
        create.tap()
        let editor = app.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Cobalt notebook")
        app.buttons["saveNoteButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let edit = app.buttons["editNoteAreasButton"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let work = app.buttons["assignArea-initial-lavender"]
        let fitness = app.buttons["assignArea-initial-mint"]
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        fitness.tap()
        XCTAssertTrue(work.isSelected)
        XCTAssertTrue(fitness.isSelected)
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue((row.value as? String)?.contains("Work · Fitness") == true)

        app.terminate()
        app.launch()
        let tab = app.buttons["Areas"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        for name in ["Work", "Fitness"] {
            let bubble = app.buttons["areaBubble-" + name]
            XCTAssertTrue(bubble.waitForExistence(timeout: 5))
            XCTAssertEqual(bubble.label, name + ", 1 note")
            bubble.tap()
            let open = app.buttons["openAreaNotes"]
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            open.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
            guard row.waitForExistence(timeout: 5) else {
                XCTFail("The Area did not open its assigned note")
                return
            }
            XCTAssertTrue((row.value as? String)?.contains("Work · Fitness") == true)
            app.navigationBars[name].buttons.firstMatch.tap()
            if app.buttons["Close area"].exists { app.buttons["Close area"].tap() }
        }

        app.buttons["All"].tap()
        app.buttons["openLibrarySearch"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("COBALT")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["homeFilter"].tap()
        app.buttons["Work"].tap()
        app.buttons["Shopping"].tap()
        app.buttons["Voice"].tap()
        XCTAssertTrue(app.buttons["Show 0 notes"].waitForExistence(timeout: 5))
        app.buttons["Text"].tap()
        let show = app.buttons["Show 1 note"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        work.tap()
        fitness.tap()
        XCTAssertFalse(work.isSelected)
        XCTAssertFalse(fitness.isSelected)
        app.buttons["backFromNoteButton"].tap()
        app.buttons["Areas"].tap()
        app.buttons["unsortedAreaButton"].tap()
        XCTAssertTrue(app.navigationBars["Unsorted"].waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse((row.value as? String)?.contains("Unsorted") == true)
    }

    @MainActor
    func testNewAreaSurvivesRelaunchAndUnsortedOpens() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "-UIAccessibilityReduceMotionEnabled", "YES"]
        app.launch()

        let tab = app.buttons["Areas"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        app.buttons["newAreaButton"].tap()
        let field = app.textFields["areaNameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Sketchbook")
        app.buttons["saveAreaButton"].tap()
        let bubble = app.buttons["areaBubble-Sketchbook"]
        XCTAssertTrue(bubble.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()

        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        XCTAssertTrue(bubble.waitForExistence(timeout: 10))
        bubble.tap()
        app.buttons["openAreaNotes"].tap()
        XCTAssertTrue(app.staticTexts["No notes here yet"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        if app.buttons["Close area"].exists { app.buttons["Close area"].tap() }
        app.buttons["unsortedAreaButton"].tap()
        XCTAssertTrue(app.navigationBars["Unsorted"].waitForExistence(timeout: 5))
    }
}
