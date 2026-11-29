import XCTest

final class CarPreviewUITests: XCTestCase {
    func shot(_ name: String) {
        let app = XCUIApplication()
        let canvas = app.otherElements["carCanvas"]
        XCTAssertTrue(canvas.exists)
        let frame = canvas.frame
        XCTAssertGreaterThan(frame.width, frame.height)
        XCTAssertEqual(frame.width / frame.height, 5.0 / 3.0, accuracy: 0.02)
        let screenshot = XCUIScreen.main.screenshot()
        XCTAssertGreaterThan(screenshot.image.size.width, screenshot.image.size.height)
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testCaptureControlsAndWidget() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.buttons["startCapture"].waitForExistence(timeout: 10))
        shot("Car-01-Ready")
        app.buttons["startCapture"].tap()
        XCTAssertTrue(app.staticTexts["Hi, I’m Jot."].waitForExistence(timeout: 3)); shot("Car-02-Greeting")
        XCTAssertTrue(app.buttons["pauseResume"].waitForExistence(timeout: 8)); shot("Car-03-Recording")
        app.buttons["pauseResume"].tap()
        XCTAssertTrue(app.staticTexts["Take your time."].waitForExistence(timeout: 3)); shot("Car-04-Paused")
        app.buttons["pauseResume"].tap()
        XCTAssertTrue(app.staticTexts["I’m listening."].waitForExistence(timeout: 3))
        app.buttons["discard"].tap()
        XCTAssertTrue(app.buttons["keepRecording"].waitForExistence(timeout: 3)); shot("Car-05-Confirm-discard")
        app.buttons["keepRecording"].tap()
        XCTAssertTrue(app.buttons["stopCapture"].waitForExistence(timeout: 3))
        app.buttons["stopCapture"].tap()
        XCTAssertTrue(app.staticTexts["Your thought is saved."].waitForExistence(timeout: 5)); shot("Car-06-Demo-saved")
        app.buttons["startCapture"].tap()
        XCTAssertTrue(app.buttons["discard"].waitForExistence(timeout: 8)); app.buttons["discard"].tap()
        XCTAssertTrue(app.buttons["confirmDiscard"].waitForExistence(timeout: 3)); app.buttons["confirmDiscard"].tap()
        XCTAssertTrue(app.staticTexts["Recording discarded."].waitForExistence(timeout: 3)); shot("Car-07-Discarded")
        app.segmentedControls.buttons["Widget"].tap()
        XCTAssertTrue(app.buttons["widgetStart"].waitForExistence(timeout: 3)); shot("Car-08-Widget")
        app.buttons["widgetStart"].tap()
        XCTAssertTrue(app.buttons["pauseResume"].waitForExistence(timeout: 8))
    }
}
