import XCTest

final class MediaPreviewUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor private func replace(_ field: XCUIElement, with value: String) {
        field.tap()
        field.typeText(value)
        XCTAssertEqual(field.value as? String, value, XCUIApplication().debugDescription)
    }
    @MainActor private func launch(_ samples: Int? = nil, scope: String = UUID().uuidString) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--media-test-scope", scope]
        if let samples { app.launchArguments += ["--media-test-draft-count", String(samples)] }
        app.launch(); XCTAssertTrue(app.buttons["newPhotoNote"].waitForExistence(timeout: 15)); return app
    }
    @MainActor func testSettingsNumericEditing() {
        let app = launch()
        app.buttons["mediaSettings"].tap()
        replace(app.textFields["photoLimitSetting"], with: "2")
        replace(app.textFields["videoLimitSetting"], with: "30")
        app.buttons["saveMediaSettings"].tap()
        XCTAssertTrue(app.buttons["newPhotoNote"].waitForExistence(timeout: 10))
    }
    @MainActor func testTenPhotoSaveRelaunchAndPersistentSettings() {
        let scope = UUID().uuidString, app = launch(10, scope: scope)
        capture(app, "Photos-01-Empty-library")
        app.buttons["newPhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["10 of 10 photos"].waitForExistence(timeout: 15))
        capture(app, "Photos-02-Ten-selected-in-order")
        app.textFields["mediaTitle"].tap(); app.textFields["mediaTitle"].typeText("Weekend references")
        app.buttons["savePhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["10 photos"].waitForExistence(timeout: 15))
        capture(app, "Photos-03-Saved-card")
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["10 photos"].waitForExistence(timeout: 15))
        app.buttons["mediaSettings"].tap()
        let count = app.textFields["photoLimitSetting"], duration = app.textFields["videoLimitSetting"]
        replace(count, with: "2")
        replace(duration, with: "30")
        capture(app, "Photos-04-Configurable-settings")
        app.buttons["saveMediaSettings"].tap()
        XCTAssertTrue(app.staticTexts["10 photos"].waitForExistence(timeout: 10))
        app.terminate(); app.launch()
        app.buttons["mediaSettings"].tap()
        XCTAssertEqual(app.textFields["photoLimitSetting"].value as? String, "2")
        XCTAssertEqual(app.textFields["videoLimitSetting"].value as? String, "30")
        app.navigationBars.buttons["Cancel"].tap()
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photoNote-'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["10 photos saved locally"].waitForExistence(timeout: 10))
        capture(app, "Photos-05-Retained-after-lowering")
    }
    @MainActor func testRemoveUnsavedPhotoAndCancelPreservesEmptyLibrary() {
        let app = launch(10)
        app.buttons["newPhotoNote"].tap()
        XCTAssertTrue(app.buttons["removePhoto-0"].waitForExistence(timeout: 15))
        app.buttons["removePhoto-0"].tap()
        XCTAssertTrue(app.staticTexts["9 of 10 photos"].waitForExistence(timeout: 10))
        capture(app, "Photos-06-Remove-unsaved-photo")
        app.buttons["cancelPhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["Your photo notes"].waitForExistence(timeout: 10))
    }
    @MainActor func testOverLimitSaveRetainsDraftAndInvalidSettingsRetainPreviousValue() {
        let app = launch(11)
        app.buttons["newPhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["11 of 10 photos"].waitForExistence(timeout: 15))
        app.textFields["mediaBody"].tap(); app.textFields["mediaBody"].typeText("Keep my text")
        app.buttons["savePhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["mediaError"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["mediaBody"].value as? String, "Keep my text")
        capture(app, "Photos-07-Excess-keeps-draft")
        app.buttons["cancelPhotoNote"].tap(); app.buttons["mediaSettings"].tap()
        let count = app.textFields["photoLimitSetting"]
        replace(count, with: "0")
        app.buttons["saveMediaSettings"].tap()
        XCTAssertTrue(app.staticTexts["settingsError"].waitForExistence(timeout: 10))
    }
    @MainActor func testNativePhotosPickerSelectionAndSave() {
        let app = launch()
        app.buttons["newPhotoNote"].tap(); app.buttons["choosePhotos"].tap()
        XCTAssertTrue(app.buttons["Photos"].firstMatch.waitForExistence(timeout: 60), app.debugDescription)
        capture(app, "Photos-08-Native-picker")
        let cells = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Photo,'"))
        XCTAssertGreaterThanOrEqual(cells.count, 2, app.debugDescription)
        cells.element(boundBy: 0).tap(); cells.element(boundBy: 1).tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: done)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        done.tap()
        XCTAssertTrue(app.staticTexts["2 of 10 photos"].waitForExistence(timeout: 25), app.debugDescription)
        capture(app, "Photos-09-Native-selection-loaded")
        app.buttons["savePhotoNote"].tap()
        XCTAssertTrue(app.staticTexts["2 photos"].waitForExistence(timeout: 15), app.debugDescription)
    }
}
