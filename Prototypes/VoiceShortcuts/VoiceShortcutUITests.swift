import XCTest

final class VoiceShortcutUITests: XCTestCase {
    func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testColdShortcutOpensReadyRecorderWithoutStartingMicrophone() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture", "--shortcut-open-on-launch"]
        app.launch()
        XCTAssertTrue(app.buttons["startRecordingButton"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["stopRecordingButton"].exists)
        shot("Shortcut-01-Ready-recorder")
    }
    func testForegroundIntentReturnsFromAreasToRecorder() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture", "--shortcut-test-controls"]
        app.launch()
        XCTAssertTrue(app.buttons["recordNoteButton"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Areas"].tap()
        XCTAssertTrue(app.buttons["invokeVoiceIntent"].waitForExistence(timeout: 5))
        shot("Shortcut-02-Before-invocation")
        app.buttons["invokeVoiceIntent"].tap()
        XCTAssertTrue(app.buttons["startRecordingButton"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["stopRecordingButton"].exists)
        shot("Shortcut-03-Foreground-recorder")
    }
}
